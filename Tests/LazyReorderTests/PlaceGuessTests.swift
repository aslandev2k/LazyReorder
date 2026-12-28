import CoreGraphics
import Testing
@testable import LazyReorder

struct PlaceGuessTests {
    private let list = CGRect(x: 0, y: 0, width: 200, height: 200)

    /// Rows of 40 from the top of a list, by their groups.
    private func rows(_ groups: [String], in list: CGRect) -> [EmptyGroupFrame<String>] {
        groups.enumerated().map { EmptyGroupFrame(group: $1, frame: CGRect(x: list.minX, y: CGFloat($0) * 40, width: list.width, height: 40), viewport: list) }
    }

    /// Of the row at 80 to 120, where the list is seen.
    private func guess(_ shown: [String], beside other: [String] = [], _ groups: [(String, Int?)], at offsetAndHeight: (CGFloat, CGFloat)?) -> [Int] {
        let own = rows(shown, in: list), row = RowFrame(id: 1, group: own[2].group, frame: own[2].frame, viewport: list)
        return PlaceGuess.likelyIndexes(
            of: row, among: own + rows(other, in: list.offsetBy(dx: 300, dy: 0)), count: groups.first { $0.0 == row.group }.flatMap(\.1) ?? 0,
            groups: {
                #expect(Set(shown).count == 1, "what is in view tells it: thousands of groups are not asked for")
                return groups.map { (id: $0.0, count: $0.1) }
            }, at: offsetAndHeight
        )
    }

    private let inside = ["b", "b", "b", "b", "b"]

    @Test func aGroupThatStartsInViewIsCountedFromThere() {
        #expect(guess(["a", "b", "b", "b", "b"], [("a", 900), ("b", 500)], at: (36_000, 56_000)) == [1])
    }

    @Test func aGroupThatEndsInViewIsCountedFromThere() {
        #expect(guess(["b", "b", "b", "b", "c"], [("b", 500), ("c", 900)], at: (19_900, 56_000)) == [498])
    }

    /// 20,000 points for 1,000 rows: those in view are twice as high as the others.
    @Test func oneGroupIsGuessedByItsShareAndByTheRowsInView() {
        #expect(guess(inside, [("b", 1_000)], at: (10_000, 20_000)) == [500, 250])
        #expect(guess(inside, [("b", 1_000)], at: (-50, 20_000)) == [0, 0] && guess(inside, [("b", 100)], at: (90_000, 20_000)) == [100, 100])
    }

    @Test func theGroupsBeforeItAreTakenOff() {
        #expect(guess(inside, [("a", 300), ("b", 500), ("c", 200)], at: (20_000, 40_000)) == [200, 200])
    }

    @Test func aGroupThatWasNeverBuiltCountsAsTheOthers() {
        // 300, 500, and 400 for the last one.
        #expect(guess(inside, [("a", 300), ("b", 500), ("c", nil)], at: (24_000, 48_000)) == [300, 300])
    }

    @Test func aGroupOfAnotherListIsLeftOut() {
        #expect(guess(inside, beside: ["a", "a"], [("a", 300), ("b", 500)], at: (10_000, 20_000)) == [250, 250])
    }

    /// Where nothing scrolls, or the list is not known.
    @Test func withoutAListThereIsNoGuess() {
        #expect(guess(inside, [("b", 500)], at: nil) == [])
    }
}
