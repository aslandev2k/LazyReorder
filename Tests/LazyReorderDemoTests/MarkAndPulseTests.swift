import Foundation
import Testing
@testable import LazyReorderDemo

/// The band of a pulse touches the item that is looked for, in whatever color the user has chosen.
/// Not on the main thread: thousands of pictures would keep it from other tests.
nonisolated struct MarkAndPulseTests {
    /// Blue, purple as the system has it and as it had it, pink, red, orange, gray, the mark's own color, and green.
    private static let accents: [[Double]] = [
        [0, 136, 255], [203, 48, 224], [219, 52, 242], [165, 80, 167], [255, 45, 85], [247, 79, 158], [255, 56, 60], [247, 130, 27], [142, 142, 147], [255, 0, 255], [0, 255, 0],
    ]
    private static let pixels = (width: 48, height: 64, top: 22, bottom: 41)

    /// The item on rows like the demo's, with the band around it at one time of the pulse.
    private func picture(_ mark: MarkedPixels.Mark, _ accent: [Double], at time: Double?, isDark: Bool) -> FrameContent {
        let (width, height, top, bottom) = Self.pixels
        // How far a pulse is that eases out: the system's own curve, by the time and by the part.
        let part = time.map { time -> Double in
            var low = 0.0, high = 1.0
            for _ in 0..<40 {
                let s = (low + high) / 2, x = 3 * (1 - s) * s * s * 0.58 + s * s * s
                if x < time / 0.55 { low = s } else { high = s }
            }
            return 3 * (1 - low) * low * low + low * low * low
        }
        let band = part.map { Int((2 + 10 * $0).rounded(.up)) } ?? 0, alpha = 0.75 * (1 - (part ?? 1)), own = mark.rgb
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height { for x in 0..<width {
            var color = isDark ? [30.0, 40, 65] : [200.0, 180, 212]
            if (top...bottom).contains(y) { color = [own.red, own.green, own.blue].map { $0 * 255 } }
            else if (top - band...bottom + band).contains(y) { color = zip(color, accent).map { $0 * (1 - alpha) + $1 * alpha } }
            let at = (y * width + x) * 4
            for (offset, value) in zip([2, 1, 0], color) { bytes[at + offset] = UInt8(value.rounded()) }
        } }
        return bytes.withUnsafeBytes { MarkedPixels.read($0, width: width, height: height, bytesPerRow: width * 4, mark: mark) }
    }

    private func mark(for accent: [Double]) -> MarkedPixels.Mark { .apart(from: .init(red: accent[0] / 255, green: accent[1] / 255, blue: accent[2] / 255)) }

    @Test(arguments: accents, [false, true]) func theBandIsNeverTakenForTheItem(accent: [Double], isDark: Bool) {
        let item = [PixelRange(top: Self.pixels.top, bottom: Self.pixels.bottom)], mark = mark(for: accent)
        for time in [nil, 0, 0.05, 0.15, 0.3, 0.5] as [Double?] {
            #expect(picture(mark, accent, at: time, isDark: isDark).marked == item, "\(accent) at \(time ?? -1)")
        }
        // The line of a held item is all in that color, and seen over the item's picture.
        #expect(!MarkedPixels.isMarked(red: UInt8(accent[0]), green: UInt8(accent[1]), blue: UInt8(accent[2]), as: mark))
    }

    /// With the usual mark it would be: this is what the other one is for.
    @Test func aPurpleBandWouldBeTakenForTheItem() {
        #expect(picture(.fuchsia, [203, 48, 224], at: 0.05, isDark: false).marked != [PixelRange(top: Self.pixels.top, bottom: Self.pixels.bottom)])
        #expect(mark(for: [203, 48, 224]) == .green && mark(for: [0, 136, 255]) == .fuchsia && mark(for: [0, 255, 0]) == .fuchsia && mark(for: [142, 142, 147]) == .fuchsia)
    }

    /// 120 frames a second, the item in its place 17 ms after the release, the pulse from 25 ms on. Its end is too faint to be seen.
    @Test(arguments: accents, [false, true]) func thePulseIsSeenThoughItIsSmallAndItsEndIsFaint(accent: [Double], isDark: Bool) throws {
        let mark = mark(for: accent), place = PixelRange(top: Self.pixels.top, bottom: Self.pixels.bottom)
        func record(hasPulse: Bool) -> DropRecord {
            let still = picture(mark, accent, at: nil, isDark: isDark), times = (0...90).map { 10 + Double($0) / 120 }
            let frames = [ScreenFrame(time: 9.9, content: FrameContent(marked: [PixelRange(top: 44, bottom: 63)], fingerprint: 1))] + times.dropFirst(2).map { time in
                let since = time - 10.025
                return ScreenFrame(time: time, content: hasPulse && (0..<0.55).contains(since) ? picture(mark, accent, at: since, isDark: isDark) : still)
            }
            return DropRecord(number: 1, wantedIndex: 2, landedIndex: 2, raw: .init(
                pressed: 9, release: 10, framePeriod: 1.0 / 120, frames: frames, captureTimes: times, recordingEnd: 10.76, rangesBeforePress:[PixelRange(top: 44, bottom: 63)], place: place, turns: [],
                ticks: times.map { Tick(frameStart: $0, servedAt: $0) }, moves: [MoveCall(item: 5, group: 0, before: 7, didChangeOrder: true, time: 10.01, workSeconds: 0)],
                builtRows: 0, keptRows: 0, evaluations: [], hasPulse: true, order: []
            ))
        }
        let with = record(hasPulse: true), without = record(hasPulse: false)
        #expect(with.flaw == nil && with.outcome == .landed && with.values[.twiceFrames] == 0 && with.values[.missingFrames] == 0)
        let over = try #require(with.values[.pulseOver])
        #expect(over > 400 && over < 600, "\(over)")
        #expect(without.flaw == DropRecord.noPulse && without.values[.pulseOver] == nil)
    }
}
