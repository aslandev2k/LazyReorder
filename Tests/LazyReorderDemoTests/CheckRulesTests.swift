import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

/// What a run with `--check` is built on. The run itself needs a window on the screen.
struct CheckRulesTests {
    @Test func readsTheNameOfACheck() throws {
        #expect(try DemoCommand.parse(["--check", "edges"]) == .check(.edges))
        #expect(try DemoCommand.parse(["--check", "groups"]) == .check(.groups))
        #expect(try DemoCommand.parse(["--check", "lists"]) == .check(.lists))
        #expect(try DemoCommand.parse(["--check", "controls"]) == .check(.controls))
        #expect(try DemoCommand.parse(["--check", "cancel"]) == .check(.cancel) && CheckName.cancel.timeLimit <= 60)
        #expect(try DemoCommand.parse(["--check", "locks"]) == .check(.locks))
        #expect(try DemoCommand.parse(["--check", "heights"]) == .check(.heights))
        #expect(DemoCommand.helpText.contains("--check NAME") && CheckName.allCases.allSatisfy { DemoCommand.helpText.contains($0.rawValue) && $0.timeLimit <= 120 })
    }

    @Test(arguments: [["--check"], ["--check", "nothing"], ["--check", "edges", "more"]]) func refusesUnknownArguments(arguments: [String]) {
        #expect(throws: DemoCommand.UsageError.self) { try DemoCommand.parse(arguments) }
    }

    /// A heading of 36, then rows of 40.
    @Test(arguments: [(0, 0, 0), (55, 0, 0), (57, 0, 1), (97, 0, 2), (57, 400, 11), (636, 1_796, 60), (4, 0, 0)] as [(CGFloat, CGFloat, Int)])
    func thePlaceFollowsFromTheHeights(y: CGFloat, scrollOffset: CGFloat, rows: Int) {
        #expect(DemoListWindow.rowsAbove(y, scrollOffset: scrollOffset, count: 60) == rows)
    }

    @Test func theLineIsInTheList() {
        #expect(DemoListWindow.line(below: 2, scrollOffset: 0) == 116 && DemoListWindow.line(below: 2, scrollOffset: 100) == 16)
        #expect(DemoListWindow.line(below: 2, scrollOffset: 200) == 1 && DemoListWindow.line(below: 60, scrollOffset: 1_796) == 639)
    }

    /// Held in the middle, at 330 it is seen from 310 to 349. A line cuts it in two, or hides points at one end.
    @Test func thePictureTellsWhereThePointerIs() {
        func isAt(_ y: CGFloat, _ marked: [(Int, Int)], dimmed: [(Int, Int)] = [], grabOffsetY: CGFloat = 20, line: CGFloat? = nil) -> Bool {
            func ranges(_ all: [(Int, Int)]) -> [PixelRange] { all.map { PixelRange(top: $0.0, bottom: $0.1) } }
            return DemoListWindow.isPicture(DemoListWindow.WindowSnapshot(scrollOffset: 0, line: line, marked: ranges(marked), dimmed: ranges(dimmed), builtRows: 0), at: CGPoint(x: 40, y: y), grabOffsetY: grabOffsetY)
        }
        #expect(isAt(330, [(310, 349)]) && isAt(330, [(310, 314), (317, 349)]) && isAt(330, [(313, 349)], line: 311.5) && isAt(330, [(310, 346)], line: 348.5))
        // The point before it, 4 away.
        #expect(!isAt(330, [(314, 353)]) && !isAt(330, [(306, 345)]) && !isAt(330, [(309, 345)]) && !isAt(330, []))
        // Cut off by the window, and beside its own row.
        #expect(isAt(636, [(616, 637)], line: 639) && isAt(4, [(0, 23), (236, 275)], dimmed: [(236, 275)]) && !isAt(4, [(0, 23), (236, 275)]))
        #expect(isAt(4, [(0, 6), (10, 38)], grabOffsetY: 5) && !isAt(4, [(0, 6), (10, 38)]))
    }

    @Test func aWrongThingFailsAndSaysWhatWasWanted() async throws {
        let run = CheckRun(isOffScreen: true)
        #expect(run.check("one", true, seen: "1", wanted: "1") && !run.check("two", false, seen: "3", wanted: "2"))
        let isTold = try await run.check("three", within: 0.02, wanted: "4", { false }, seen: { "5" })
        #expect(!isTold && run.lines == ["PASS one: 1", "FAIL two: wanted 2, seen 3", "FAIL three: wanted 4 within 0.02 s, seen 5"])
    }

    /// Beside the screen the system is not asked: the test says it.
    @Test func aWrongThingNamesTheAppThatWasInFront() {
        let run = CheckRun(isOffScreen: true), why = ". Since the last check another app was in front, which may be why: "
        run.cameToFront("Mail")
        run.check("one", true, seen: "1", wanted: "1")
        // Mail still is, and Notes was for a moment.
        run.cameToFront("Notes")
        run.cameToFront(nil)
        run.check("two", false, seen: "1", wanted: "2")
        run.check("three", false, seen: "1", wanted: "2")
        #expect(run.lines == ["PASS one: 1", "FAIL two: wanted 2, seen 1\(why)Mail, Notes", "FAIL three: wanted 2, seen 1"])
    }
}
