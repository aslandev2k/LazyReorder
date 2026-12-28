import Foundation
import Testing
@testable import LazyReorderDemo

struct DropFramesTests {
    private let old = [PixelRange(top: 200, bottom: 239)]
    private let place = PixelRange(top: 80, bottom: 119)

    private func shown(_ frames: [ScreenFrame], release: Double = 0, place: PixelRange? = PixelRange(top: 80, bottom: 119)) -> DropFrames {
        DropFrames(frames: frames, release: release, rangesBeforePress: old, place: place)
    }

    /// What the first trial saw: the picture stands at the pointer for 0.32 s, then the row is in its place.
    @Test func seesTheWaitOfTheSystemsDrop() {
        let shown = shown([
            frame(9.9, [97...136], 1), frame(10.014, [97...136], 2), frame(10.314, [97...136], 2), frame(10.322, [80...119], 3), frame(10.447, [80...119], 3),
        ], release: 10)
        #expect(shown.notes.map(\.place) == [.between, .between, .landed, .landed])
        #expect(abs(shown.itemStill - 322) < 0.001 && abs(shown.allStill - 322) < 0.001)
        #expect(shown.notes[0].top == 97 && shown.isInPlace == true)
    }

    @Test func tellsOldMissingAndTwice() {
        let shown = shown([
            frame(0.01, [200...239]), frame(0.02, []), frame(0.03, [80...119, 200...239]), frame(0.04, [80...136]), frame(0.05, [80...119]),
        ])
        #expect(shown.notes.map(\.place) == [.old, .missing, .twice, .twice, .landed])
        #expect(shown.count(.twice) == 2)
    }

    @Test func aPictureThatIsRightAtTheReleaseNeedsNoTime() {
        let alreadyThere = shown([frame(-0.1, [80...119], 5)])
        #expect(alreadyThere.itemStill == 0 && alreadyThere.allStill == 0 && alreadyThere.notes.isEmpty && alreadyThere.isInPlace == true)
        // The item is there, the others still make room.
        let othersMove = shown([frame(-0.1, [80...119], 5), frame(0.05, [80...119], 6), frame(0.1, [80...119], 7)])
        #expect(othersMove.itemStill == 0 && abs(othersMove.allStill - 100) < 0.001)
    }

    /// A wait longer than the 0.5 s that are looked at frame by frame must not look like no wait.
    @Test func aDropThatLandsAfterHalfASecondIsNotCalledStill() {
        let shown = shown([frame(-0.1, [97...136], 1), frame(0.1, [97...136], 1), frame(0.6, [80...119], 2)])
        #expect(shown.notes.map(\.place) == [.between])
        #expect(abs(shown.itemStill - 600) < 0.001 && abs(shown.allStill - 600) < 0.001)
    }

    @Test func anItemThatJumpsBackIsInItsOldPlace() {
        let frames = [frame(-0.1, [97...136], 1), frame(0.1, [200...239], 2)]
        #expect(shown(frames).count(.old) == 1 && shown(frames).isInPlace == false)
        #expect(shown(frames, place: nil).count(.old) == 1 && shown(frames, place: nil).isInPlace == nil)
        // Dropped on its own place it belongs there.
        #expect(shown(frames, place: old[0]).count(.landed) == 1)
    }

    @Test func thePlaceOfAnotherItemIsNotGuessed() {
        let shown = DropFrames(frames: [frame(0.1, [80...119], 1)], release: 0, rangesBeforePress:[], place: nil)
        #expect(shown.notes == [FrameNote(msAfterRelease: 100, place: nil, top: nil)])
    }

    /// The first frames after a release were made before the app heard of it.
    @Test func whatIsStillShownAsHeldIsNotTwiceUntilSomethingElseIsSeen() {
        let held = [200...239, 97...136]
        let shown = shown([frame(-0.01, held, 1), frame(0.01, held, 1), frame(0.02, held, 2), frame(0.03, [80...119], 3), frame(0.04, held, 1), frame(0.05, [80...119], 3)])
        #expect(shown.notes.map(\.place) == [.held, .held, .landed, .twice, .landed])
        // Another picture of it twice is a mistake at once.
        let moved = self.shown([frame(-0.01, held, 1), frame(0.01, [200...239, 90...129], 2), frame(0.02, held, 1), frame(0.03, [80...119], 3)])
        #expect(moved.notes.map(\.place) == [.twice, .twice, .landed])
    }

    @Test func countsTheFramesNobodyLookedAt() {
        func unseen(_ captureTimes: [Double]) -> Int { DropFrames.unseen(captureTimes: captureTimes, from: 0, to: 10, period: 1) }
        #expect(unseen([-1] + (0...11).map(Double.init)) == 0)
        #expect(unseen([-0.4, 0.6, 1.6, 2.6, 4.6, 5.6, 6.6, 7.6, 8.6, 9.6, 10.6]) == 1)
        #expect(unseen([0, 1, 2, 3, 4, 5, 6]) == 3)
        #expect(unseen([]) == 9)
    }

    // MARK: Frames the display repeated

