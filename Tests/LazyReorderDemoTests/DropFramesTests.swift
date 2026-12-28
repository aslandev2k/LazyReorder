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
}
