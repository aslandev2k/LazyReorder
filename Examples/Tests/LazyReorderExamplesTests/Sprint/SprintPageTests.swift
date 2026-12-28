import AppKit
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page with real mouse and key events.
    struct SprintPageTests {
        /// So high that the issues of three sprints are seen at once, where a test needs them.
        private static let high = CGSize(width: 1_050, height: 1_800)

        /// The page with Sprint 24 opened too.
        private func page(size: CGSize = high) async throws -> HiddenPageWindow {
            let page = try await HiddenPageWindow(SprintPage(), size: size)
            try await page.click("Sprint 24")
            return page
        }

        /// The issues whose rows are seen in the sprints or in the backlog, from the top.
        private func order(_ page: HiddenPageWindow, _ issueIDs: [String]) -> [String] {
            issueIDs.compactMap { id in page.shownFrame(of: id).map { (id: id, y: $0.minY) } }.sorted { $0.y < $1.y }.map(\.id)
        }

        private let sprint25 = ["FT-224", "FT-227", "FT-226", "FT-229", "FT-232", "FT-231", "FT-234"]

        /// What the bar in the heading of a sprint says.
        private func measure(_ page: HiddenPageWindow, of sprint: String) throws -> String {
            let labels = page.shownElements.map(\.label)
            // While an issue is held over the sprint, the sentence itself begins with the name.
            let label = try #require(labels.first { $0.hasPrefix("\(sprint): ") || $0.hasPrefix("\(sprint) would ") })
            return label.replacing("\(sprint): ", with: "")
        }

        // MARK: Drops

        @Test func aDropLandsAtTheLineAndCommandZTakesItBack() async throws {
            let page = try await page()
            defer { page.close() }
            #expect(order(page, sprint25 + ["FT-252"]).filter { $0 != "FT-252" } == sprint25)

            try await page.dragAndDrop("FT-252", to: try page.point(in: "FT-229", x: 0.4, y: 0.25))
            let moved = ["FT-224", "FT-227", "FT-226", "FT-252", "FT-229", "FT-232", "FT-231", "FT-234"]
            #expect(order(page, sprint25 + ["FT-252"]) == moved)
            #expect(try page.frame(of: "FT-252").minX == page.frame(of: "FT-229").minX, "in the sprint, not in the backlog")
            #expect(try measure(page, of: "Sprint 25") == "6 points too many, 36 of 30 points")
            let isSaid = page.isShown("Moved “Crash at start when the disk is full” to Sprint 25. It now has 6 points too many.")
            #expect(isSaid)

            try await page.pressKey("z", modifiers: .command)
            #expect(try page.frame(of: "FT-252").minX > page.frame(of: "FT-229").maxX, "back in the backlog")
            #expect(try measure(page, of: "Sprint 25") == "3 points too many, 33 of 30 points")
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(order(page, sprint25 + ["FT-252"]) == moved)
        }

        @Test func anIssueGoesFromASprintBackToItsEpicAndToNoOther() async throws {
            let page = try await page()
            defer { page.close() }
            // FT-219 is an offline ticket: no place among the scanners, whatever the row.
            try await page.hold("FT-219", at: try page.point(in: "FT-258", x: 0.4, y: 0.75))
            try await page.waitUntil("the epic says why") { page.isShown("This one belongs to Offline tickets. Drop it there, or into a sprint.") }
            try await page.drag(to: try page.point(in: "FT-252", x: 0.4, y: 0.25))
            try await page.waitUntil("its own epic does not refuse it") { !page.isShown("This one belongs to Offline tickets. Drop it there, or into a sprint.") }
            try await page.release()
            #expect(order(page, ["FT-241", "FT-243", "FT-219", "FT-252"]) == ["FT-241", "FT-243", "FT-219", "FT-252"])
            #expect(try page.frame(of: "FT-219").minX == page.frame(of: "FT-252").minX)
        }

        @Test func aRefusedPlaceSaysWhyWhileTheIssueIsHeldAndTakesNothing() async throws {
            let page = try await page()
            defer { page.close() }
            // FT-226 waits for FT-224, the first of its sprint: its place is below it, in the same list.
            try await page.hold("FT-226", at: try page.point(in: "FT-224", x: 0.4, y: 0.25))
            try await page.waitUntil("the reason") { page.isShown("This one waits for “Sign tickets, so that a copy is noticed”. Drop it below that one.") }
            try await page.drag(to: try page.point(in: "FT-224", x: 0.4, y: 0.75))
            try await page.waitUntil("half a row on it is allowed") { !page.isShown("This one waits for “Sign tickets, so that a copy is noticed”. Drop it below that one.") }
            try await page.drag(to: try page.point(in: "FT-224", x: 0.4, y: 0.25))
            try await page.release()
            #expect(order(page, sprint25) == sprint25)
            // The heading has let go of the reason. It stays to be read in the line at the bottom.
            let reasons = page.shownElements.filter { $0.texts.contains { $0.contains("Drop it below that one") } }
            #expect(reasons.count == 1 && reasons.allSatisfy { $0.frame.minY > Self.high.height - 60 }, "\(reasons.map(\.frame))")
        }

        @Test func aSprintSaysWhatItsPointsWouldBeWhileAnIssueIsHeldOverIt() async throws {
            let page = try await page()
            defer { page.close() }
            // The active one has room for 3: FT-253 has 2, FT-258 has 5.
            try await page.hold("FT-253", at: try page.point(in: "FT-221", x: 0.4, y: 0.25))
            try await page.waitUntil("2 more fit") { (try? measure(page, of: "Sprint 24")) == "Sprint 24 would have room for 1 more point, 27 of 28 points" }
            try await page.pressEscape()
            try await page.release()
            #expect(try measure(page, of: "Sprint 24") == "Room for 3 more points, 25 of 28 points")

            try await page.hold("FT-258", at: try page.point(in: "FT-221", x: 0.4, y: 0.25))
            try await page.waitUntil("5 more do not") { (try? measure(page, of: "Sprint 24")) == "Sprint 24 would have 2 points too many, 30 of 28 points" }
            try await page.waitUntil("the reason") { page.isShown("Sprint 24 has room for 3 points, and this one has 5. Move something out first") }
            try await page.release()
            #expect(try measure(page, of: "Sprint 24") == "Room for 3 more points, 25 of 28 points")

            // The planned one is told what it would be too, and takes it.
            try await page.hold("FT-258", at: try page.point(in: "FT-227", x: 0.4, y: 0.25))
            try await page.waitUntil("over its capacity") { (try? measure(page, of: "Sprint 25")) == "Sprint 25 would have 8 points too many, 38 of 30 points" }
            try await page.release()
            #expect(try measure(page, of: "Sprint 25") == "8 points too many, 38 of 30 points")
        }

        // MARK: Headings

        @Test func aDropOnTheHeadingOfTheClosedEmptySprintGoesIntoIt() async throws {
            let page = try await page()
            defer { page.close() }
            #expect(try measure(page, of: "Sprint 26") == "Room for 24 points, 0 of 24 points")
            try await page.dragAndDrop("FT-232", to: try page.point(in: "Sprint 26"))
            #expect(try measure(page, of: "Sprint 26") == "Room for 19 more points, 5 of 24 points")
            #expect(try measure(page, of: "Sprint 25") == "Room for 2 more points, 28 of 30 points")
            let row = page.shownFrame(of: "FT-232")
            #expect(row == nil, "the sprint is closed, as the page has it")
            try await page.click("Undo")
            #expect(try measure(page, of: "Sprint 26") == "Room for 24 points, 0 of 24 points")
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func anIssueHeldOnTheHeadingOfAClosedSprintOpensIt() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.dragAndDrop("FT-232", to: try page.point(in: "Sprint 26"))
            let isClosed = page.shownFrame(of: "FT-232") == nil
            #expect(isClosed)
            try await page.hold("FT-231", at: try page.point(in: "Sprint 26"))
            try await page.waitUntil("it opens") { page.shownFrame(of: "FT-232") != nil }
            try await page.drag(to: try page.point(in: "FT-232", x: 0.4, y: 0.25))
            try await page.release()
            #expect(order(page, ["FT-232", "FT-231"]) == ["FT-231", "FT-232"], "among its rows, and the sprint stays open")
        }

        @Test(arguments: [true, false]) func aSprintThatTheHeldIssueOpenedIsClosedAgain(byEscape: Bool) async throws {
            for _ in 0..<4 {
                let page = try await HiddenPageWindow(SprintPage(), size: Self.high)
                defer { page.close() }
                let next = try page.frame(of: "Sprint 25")
                try await page.hold("FT-252", at: try page.point(in: "Sprint 24"))
                try await page.waitUntil("it opens") { page.shownFrame(of: "FT-219") != nil }
                try await page.waitUntilStill()
                if byEscape { try await page.pressEscape() } else { try await page.drag(to: CGPoint(x: -40, y: 300)) }
                try await page.release()
                let row = page.shownFrame(of: "FT-219")
                #expect(row == nil)
                #expect(try page.frame(of: "Sprint 25") == next, "to the point: the heading has less space at its end again")
            }
        }

        @Test func theNextSprintStandsAsFarBelowASprintThatTheDragOpenedAsAfterTheDrop() async throws {
            let page = try await HiddenPageWindow(SprintPage(), size: Self.high)
            defer { page.close() }
            func gap() throws -> CGFloat {
                try #require(page.shownFrame(of: "Sprint 25")).minY - (try #require(page.shownFrame(of: "FT-219"))).maxY
            }
            let top = page.shownFrame(of: "Sprint 25")?.minY
            try await page.hold("FT-252", at: try page.point(in: "Sprint 24"))
            let topWhileHeld = page.shownFrame(of: "Sprint 25")?.minY
            #expect(topWhileHeld == top, "nothing moves when an issue is taken")
            try await page.waitUntil("it opens") { page.shownFrame(of: "FT-219") != nil }
            try await page.waitUntilStill()
            let gapWhileHeld = try gap()
            try await page.drag(to: try page.point(in: "FT-219", x: 0.4, y: 0.25))
            try await page.release()
            #expect(try measure(page, of: "Sprint 24") == "Full, to the last point, 28 of 28 points")
            #expect(abs(try gap() - gapWhileHeld) < 0.5)
        }

        @Test func aCompletedSprintTakesNothingAndSaysSo() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.hold("FT-253", at: try page.point(in: "Sprint 23"))
            try await page.waitUntil("the reason") { page.isShown("Sprint 23 is finished and takes nothing more. Choose a later one.") }
            try await page.release()
            let isAsBefore = page.isShown("Sprint 23: 24 of 26 points")
            #expect(isAsBefore)

            // Its rows are locked: opened, none of them can be taken.
            try await page.click("Sprint 23")
            try await page.waitUntil("its rows are there") { page.shownFrame(of: "FT-201") != nil }
            try await page.dragAndDrop("FT-210", to: try page.point(in: "FT-221", x: 0.4, y: 0.25))
            #expect(try measure(page, of: "Sprint 24") == "Room for 3 more points, 25 of 28 points")
        }

        @Test func theHeadingOfASprintStaysInViewOverItsRows() async throws {
            let page = try await page(size: CGSize(width: 870, height: 720))
            defer { page.close() }
            let atRest = try page.frame(of: "Sprint 24").minY
            // Down into the next sprint, by the keys, until the first rows of this one are gone.
            try await page.click("FT-221")
            for _ in 0..<3 { try await page.pressKey(.downArrow) }
            try await page.waitUntil("the selected row is in view") { page.shownFrame(of: "FT-227") != nil }
            // The name stands under the space that its heading adds after a closed sprint: 32, less the 6 which that one has.
            let listTop: CGFloat = 128, nameTop = listTop + 26
            let pinned = try page.frame(of: "Sprint 24").minY
            #expect(pinned < atRest && abs(pinned - nameTop) < 5, "at the top of the list: \(pinned)")
            let firstRowY = page.shownFrame(of: "FT-212")?.minY ?? 0
            #expect(firstRowY < listTop, "the first row of it is scrolled away: \(firstRowY)")
        }

        @Test func aHeadingOverRowsLetsNoClickThroughToThem() async throws {
            let page = try await page(size: CGSize(width: 870, height: 720))
            defer { page.close() }
            // In both lists down by the keys, until rows lie under the first heading.
            try await page.click("FT-241")
            for _ in 0..<8 { try await page.pressKey(.downArrow) }
            try await page.waitUntil("the selected row is in view") { page.shownFrame(of: "FT-250") != nil }
            try await page.click("FT-221")
            for _ in 0..<3 { try await page.pressKey(.downArrow) }
            try await page.waitUntil("the selected row is in view") { page.shownFrame(of: "FT-227") != nil }

            // The first rows of the sprint do lie under its heading.
            let sprint = try page.frame(of: "Sprint 24")
            // Its name stands on cards of the sprints too, at the left.
            let epic = try #require(page.shownElements.first { $0.label == "Offline tickets" && $0.frame.minX > 440 }?.frame)
            let capacity = try #require(page.shownElements.first { $0.label.hasPrefix("Sprint 24: ") }?.frame)
            #expect((page.shownFrame(of: "FT-218")?.minY ?? 0) < capacity.minY)
            // The space above the name, the dates right of it, the bed of the bar where it is empty, the gap between the two halves
            // of the sentence, and the one between an epic and its count.
            let places = [
                CGPoint(x: sprint.midX, y: sprint.minY - 10), CGPoint(x: sprint.maxX + 40, y: sprint.midY),
                CGPoint(x: capacity.maxX - 12, y: capacity.minY + 12), CGPoint(x: capacity.midX, y: capacity.maxY - 8),
                CGPoint(x: epic.maxX + 20, y: epic.midY),
            ]
            // A row that is selected or has other points changes the picture. Nothing is hovered after the first click.
            try await click(CGPoint(x: 300, y: 60), in: page)
            let before = try await page.stillPicture()
            for place in places {
                try await click(place, in: page)
                #expect(try await page.stillPicture() == before, "after a click at \(place)")
            }
        }

        private func click(_ point: CGPoint, in page: HiddenPageWindow) async throws {
            try await page.press(at: point)
            try await page.release()
        }

        // MARK: Keys, points, the end of a sprint

        @Test func escapeLetsTheIssueGoAndMovesNothing() async throws {
            let page = try await page()
            defer { page.close() }
            let rest = try await page.stillPicture()
            try await page.hold("FT-231", at: try page.point(in: "FT-227", x: 0.4, y: 0.25))
            #expect(try await page.stillPicture() != rest)
            try await page.pressEscape()
            #expect(try await page.stillPicture() == rest, "no line, no picture and no mark is left")
            try await page.release()
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func nothingIsUndoneWhileAnIssueIsHeld() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.dragAndDrop("FT-227", to: try page.point(in: "FT-229", x: 0.4, y: 0.25))
            let moved = order(page, sprint25)
            #expect(moved != sprint25)
            try await page.hold("FT-231", at: try page.point(in: "FT-229", x: 0.4, y: 0.25))
            try await page.pressKey("z", modifiers: .command)
            #expect(order(page, sprint25) == moved)
            try await page.pressEscape()
            try await page.release()
            try await page.pressKey("z", modifiers: .command)
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func theArrowsSelectAndWithOptionTheyMove() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("FT-227")
            try await page.pressKey(.downArrow, modifiers: .option)
            #expect(order(page, sprint25) == ["FT-224", "FT-226", "FT-227", "FT-229", "FT-232", "FT-231", "FT-234"])
            // The next one down is FT-229, and it goes on to Sprint 26.
            try await page.pressKey(.downArrow)
            try await page.pressKey(.rightArrow, modifiers: .option)
            #expect(try measure(page, of: "Sprint 26") == "Room for 19 more points, 5 of 24 points")
            let isSaid = page.isShown("Moved “Refund to the card that paid” to Sprint 26.")
            #expect(isSaid)
            for _ in 0..<2 { try await page.pressKey("z", modifiers: .command) }
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func aClickOnThePointsChangesThemAndTheMeasure() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("Estimate of Group refunds are a cent off")
            #expect(try measure(page, of: "Sprint 25") == "4 points too many, 34 of 30 points")
            // A press that starts on the control drags nothing.
            try await page.dragAndDrop("Estimate of Group refunds are a cent off", to: try page.point(in: "FT-227", x: 0.4, y: 0.25))
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func completingTheSprintSendsItsOpenIssuesOn() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("Finish sprint")
            let isCompleted = page.isShown("Sprint 24: 13 of 28 points")
            #expect(isCompleted)
            #expect(try measure(page, of: "Sprint 25") == "15 points too many, 45 of 30 points")
            #expect(order(page, ["FT-224", "FT-219", "FT-218", "FT-221"]) == ["FT-218", "FT-221", "FT-219", "FT-224"])
            try await page.pressKey("z", modifiers: .command)
            #expect(try measure(page, of: "Sprint 24") == "Room for 3 more points, 25 of 28 points")
            #expect(order(page, ["FT-218", "FT-221", "FT-219", "FT-224"]) == ["FT-218", "FT-221", "FT-219", "FT-224"], "open again")
        }

        @Test func theSearchFieldKeepsCommandZForItself() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("FT-227")
            try await page.pressKey(.downArrow, modifiers: .option)
            let moved = order(page, sprint25)
            try await page.click("Find an issue or a person")
            try await page.type("pier")
            try await page.pressKey("z", modifiers: .command)
            #expect(order(page, sprint25) == moved && moved != sprint25)
            // A click on a row, the selected one too, gives the keys back to the plan.
            try await page.click("FT-227")
            try await page.pressKey(.upArrow, modifiers: .option)
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func aClickOnAPersonMarksTheirIssuesAndASecondOneShowsAllAgain() async throws {
            let page = try await page()
            defer { page.close() }
            let rest = try await page.stillPicture()
            try await page.click("Ines Moreau: 13 points, the most")
            try await page.waitUntil("how many they are") { page.isShown("6 found") }
            #expect(try await page.stillPicture() != rest)
            #expect(order(page, sprint25) == sprint25, "the others keep their place")
            try await page.click("Ines Moreau: 13 points, the most")
            let isSearching = page.isShown("found")
            #expect(!isSearching)
        }

        @Test func aClickOnAPieceOfTheBarShowsItsIssueInTheClosedSprint() async throws {
            let page = try await HiddenPageWindow(SprintPage(), size: Self.high)
            defer { page.close() }
            try await page.click("Sprint 25")
            let isClosed = page.shownFrame(of: "FT-227") == nil
            #expect(isClosed)
            // The second piece: 8 points of 33 come before it, and it has 5.
            let bar = try #require(page.shownElements.first { $0.label.hasPrefix("Sprint 25: ") }?.frame)
            try await click(CGPoint(x: bar.minX + bar.width * 10 / 33, y: bar.minY + 14), in: page)
            try await page.waitUntil("its card is there") { page.shownFrame(of: "FT-227") != nil }
            // It is the selected one: the keys move it.
            try await page.pressKey(.upArrow, modifiers: .option)
            #expect(order(page, ["FT-224", "FT-227"]) == ["FT-227", "FT-224"])
        }

        @Test func thePageSaysWhatNeedsALookAndTheWordsFollowAMove() async throws {
            let page = try await page()
            defer { page.close() }
            let isSaid = page.isShown("Sprint 25 has 3 points too many, and 3 issues still need an estimate.")
            #expect(isSaid)
            try await page.dragAndDrop("FT-232", to: try page.point(in: "Sprint 26"))
            let isSolved = page.isShown("Every sprint fits. 3 issues still need an estimate.")
            #expect(isSolved)
            // What was done stands beside the button that takes it back.
            let note = try page.frame(of: "Moved “Timetable in four languages” to Sprint 26."), undo = try page.frame(of: "Undo")
            #expect(abs(note.midY - undo.midY) < 4 && undo.minX > note.maxX && undo.minX < note.maxX + 20, "\(note), \(undo)")
        }
    }
}