    /// Pictures as the recorder gets them: the frame that each was drawn for, and the one it was shown in.
    private func repeated(_ pictures: [(drawnFor: Int, shownAt: Int)]) -> [Int] {
        let period = 1.0 / 120
        let captures = pictures.map { ScreenCapture(time: 50.003 + Double($0.shownAt) * period, stripLevelIndex: ($0.drawnFor + 2) % FrameRateStrip.grayLevels.count) }
        return DropFrames.repeatedFrameTimes(in: captures, period: period).map { Int((($0 - 50.003) / period).rounded()) }
    }

    private func onTime(_ frames: ClosedRange<Int>) -> [(drawnFor: Int, shownAt: Int)] { frames.map { ($0, $0) } }

    @Test func aPictureThatCameTooLateLeavesTheOneBeforeOnScreen() {
        #expect(repeated(onTime(0...20)) == [])
        // The one of frame 6 is shown in 7, together with that of 7.
        #expect(repeated(onTime(0...5) + [(6, 7)] + onTime(7...20)) == [6])
        #expect(repeated(onTime(0...5) + [(6, 7)] + onTime(7...12) + [(13, 14)] + onTime(14...20)) == [6, 13])
    }

    /// Each of these looks the same by its times alone.
    @Test func aPictureTheRecorderLostIsNotCalledRepeated() {
        #expect(repeated(onTime(0...5) + onTime(7...20)) == [])
        #expect(repeated(onTime(0...5) + onTime(9...20)) == [])
        // Four grays: after a gap of five frames the number of the next one is there again.
        #expect(repeated(onTime(0...5) + onTime(10...20)) == [])
        // Two were drawn, and the first of them was lost.
        #expect(repeated(onTime(0...5) + [(7, 8)] + onTime(9...20)) == [])
        // The number of frame 7 is left out: never drawn, or lost.
        #expect(repeated(onTime(0...5) + [(6, 7)] + onTime(8...20)) == [])
        // The same with both pictures after the gap in one frame.
        #expect(repeated(onTime(0...5) + [(6, 7), (8, 7)] + onTime(9...20)) == [])
        // A gap of four frames, with numbers left out.
        #expect(repeated(onTime(0...5) + [(6, 9)] + onTime(10...20)) == [])
        // The gray of frame 7 comes again only with that of frame 11.
        #expect(repeated(onTime(0...5) + [(6, 7)] + onTime(11...20)) == [])
    }

    /// Two gaps of a run of 2026-12-28, in milliseconds after the release, with the number the strip had. In the first one
    /// a number is left out after the late picture.
    @Test func aRecordedGapIsARepeatedFrameOnlyWithAllItsPictures() {
        func repeated(_ pictures: [(Double, Int)]) -> [Double] {
            DropFrames.repeatedFrameTimes(in: pictures.map { ScreenCapture(time: $0.0 / 1000, stripLevelIndex: $0.1) }, period: 1.0 / 120).map { ($0 * 10_000).rounded() / 10 }
        }
        #expect(repeated([(397.3, 1), (405.7, 2), (414.0, 3), (422.3, 0), (439.0, 1), (447.3, 3), (455.7, 0), (464.0, 1), (472.3, 2)]) == [])
        let whole = [(797.3, 1), (805.7, 2), (814.0, 3), (822.3, 0), (839.0, 1), (839.0, 2), (847.3, 3), (855.7, 0), (864.0, 1)]
        #expect(repeated(whole).count == 1 && abs((repeated(whole).first ?? 0) - 830.7) < 0.15)
        // Without the late picture, or without the one after it.
        for missing in [4, 5] { #expect(repeated(whole.enumerated().filter { $0.offset != missing }.map(\.element)) == []) }
    }

    @Test func aStripThatIsNotInStepWithTheDisplayExcusesNothing() {
        // It counts one behind from now on.
        #expect(repeated(onTime(0...5) + (7...20).map { ($0 - 1, $0) }) == [])
        // The last picture before the gap is one behind.
        #expect(repeated([(0, 0), (1, 1), (2, 2), (3, 3), (3, 4), (4, 6), (5, 6)] + onTime(7...20)) == [])
        // One before that was.
        #expect(repeated([(0, 0), (1, 1), (2, 3), (4, 4), (5, 5), (6, 7), (7, 7)] + onTime(8...20)) == [])
        // Nothing before or after the gap to compare with.
        #expect(repeated([(5, 5), (6, 7), (7, 7)] + onTime(8...20)) == [] && repeated(onTime(0...5) + [(6, 7)]) == [])
        let withoutStrip = (onTime(0...5) + [(6, 7)] + onTime(7...20)).map { ScreenCapture(time: Double($0.shownAt)) }
        #expect(DropFrames.repeatedFrameTimes(in: withoutStrip, period: 1) == [])
    }

    @Test func theGraysOfTheStripAreToldApart() {
        let levels = FrameRateStrip.grayLevels
        for (index, gray) in levels.enumerated() {
            #expect([gray - 0.03, gray, gray + 0.03].allSatisfy { FrameRateStrip.grayLevelIndex(of: $0) == index })
        }
        #expect([0, 0.3, 0.5, 1].allSatisfy { FrameRateStrip.grayLevelIndex(of: $0) == nil })
        #expect(FrameRateStrip.sampledPixel.fromRight < FrameRateStrip.excludedEdgeWidth)
    }

    @Test func tellsWhenTheUnseenFramesWere() {
        #expect(DropFrames.unseenTimes(captureTimes: [0, 1, 2, 5, 6, 8], from: 0, to: 8, period: 1) == [3, 4, 7])
    }
}
