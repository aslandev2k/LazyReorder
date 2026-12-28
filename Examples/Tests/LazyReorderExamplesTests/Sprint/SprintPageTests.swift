import AppKit
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page with real mouse and key events.
    struct SprintPageTests {
        /// So high that the issues of three sprints are seen at once, where a test needs them.
        private static let high = CGSize(width: 1_050, height: 1_200)

        /// The page with Sprint 25 opened too.
        private func page(size: CGSize = high) async throws -> HiddenPageWindow {
            let page = try await HiddenPageWindow(SprintPage(), size: size)
            try await page.click("Sprint 25")
            return page
        }

        /// The issues whose rows are seen in the sprints or in the backlog, from the top.
        private func order(_ page: HiddenPageWindow, _ issueIDs: [String]) -> [String] {
            issueIDs.compactMap { id in page.shownFrame(of: id).map { (id: id, y: $0.minY) } }.sorted { $0.y < $1.y }.map(\.id)
        }

        private let sprint25 = ["FT-224", "FT-227", "FT-226", "FT-229", "FT-232", "FT-231", "FT-234"]

        /// What the measure in the heading of a sprint says.
        private func measure(_ page: HiddenPageWindow, of sprint: String) throws -> String {
            let labels = page.shownElements.map(\.label)
            return String(try #require(labels.first { $0.hasPrefix("\(sprint): ") }).dropFirst(sprint.count + 2))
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
            #expect(try measure(page, of: "Sprint 25") == "36 / 30 pt, 6 over")
            let isSaid = page.isShown("FT-252 to Sprint 25")
            #expect(isSaid)

            try await page.pressKey("z", modifiers: .command)
            #expect(try page.frame(of: "FT-252").minX > page.frame(of: "FT-229").maxX, "back in the backlog")
            #expect(try measure(page, of: "Sprint 25") == "33 / 30 pt, 3 over")
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(order(page, sprint25 + ["FT-252"]) == moved)
        }

        @Test func anIssueGoesFromASprintBackToItsEpicAndToNoOther() async throws {
            let page = try await page()
            defer { page.close() }
            // FT-219 is an offline ticket: no place among the scanners, whatever the row.
            try await page.hold("FT-219", at: try page.point(in: "FT-258", x: 0.4, y: 0.75))
            try await page.waitUntil("the epic says why") { page.isShown("FT-219 belongs to Offline tickets") }
            try await page.drag(to: try page.point(in: "FT-252", x: 0.4, y: 0.25))
            try await page.waitUntil("its own epic does not refuse it") { !page.isShown("FT-219 belongs to Offline tickets") }
            try await page.release()
            #expect(order(page, ["FT-241", "FT-243", "FT-219", "FT-252"]) == ["FT-241", "FT-243", "FT-219", "FT-252"])
            #expect(try page.frame(of: "FT-219").minX == page.frame(of: "FT-252").minX)
        }

        @Test func aRefusedPlaceSaysWhyWhileTheIssueIsHeldAndTakesNothing() async throws {
            let page = try await page()
            defer { page.close() }
            // FT-226 waits for FT-224, the first of its sprint: its place is below it, in the same list.
            try await page.hold("FT-226", at: try page.point(in: "FT-224", x: 0.4, y: 0.25))
            try await page.waitUntil("the reason") { page.isShown("FT-226 waits for FT-224: below it only") }
            try await page.drag(to: try page.point(in: "FT-224", x: 0.4, y: 0.75))
            try await page.waitUntil("half a row on it is allowed") { !page.isShown("FT-226 waits for FT-224: below it only") }
            try await page.drag(to: try page.point(in: "FT-224", x: 0.4, y: 0.25))
            try await page.release()
            #expect(order(page, sprint25) == sprint25)
            // The heading has let go of the reason. It stays to be read in the line under the lists.
            let reasons = page.shownElements.filter { $0.texts.contains { $0.contains("waits for FT-224") } }
            #expect(reasons.count == 1 && reasons.allSatisfy { $0.frame.minY > 1_140 }, "\(reasons.map(\.frame))")
        }

        @Test func aSprintSaysWhatItsPointsWouldBeWhileAnIssueIsHeldOverIt() async throws {
            let page = try await page()
            defer { page.close() }
            // The active one has room for 3: FT-253 has 2, FT-258 has 5.
            try await page.hold("FT-253", at: try page.point(in: "FT-221", x: 0.4, y: 0.25))
            try await page.waitUntil("2 more fit") { (try? measure(page, of: "Sprint 24")) == "25 + 2 = 27 / 28 pt, 1 free" }
            try await page.pressEscape()
            try await page.release()
            #expect(try measure(page, of: "Sprint 24") == "25 / 28 pt, 3 free")

            try await page.hold("FT-258", at: try page.point(in: "FT-221", x: 0.4, y: 0.25))
            try await page.waitUntil("5 more do not") { (try? measure(page, of: "Sprint 24")) == "25 + 5 = 30 / 28 pt, 2 over" }
            try await page.waitUntil("the reason") { page.isShown("Room for 3 pt in Sprint 24, FT-258 has 5") }
            try await page.release()
            #expect(try measure(page, of: "Sprint 24") == "25 / 28 pt, 3 free")

            // The planned one is told what it would be too, and takes it.
            try await page.hold("FT-258", at: try page.point(in: "FT-227", x: 0.4, y: 0.25))
            try await page.waitUntil("over its capacity") { (try? measure(page, of: "Sprint 25")) == "33 + 5 = 38 / 30 pt, 8 over" }
            try await page.release()
            #expect(try measure(page, of: "Sprint 25") == "38 / 30 pt, 8 over")
        }

        // MARK: Headings

        @Test func aDropOnTheHeadingOfTheClosedEmptySprintGoesIntoIt() async throws {
            let page = try await page()
            defer { page.close() }
            #expect(try measure(page, of: "Sprint 26") == "0 / 24 pt, 24 free")
            try await page.dragAndDrop("FT-232", to: try page.point(in: "Sprint 26"))
            #expect(try measure(page, of: "Sprint 26") == "5 / 24 pt, 19 free")
            #expect(try measure(page, of: "Sprint 25") == "28 / 30 pt, 2 free")
            let row = page.shownFrame(of: "FT-232")
            #expect(row == nil, "the sprint is closed, as the page has it")
            try await page.click("Undo")
            #expect(try measure(page, of: "Sprint 26") == "0 / 24 pt, 24 free")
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

        @Test func aCompletedSprintTakesNothingAndSaysSo() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.hold("FT-253", at: try page.point(in: "Sprint 23"))
            try await page.waitUntil("the reason") { page.isShown("Sprint 23 is complete and takes nothing more") }
            try await page.release()
            let isAsBefore = page.isShown("24 of 26 pt")
            #expect(isAsBefore)

            // Its rows are locked: opened, none of them can be taken.
            try await page.click("Sprint 23")
            try await page.waitUntil("its rows are there") { page.shownFrame(of: "FT-201") != nil }
            try await page.dragAndDrop("FT-210", to: try page.point(in: "FT-221", x: 0.4, y: 0.25))
            #expect(try measure(page, of: "Sprint 24") == "25 / 28 pt, 3 free")
        }

        @Test func theHeadingOfASprintStaysInViewOverItsRows() async throws {
            let page = try await page(size: CGSize(width: 870, height: 720))
            defer { page.close() }
            let atRest = try page.frame(of: "Sprint 24").minY
            // Down into the next sprint, by the keys, until the first rows of this one are gone.
            try await page.click("FT-219")
            for _ in 0..<4 { try await page.pressKey(.downArrow) }
            try await page.waitUntil("the selected row is in view") { page.shownFrame(of: "FT-229") != nil }
            let listTop: CGFloat = 130
            let pinned = try page.frame(of: "Sprint 24").minY
            #expect(pinned < atRest && pinned >= listTop && pinned < listTop + 10, "at the top of the list: \(pinned)")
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
            try await page.click("FT-219")
            for _ in 0..<4 { try await page.pressKey(.downArrow) }
            try await page.waitUntil("the selected row is in view") { page.shownFrame(of: "FT-229") != nil }

            // The gap right of the dates, the space right of the measure, and the gap between an epic and its count.
            let sprint = try page.frame(of: "Sprint 24"), points = try page.frame(of: "Points of FT-229")
            let epic = try page.frame(of: "Offline tickets")
            let places = [
                CGPoint(x: 330, y: sprint.midY), CGPoint(x: points.midX, y: sprint.minY + 55), CGPoint(x: points.midX, y: sprint.minY + 80),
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
            #expect(try measure(page, of: "Sprint 26") == "5 / 24 pt, 19 free")
            let isSaid = page.isShown("FT-229 to Sprint 26")
            #expect(isSaid)
            for _ in 0..<2 { try await page.pressKey("z", modifiers: .command) }
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func aClickOnThePointsChangesThemAndTheMeasure() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("Points of FT-234")
            #expect(try measure(page, of: "Sprint 25") == "34 / 30 pt, 4 over")
            // A press that starts on the control drags nothing.
            try await page.dragAndDrop("Points of FT-234", to: try page.point(in: "FT-227", x: 0.4, y: 0.25))
            #expect(order(page, sprint25) == sprint25)
        }

        @Test func completingTheSprintSendsItsOpenIssuesOn() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("Complete sprint")
            let isCompleted = page.isShown("13 of 28 pt")
            #expect(isCompleted)
            #expect(try measure(page, of: "Sprint 25") == "45 / 30 pt, 15 over")
            #expect(order(page, ["FT-224", "FT-219", "FT-218", "FT-221"]) == ["FT-218", "FT-221", "FT-219", "FT-224"])
            try await page.pressKey("z", modifiers: .command)
            #expect(try measure(page, of: "Sprint 24") == "25 / 28 pt, 3 free")
            #expect(order(page, ["FT-218", "FT-221", "FT-219", "FT-224"]) == ["FT-218", "FT-221", "FT-219", "FT-224"], "open again")
        }

        @Test func theSearchFieldKeepsCommandZForItself() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("FT-227")
            try await page.pressKey(.downArrow, modifiers: .option)
            let moved = order(page, sprint25)
            try await page.click("Find an issue")
            try await page.type("pier")
            try await page.pressKey("z", modifiers: .command)
            #expect(order(page, sprint25) == moved && moved != sprint25)
            // A click on a row, the selected one too, gives the keys back to the plan.
            try await page.click("FT-227")
            try await page.pressKey(.upArrow, modifiers: .option)
            #expect(order(page, sprint25) == sprint25)
        }
    }
}
