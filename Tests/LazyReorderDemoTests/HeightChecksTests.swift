import AppKit
import Testing
@testable import LazyReorderDemo

/// Rows of 40 in a window of 640, the first one cut off at the top. No window is needed for it.
struct ExpectedRowsTests {
    private func rows(_ top: CGFloat = -14) -> ExpectedRows {
        ExpectedRows(items: (0..<100).map { DemoItem(id: $0, height: 40, hue: 0) }, visibleItem: 20, top: top)
    }
    private func tops(_ rows: ExpectedRows) -> [Int: CGFloat] { Dictionary(uniqueKeysWithValues: rows.seen.map { ($0.id, $0.top) }) }

    @Test func aRowInSightMovesOnlyTheOnesBelow() {
        var rows = rows()
        let before = tops(rows)
        #expect(rows.seen.count == 17 && before[20] == -14 && before[36] == 626)
        rows.setHeight(90, of: 24)
        let now = tops(rows)
        #expect((20...24).allSatisfy { now[$0] == before[$0] } && (25...34).allSatisfy { now[$0] == before[$0].map { $0 + 50 } } && now[36] == nil)
        rows.setHeight(40, of: 24)
        #expect(tops(rows) == before)
    }

    @Test(arguments: [3, 19, 40, 99]) func aRowOutOfSightMovesNothing(id: Int) {
        var rows = rows()
        let before = tops(rows)
        rows.setHeight(90, of: id)
        #expect(tops(rows) == before)
    }

    @Test func aRowThatIsCutOffStaysAtItsUpperEdgeAsLongAsItIsSeen() {
        var rows = rows()
        rows.setHeight(90, of: 20)
        #expect(tops(rows)[20] == -14 && tops(rows)[21] == 76)
        rows.setHeight(40, of: 20)
        #expect(tops(rows)[21] == 26)
        // Nothing of it would be left in sight there: then the ones below stay.
        rows.setHeight(10, of: 20)
        #expect(tops(rows)[20] == 16 && tops(rows)[21] == 26 && tops(rows)[19] == -24)
    }

    @Test func scrolledUpTheRowsAboveAreAsHighAsTheyAreNow() {
        var rows = rows()
        rows.setHeight(90, of: 19)
        rows.scroll(by: 40)
        #expect(tops(rows)[20] == 26 && tops(rows)[19] == -64 && !rows.isWhollySeen(19))
        rows.scroll(by: 80)
        #expect(tops(rows)[19] == 16 && rows.isWhollySeen(19))
    }

    @Test func theHalfUnderThePointerSaysWhere() {
        var rows = rows()
        #expect(rows.line(at: 430) == 426 && rows.before(at: 430) == 31 && rows.line(at: 450) == 466 && rows.before(at: 450) == 32)
        rows.setHeight(90, of: 24)
        #expect(rows.line(at: 430) == 436 && rows.before(at: 430) == 30)
        #expect(rows.with(rows.items.reversed()).items.first?.id == 99)
    }

    // MARK: What a check sees

    /// Every row in a gray of its own, the marked one apart.
    private func snapshot(_ rows: ExpectedRows, item: Int = 22, isHeld: Bool = false, line: CGFloat? = nil, picture: ClosedRange<Int>? = nil) -> DemoListWindow.WindowSnapshot {
        var colors = [DemoListWindow.PixelColor](repeating: .init(red: 0, green: 0, blue: 0), count: 640), own: [PixelRange] = []
        for row in rows.seen {
            let range = Int(max(0, row.top))..<Int(min(640, row.bottom)), gray = 10 + row.id % 24 * 5
            if row.id == item { own = [PixelRange(top: range.lowerBound, bottom: range.upperBound - 1)] }
            for y in range { colors[y] = .init(red: gray, green: gray, blue: gray) }
        }
        let marked = own + (picture.map { [PixelRange(top: $0.lowerBound, bottom: $0.upperBound)] } ?? [])
        return .init(scrollOffset: 0, line: line, marked: marked, dimmed: isHeld ? own : [], builtRows: 17, colors: .init(all: colors))
    }

    /// Rows that are two points off are found, and so is each other thing that could be wrong.
    @Test func whatIsNotInItsPlaceIsFound() {
        let before = rows(), first = snapshot(before), colors = before.colors(in: first, but: 22)
        #expect(colors.count == 16 && before.firstMismatch(in: first, colors: colors, item: 22) == nil)
        var after = before
        after.setHeight(90, of: 24)
        #expect(after.firstMismatch(in: snapshot(after), colors: colors, item: 22) == nil)
        #expect(after.firstMismatch(in: first, colors: colors, item: 22)?.contains("where Item 24 belongs") == true, "it has not changed yet")
        var off = before
        off.setHeight(92, of: 24)
        #expect(after.firstMismatch(in: snapshot(off), colors: colors, item: 22)?.contains("Item 25 belongs") == true, "two points too much")
        off = after
        off.scroll(by: 2)
        #expect(after.firstMismatch(in: snapshot(off), colors: colors, item: 22)?.contains("the item at") == true, "all of it moved")
        #expect(after.firstMismatch(in: snapshot(after, line: 300), colors: colors, item: 22)?.contains("should be gone") == true)
        #expect(after.firstMismatch(in: snapshot(after, isHeld: true), colors: colors, item: 22)?.contains("the item at") == true, "still dimmed")
    }

    @Test func whatIsNotRightWhileHeldIsFound() {
        let rows = rows(), colors = rows.colors(in: snapshot(rows), but: 22), pointer = CGPoint(x: 40, y: 430)
        func wrong(_ snapshot: DemoListWindow.WindowSnapshot) -> String? { rows.firstMismatch(in: snapshot, colors: colors, item: 22, pointer: pointer) }
        #expect(wrong(snapshot(rows, isHeld: true, line: 426, picture: 410...449)) == nil)
        #expect(wrong(snapshot(rows, isHeld: true, line: 466, picture: 410...449))?.contains("the line at 466") == true)
        #expect(wrong(snapshot(rows, isHeld: true, line: nil, picture: 410...449))?.contains("the line at none") == true)
        #expect(wrong(snapshot(rows, isHeld: true, line: 426, picture: 420...459))?.contains("the picture") == true)
        #expect(wrong(snapshot(rows, item: 23, isHeld: true, line: 426, picture: 410...449))?.contains("the item at") == true)
    }

    @Test func aHeightIsSetInEitherList() {
        var lists = DemoLists.sample(heights: .same)
        let isThere = lists.setHeight(90, of: 9_000), isInShort = lists.setHeight(70, of: 100_002), isNowhere = lists.setHeight(90, of: 50_000)
        #expect(isThere && isInShort && !isNowhere)
        #expect(lists.firstList.flatMap(\.items).filter { $0.height != 40 }.map(\.id) == [9_000] && lists.secondList.flatMap(\.items).filter { $0.height != 40 }.map(\.id) == [100_002])
    }
}

extension MainThreadTests {
    /// The checks of `--check heights` themselves, in windows beside every screen, as `GroupChecksTests` does it.
    @Suite struct HeightChecksTests {
        @Test func theChecksOfHeightsAreRight() async throws {
            let run = CheckRun(isOffScreen: true)
            let isRight = try await run.run(.heights)
            #expect(isRight && run.lines.count == 48, "\(run.lines.count): \(run.lines.filter { !$0.hasPrefix("PASS") })")
        }
    }
}
