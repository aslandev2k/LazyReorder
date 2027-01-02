import AppKit
import os
import ScreenCaptureKit
import SwiftUI

/// Whose windows are recorded.
nonisolated enum ScreenPart: Equatable, Sendable {
    /// Only those of this app, so that nothing of another app over them counts as theirs.
    case ownWindows
    case everything

    /// The system draws its drag in another app's window, so only the library's can be recorded alone.
    static func needed(for provider: ReorderProvider) -> ScreenPart { provider == .library ? .ownWindows : .everything }

    func records(process: pid_t) -> Bool { self == .everything || process == getpid() }
}

/// Watches one part of the screen, at every frame of the display, and notes where the marked item is.
/// The drag picture of the system is a window of its own, so only a picture of the screen shows it.
nonisolated final class ScreenWatch: NSObject, SCStreamOutput, SCStreamDelegate, Sendable {
    private struct RecordedFrames {
        var frames: [ScreenFrame] = []
        /// Every time the screen was looked at, also when nothing had changed.
        var captures: [ScreenCapture] = []
        /// What is on screen now, kept when the frames are cleared.
        var last: ScreenFrame?
        /// When the picture last became another one.
        var changedAt = 0.0
        var problem: String?
        /// Whether a picture that is the same as the last one shows that a frame was not seen.
        var isStripRunning = false
        /// The last picture, kept only to find out what changes.
        var compared: [UInt8]?
        var changes: CGRect?
    }

    private let queue = DispatchQueue(label: "screen-eye", qos: .userInteractive)
    private let recording = OSAllocatedUnfairLock(initialState: RecordedFrames())
    private let stream = OSAllocatedUnfairLock<SCStream?>(uncheckedState: nil)

    /// The columns at the right edge that are left out, see `FrameRateStrip`.
    private let excludedEdgeWidth: Int

    let part: ScreenPart
    /// The color of the item that is looked for.
    private let mark: MarkedPixels.Mark
    /// The way the lists in the picture go, see `MarkedPixels.readColumns`.
    private let listAxis: Axis

    init(excludedEdgeWidth: Int = 0, part: ScreenPart = .everything, mark: MarkedPixels.Mark = .fuchsia, listAxis: Axis = .vertical) {
        self.part = part
        self.mark = mark
        self.listAxis = listAxis
        self.excludedEdgeWidth = excludedEdgeWidth
    }

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// - Parameter area: points from the top left corner of the display.
    func start(_ area: CGRect, on display: CGDirectDisplayID) async throws {
        recording.withLock { $0 = RecordedFrames(isStripRunning: excludedEdgeWidth > 0) }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let screen = content.displays.first(where: { $0.displayID == display }) else { throw RunFailure("the display is not there to record") }
        let wanted = SCStreamConfiguration()
        wanted.sourceRect = area
        wanted.width = Int(area.width)
        wanted.height = Int(area.height)
        wanted.minimumFrameInterval = .zero
        wanted.showsCursor = false
        wanted.pixelFormat = kCVPixelFormatType_32BGRA
        wanted.colorSpaceName = CGColorSpace.sRGB
        wanted.queueDepth = 8
        let filter: SCContentFilter
        switch part {
        case .everything: filter = SCContentFilter(display: screen, excludingWindows: [])
        case .ownWindows:
            let own = content.applications.filter { part.records(process: $0.processID) }
            if own.isEmpty { throw RunFailure("the window is not there to record") }
            filter = SCContentFilter(display: screen, including: own, exceptingWindows: [])
        }
        let stream = SCStream(filter: filter, configuration: wanted, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream.withLockUnchecked { $0 = stream }
    }

    /// Finds out which part of a picture that never stands still changes. Too slow for a measurement.
    func startComparing() { recording.withLock { $0.compared = []; $0.changes = nil } }
    /// In points from the top left corner of the area.
    var changes: CGRect? { recording.withLock { $0.changes } }

    /// The strip no longer changes: from now on a picture that is the same counts as seen.
    func stopFrameRateStrip() { recording.withLock { $0.isStripRunning = false } }

    func stop() async {
        let running = stream.withLockUnchecked { stream in defer { stream = nil }; return stream }
        try? await running?.stopCapture()
    }

    func clear(before time: Double) {
        recording.withLock { recorded in
            // The one before is what was on screen at that time.
            let keep = recorded.frames.lastIndex { $0.time < time } ?? 0
            recorded.frames.removeFirst(keep)
            recorded.captures.removeAll { $0.time < time - 0.1 }
        }
    }

    var isStripRunning: Bool { recording.withLock { $0.isStripRunning } }
    var captures: [ScreenCapture] { recording.withLock { $0.captures } }
    var captureTimes: [Double] { captures.map(\.time) }
    var frames: [ScreenFrame] { recording.withLock { $0.frames } }
    var last: ScreenFrame? { recording.withLock { $0.last } }
    var changedAt: Double { recording.withLock { $0.changedAt } }
    var problem: String? { recording.withLock { $0.problem } }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let notes = (CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let status = (notes[.status] as? Int).flatMap(SCFrameStatus.init(rawValue:))
        else { return }
        if status == .idle {
            // With the strip every frame is another one: a picture that is the same shows that one was not seen.
            guard !recording.withLock({ $0.isStripRunning }) else { return }
            // The host's clock counts the same ticks as the media clock.
            let at = (notes[.displayTime] as? UInt64).map(RecordingClock.seconds) ?? CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            return recording.withLock { $0.captures.append(ScreenCapture(time: at)) }
        }
        // The first picture may come as started.
        guard status == .complete || status == .started,
              let ticks = notes[.displayTime] as? UInt64,
              let picture = CMSampleBufferGetImageBuffer(buffer)
        else { return }
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        guard let start = CVPixelBufferGetBaseAddress(picture) else { return }
        let height = CVPixelBufferGetHeight(picture), bytesPerRow = CVPixelBufferGetBytesPerRow(picture)
        let pixels = UnsafeRawBufferPointer(start: start, count: height * bytesPerRow), width = CVPixelBufferGetWidth(picture) - excludedEdgeWidth
        let content = listAxis == .vertical
            ? MarkedPixels.read(pixels, width: width, height: height, bytesPerRow: bytesPerRow, mark: mark)
            : MarkedPixels.readColumns(pixels, width: width, height: height, bytesPerRow: bytesPerRow, mark: mark)
        if let last = recording.withLock({ $0.compared }) {
            let now = Array(UnsafeRawBufferPointer(start: start, count: height * bytesPerRow))
            let box = last.count == now.count ? last.withUnsafeBytes { one in
                now.withUnsafeBytes { MarkedPixels.difference(one, $0, width: CVPixelBufferGetWidth(picture), height: height, bytesPerRow: bytesPerRow) }
            } : nil
            recording.withLock { recorded in
                recorded.compared = now
                if let box { recorded.changes = recorded.changes?.union(box) ?? box }
            }
        }
        var stripLevelIndex: Int?
        if excludedEdgeWidth > 0 {
            let sampled = FrameRateStrip.sampledPixel, offset = sampled.fromTop * bytesPerRow + (CVPixelBufferGetWidth(picture) - sampled.fromRight) * 4
            // Gray: any of its colors tells it.
            stripLevelIndex = FrameRateStrip.grayLevelIndex(of: Double(start.load(fromByteOffset: offset, as: UInt8.self)) / 255)
        }
        let frame = ScreenFrame(time: RecordingClock.seconds(ticks: ticks), content: content)
        let capture = ScreenCapture(time: frame.time, stripLevelIndex: stripLevelIndex)
        recording.withLock {
            $0.frames.append(frame)
            $0.captures.append(capture)
            if $0.last?.content != content { $0.changedAt = frame.time }
            $0.last = frame
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        recording.withLock { $0.problem = error.localizedDescription }
    }
}
