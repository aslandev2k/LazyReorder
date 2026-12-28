import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    /// The hovers of `--check controls`, in a window beside every screen. The test says which hover is told and whether the
    /// pointer is hidden, so neither the real pointer nor what someone types changes the outcome.
    @Suite(.serialized) struct ControlChecksTests {
        /// The lines of the hovers, when no hover is told from the start or from the drop on.
        private func lines(isPointerHidden: Bool, toldUntilTheDrop: Bool, isShownOnceHeld: Bool = false) async throws -> [String] {
            let run = CheckRun(isOffScreen: true)
            run.isPointerHidden = { [unowned run] in isPointerHidden && !(isShownOnceHeld && run.lines.contains { $0.contains("an item is held") }) }
            run.hover = { list, point in
                guard toldUntilTheDrop, list.model.movesSinceReset.isEmpty else { return }
                let log = list.model.controls
                for item in log.hovered { log.hover(item, false) }
                log.hover(Int((point.y - DemoGroup.headingHeight) / DemoHeights.same.height(of: 0)), true)
            }
            defer { run.closeList() }
            try await run.checkHover(MenuWatch())
            return run.lines
        }

        /// The word each line begins with, and what it is about.
        private func short(_ lines: [String]) -> [String] { lines.map { String($0.prefix { $0 != ":" }) } }

        /// The pointer comes into the window over Item 1, which AppKit alone may tell, so that one is not asked for here.
        @Test func aFirstHoverThatFailsEndsTheHovers() async throws {
            let lines = try await lines(isPointerHidden: false, toldUntilTheDrop: false)
            #expect(short(lines).last?.hasPrefix("FAIL the pointer over Item ") == true, "\(lines)")
            #expect(short(lines).dropLast().allSatisfy { $0 == "PASS the pointer over Item 1 is told" }, "\(lines)")
        }

        /// What needs no hover is checked all the same.
        @Test func hoversThatCouldNotBeCheckedLeaveTheRestOfTheChecks() async throws {
            let lines = try await lines(isPointerHidden: true, toldUntilTheDrop: false)
            #expect(short(lines).first?.hasSuffix("the pointer over Item 1 is told") == true, "\(lines)")
            #expect(Array(short(lines).dropFirst()) == [4, 6, 2].map { "NOT CHECKED the pointer over Item \($0) is told" } + [
                "PASS an item is held over other rows",
                "NOT CHECKED no other row changes meanwhile",
                "NOT CHECKED after the drop the pointer over Item 12 is told",
                "NOT CHECKED after the drop the pointer over Item 13 is told",
                "PASS nothing is left of the drag",
            ], "\(lines)")
        }

        /// Hidden as the drag begins and shown when the rows are looked at: what happened in between is not known.
        @Test func aPointerHiddenAsTheDragBeginsSaysNothingOfTheOtherRows() async throws {
            let lines = try await lines(isPointerHidden: true, toldUntilTheDrop: true, isShownOnceHeld: true)
            #expect(short(lines).contains("NOT CHECKED no other row changes meanwhile"), "\(lines)")
        }

        @Test(arguments: [(true, "NOT CHECKED"), (false, "FAIL")])
        func aHoverNotToldFailsOnlyWithThePointerShown(isPointerHidden: Bool, word: String) async throws {
            let lines = try await lines(isPointerHidden: isPointerHidden, toldUntilTheDrop: true)
            // With the pointer hidden, that no other row changes says nothing either.
            let meanwhile = isPointerHidden ? "NOT CHECKED" : "PASS"
            #expect(short(lines) == [1, 4, 6, 2].map { "PASS the pointer over Item \($0) is told" } + [
                "PASS an item is held over other rows",
                "\(meanwhile) no other row changes meanwhile",
                "\(word) after the drop the pointer over Item 12 is told",
                "\(word) after the drop the pointer over Item 13 is told",
                "PASS nothing is left of the drag",
            ], "\(lines)")
        }
    }
}
