import AppKit
import os
import ScreenCaptureKit

/// Whose windows are recorded.
nonisolated enum ScreenPart: Equatable, Sendable {
    /// Only those of this app, so that nothing of another app over them counts as theirs.
    case ownWindows
    case everything

    /// The system draws its drag in another app's window, so only the library's can be recorded alone.
    static func needed(for way: DragWay) -> ScreenPart { way == .library ? .ownWindows : .everything }

    func records(process: pid_t) -> Bool { self == .everything || process == getpid() }
}

/// Watches one part of the screen, at every frame of the display, and notes where the marked item is.
/// The drag picture of the system is a window of its own, so only a picture of the screen shows it.
nonisolated final class ScreenEye: NSObject, SCStreamOutput, SCStreamDelegate, Sendable {
    private struct Seen {
        var frames: [ScreenFrame] = []
        /// Every time the screen was looked at, also when nothing had changed.
        var looks: [Double] = []
        /// What is on screen now, kept when the frames are cleared.
        var last: ScreenFrame?
        /// When the picture last became another one.
        var changedAt = 0.0
        var problem: String?
        /// Whether a picture that is the same as the last one shows that a frame was not seen.
        var isBeating = false
        /// The last picture, kept only to find out what changes.
        var compared: [UInt8]?
        var changes: CGRect?
    }

    private let queue = DispatchQueue(label: "screen-eye", qos: .userInteractive)
    /// The columns from the left a ripple can reach, see `PictureContent.beside`.
    private let ripple: Int
    private let seen = OSAllocatedUnfairLock(initialState: Seen())
    private let stream = OSAllocatedUnfairLock<SCStream?>(uncheckedState: nil)

    /// The columns at the right edge that are left out, see `Beat`.
    private let beat: Int

    let part: ScreenPart

    init(ripple: Int = 0, beat: Int = 0, part: ScreenPart = .everything) {
        self.part = part
        self.ripple = ripple
        self.beat = beat
    }

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// - Parameter area: points from the top left corner of the display.
    func start(_ area: CGRect, on display: CGDirectDisplayID) async throws {
        seen.withLock { $0 = Seen(isBeating: beat > 0) }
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
    func startComparing() { seen.withLock { $0.compared = []; $0.changes = nil } }
    /// In points from the top left corner of the area.
    var changes: CGRect? { seen.withLock { $0.changes } }

    /// The strip no longer changes: from now on a picture that is the same counts as seen.
    func stopBeat() { seen.withLock { $0.isBeating = false } }

    func stop() async {
        let running = stream.withLockUnchecked { stream in defer { stream = nil }; return stream }
        try? await running?.stopCapture()
    }

    func clear(before time: Double) {
        seen.withLock { seen in
            // The one before is what was on screen at that time.
            let keep = seen.frames.lastIndex { $0.at < time } ?? 0
            seen.frames.removeFirst(keep)
            seen.looks.removeAll { $0 < time - 0.1 }
        }
    }

    var isBeating: Bool { seen.withLock { $0.isBeating } }
    var looks: [Double] { seen.withLock { $0.looks } }
    var frames: [ScreenFrame] { seen.withLock { $0.frames } }
    var last: ScreenFrame? { seen.withLock { $0.last } }
    var changedAt: Double { seen.withLock { $0.changedAt } }
    var problem: String? { seen.withLock { $0.problem } }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard let notes = (CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let status = (notes[.status] as? Int).flatMap(SCFrameStatus.init(rawValue:))
        else { return }
        if status == .idle {
            // With a beat every frame is another one: a picture that is the same shows that one was not seen.
            guard !seen.withLock({ $0.isBeating }) else { return }
            // The host's clock counts the same ticks as the media clock.
            let at = (notes[.displayTime] as? UInt64).map(Clock.seconds) ?? CMSampleBufferGetPresentationTimeStamp(buffer).seconds
            return seen.withLock { $0.looks.append(at) }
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
        let content = MarkedPixels.read(
            UnsafeRawBufferPointer(start: start, count: height * bytesPerRow),
            width: CVPixelBufferGetWidth(picture) - beat, height: height, bytesPerRow: bytesPerRow, ripple: ripple
        )
        if let last = seen.withLock({ $0.compared }) {
            let now = Array(UnsafeRawBufferPointer(start: start, count: height * bytesPerRow))
            let box = last.count == now.count ? last.withUnsafeBytes { one in
                now.withUnsafeBytes { MarkedPixels.difference(one, $0, width: CVPixelBufferGetWidth(picture), height: height, bytesPerRow: bytesPerRow) }
            } : nil
            seen.withLock { seen in
                seen.compared = now
                if let box { seen.changes = seen.changes?.union(box) ?? box }
            }
        }
        let frame = ScreenFrame(at: Clock.seconds(ticks: ticks), content: content)
        seen.withLock { 
            $0.frames.append(frame)
            $0.looks.append(frame.at)
            if $0.last?.content != content { $0.changedAt = frame.at }
            $0.last = frame
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        seen.withLock { $0.problem = error.localizedDescription }
    }
}
