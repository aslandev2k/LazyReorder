import AppKit
import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    struct TripDragTests {
        /// High enough to see a day and the start of the next one.
        private func trip(height: CGFloat = 1_400) async throws -> HiddenPageWindow {
            try await HiddenPageWindow(TripPage(), size: CGSize(width: 1_050, height: height))
        }

        private static let friday = ["flight-in", "tarts-chiado", "castle", "sardines", "hotel", "viewpoint", "fado"]

        /// The entries that are seen in the plan, from the top.
        private func plan(_ page: HiddenPageWindow) -> [String] {
            TripStart.groups.flatMap(\.entries).compactMap { entry in page.shownFrame(of: entry.id).map { (id: entry.id, frame: $0) } }
                .filter { $0.frame.minX < 100 }.sorted { $0.frame.minY < $1.frame.minY }.map(\.id)
        }

        private func says(_ page: HiddenPageWindow, _ id: String, _ text: String) -> Bool {
            page.shownElements.contains { $0.identifier == id && $0.texts.contains { $0.contains(text) } }
        }

        private func isPaper(_ color: PagePicture.Color) -> Bool { color.red > 0.9 && color.green > 0.88 && color.blue > 0.8 }

        @Test func aDropLandsAtTheLineWithTheTimesRightAtOnceAndCanBeUndone() async throws {
            let page = try await trip()
            defer { page.close() }
            #expect(plan(page).starts(with: Self.friday))
            let castleIsAtNine = says(page, "castle", "09:00")
            #expect(castleIsAtNine)

            let place = try page.point(in: "castle", x: 0.6, y: 0.2)
            // The bead of the line: right of the time, between the tarts and the castle.
            let bead = CGPoint(x: 110, y: try page.frame(of: "castle").minY)
            try await page.hold("ginjinha", at: place)
            try await page.waitUntil("the day says when it would start") { says(page, "heading-friday", "09:00 to 09:30") }
            let shown = try await page.stillPicture(), sky = TripLight.sky(at: TripTime(9)), color = shown.color(at: bead)
            #expect(abs(color.red - sky.red) + abs(color.green - sky.green) + abs(color.blue - sky.blue) < 0.03, "the light of nine: \(color)")
            #expect(isPaper(shown.color(at: CGPoint(x: 24, y: bead.y))) && isPaper(shown.color(at: CGPoint(x: 500, y: bead.y))), "the time and the thread")
            try await page.release()
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "ginjinha", "castle", "sardines"]))
            #expect(says(page, "ginjinha", "09:00") && says(page, "castle", "09:45"), "worked out anew with the drop")

            try await page.pressKey("z", modifiers: .command)
            #expect(plan(page).starts(with: Self.friday))
            #expect(says(page, "castle", "09:00"))
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(says(page, "castle", "09:45"))
        }

        @Test func anEntryGoesToAnotherDayAndBackToTheIdeas() async throws {
            let page = try await trip()
            defer { page.close() }
            // The viewpoint from Friday to the head of Saturday.
            try await page.dragAndDrop("viewpoint", to: try page.point(in: "jeronimos", x: 0.6, y: 0.2))
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "castle", "sardines", "hotel", "fado", "viewpoint", "jeronimos"]))
            #expect(says(page, "viewpoint", "09:30"))
            // The tarts to the ideas.
            try await page.dragAndDrop("tarts-chiado", to: try page.point(in: "bifana", y: 0.2))
            #expect(!plan(page).contains("tarts-chiado"))
            let tarts = try page.frame(of: "tarts-chiado"), bifana = try page.frame(of: "bifana")
            #expect(tarts.minX > 600 && abs(tarts.maxY - bifana.minY) < 1)
            let isSaid = page.isShown("is an idea again, in Food")
            #expect(isSaid)
        }

        @Test func aRefusedPlaceSaysWhyWhileTheEntryIsHeldAndTakesNothing() async throws {
            let page = try await trip()
            defer { page.close() }
            let reason = "The hotel expects you at 15:00, you would be there at 15:"
            // An hour and a half more before the hotel is too much.
            try await page.hold("tile-museum", at: try page.point(in: "hotel", x: 0.6, y: 0.2))
            try await page.waitUntil("the day says why") { page.isShown(reason) }
            let line = CGPoint(x: 24, y: try page.frame(of: "hotel").minY)
            let shown = try await page.stillPicture().color(at: line)
            #expect(says(page, "heading-friday", reason) && !isPaper(shown), "the words are at the day, and there is no line")
            let isAtTheFoot = page.shownElements.contains { $0.frame.minY > 1_350 && $0.texts.contains { $0.contains(reason) } }
            #expect(isAtTheFoot, "where the ticket in the hand never hides it")
            // Another place of the same day, refused for another reason.
            try await page.drag(to: try page.point(in: "flight-in", x: 0.6, y: 0.2))
            try await page.waitUntil("the reason of the new place") { page.isShown("Nothing goes before the flight in") && !page.isShown(reason) }
            try await page.release()
            #expect(plan(page).starts(with: Self.friday))
            let isStillSaid = page.isShown("Nothing goes before")
            #expect(!isStillSaid)
        }

        @Test func aBookedEntryIsNotDragged() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.hold("hotel", at: try page.point(in: "castle", x: 0.6, y: 0.2))
            // The rule refuses it as well, and would say so, if it were in the hand.
            let isHeld = page.isShown("is booked and stays where it is")
            #expect(!isHeld)
            try await page.release()
            #expect(plan(page).starts(with: Self.friday))
        }

        @Test func aClosedDayTakesAnEntryOnItsHeadingAtTheFirstPlaceThatIsRight() async throws {
            let page = try await trip(height: 900)
            defer { page.close() }
            try await page.click("heading-friday")
            #expect(!plan(page).contains("castle") && plan(page).contains("jeronimos"))
            try await page.dragAndDrop("tile-museum", to: try page.point(in: "heading-friday", x: 0.3))
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "tile-museum", "castle"]), "and the day is open, to show it")
            let isSaid = page.isShown("National Tile Museum: Friday at 10:00")
            #expect(isSaid)
        }

        @Test func aClosedDayWithNoPlaceSaysSoOnItsHeading() async throws {
            let page = try await trip(height: 1_400)
            defer { page.close() }
            for day in ["friday", "saturday", "sunday", "monday"] { try await page.click("heading-\(day)") }
            #expect(plan(page).isEmpty)
            try await page.hold("tile-museum", at: try page.point(in: "heading-monday", x: 0.3))
            try await page.waitUntil("Monday says why") { page.isShown("The tile museum is closed on Mondays") }
            try await page.release()
            let isAnIdea = try page.frame(of: "tile-museum").minX > 600
            #expect(isAnIdea)
        }

        @Test func aClosedDayOpensUnderAHeldEntryTakesItBetweenItsRowsAndStaysOpen() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.click("heading-friday")
            #expect(!plan(page).contains("castle"), "closed by the click")
            try await page.hold("ginjinha", at: try page.point(in: "heading-friday", x: 0.3))
            try await page.waitUntil("the day is open") { page.shownFrame(of: "castle") != nil }
            try await page.drag(to: try page.point(in: "castle", x: 0.6, y: 0.2))
            try await page.release()
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "ginjinha", "castle"]))
        }

        @Test func anEmptyDayTakesAnEntryOnItsWords() async throws {
            let page = try await trip()
            defer { page.close() }
            for day in ["friday", "saturday"] { try await page.click("heading-\(day)") }
            try await page.dragAndDrop("tile-museum", to: try page.point(in: "empty-sunday"))
            #expect(plan(page).first == "tile-museum" && says(page, "tile-museum", "10:00"), "the museum opens at ten")
        }

        @Test func escapeLetsTheEntryGoAndMovesNothing() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.hold("ginjinha", at: try page.point(in: "castle", x: 0.6, y: 0.2))
            let line = CGPoint(x: 24, y: try page.frame(of: "castle").minY)
            let held = try await page.stillPicture().color(at: line)
            #expect(isPaper(held) && says(page, "heading-friday", "09:00 to 09:30"))
            try await page.pressEscape()
            let after = try await page.stillPicture().color(at: line)
            #expect(!isPaper(after) && !says(page, "heading-friday", "09:00 to 09:30"))
            try await page.release()
            #expect(plan(page).starts(with: Self.friday))
        }

        @Test func theKeysChangeNothingWhileAnEntryIsHeld() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.click("castle")
            try await page.pressKey(.downArrow, modifiers: .option)
            let moved = ["flight-in", "tarts-chiado", "sardines", "castle", "hotel"]
            #expect(plan(page).starts(with: moved))
            try await page.hold("ginjinha", at: try page.point(in: "sardines", x: 0.6, y: 0.2))
            try await page.pressKey("z", modifiers: .command)
            try await page.pressKey("0")
            #expect(plan(page).starts(with: moved))
            try await page.release()
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "ginjinha", "sardines", "castle"]))
            try await page.pressKey("z", modifiers: .command)
            #expect(plan(page).starts(with: moved), "and after the drop they do again")
        }

        @Test func theHeadingOfADayStaysInViewOverItsRows() async throws {
            let page = try await trip(height: 720)
            defer { page.close() }
            let atRest = try page.frame(of: "heading-friday").minY
            try await page.click("castle")
            for _ in 0..<3 { try await page.pressKey(.downArrow) }
            try await page.waitUntil("the first row is scrolled away") { (page.shownFrame(of: "flight-in")?.maxY ?? 0) < atRest }
            let pinned = try page.frame(of: "heading-friday").minY
            #expect(abs(pinned - atRest) < 1, "\(pinned)")
        }

        @Test func aClosedGroupOfIdeasTakesAnEntryBackOnItsHeading() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.click("heading-food")
            #expect(page.shownFrame(of: "bifana") == nil && page.shownFrame(of: "ferry") != nil)
            try await page.dragAndDrop("tarts-chiado", to: try page.point(in: "heading-food"))
            #expect(!plan(page).contains("tarts-chiado"))
            let tarts = try page.frame(of: "tarts-chiado"), bifana = try page.frame(of: "bifana")
            #expect(tarts.minX > 600 && bifana.minX > 600, "and the group is open, to show it")
        }

        @Test func theKeysDoAllThatADragDoes() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.click("castle")
            try await page.pressKey(.downArrow, modifiers: .option)
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "sardines", "castle", "hotel"]))
            try await page.pressKey(.upArrow, modifiers: .option)
            #expect(plan(page).starts(with: Self.friday))
            try await page.pressKey("2")
            #expect(page.isShown("São Jorge Castle: Saturday at"))
            try await page.pressKey("z", modifiers: .command)
            try await page.pressKey("0")
            #expect(page.isShown("São Jorge Castle is an idea again"))
            try await page.pressKey("z", modifiers: .command)
            // The arrows alone select, and a key says why it can't.
            try await page.click("tile-museum")
            try await page.pressKey("4")
            #expect(page.isShown("The tile museum is closed on Mondays"))
            try await page.pressKey(.downArrow)
            try await page.pressKey("3")
            #expect(page.isShown("Belém Tower: Sunday at 09:30"))
        }

        @Test func theSearchFindsIdeasAndRainShowsWhatGetsWet() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.click("Search the ideas")
            try await page.type("ferry")
            #expect(page.shownFrame(of: "ferry") != nil && page.shownFrame(of: "bifana") == nil)
            #expect(page.isShown("Nothing here is called"))
            try await page.click("If it rains")
            #expect(says(page, "viewpoint", "Out in the rain") && !says(page, "castle", "Out in the rain"))
        }

        @Test func startOverIsAStepThatCanBeUndone() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.dragAndDrop("ginjinha", to: try page.point(in: "castle", x: 0.6, y: 0.2))
            try await page.click("Start over")
            #expect(plan(page).starts(with: Self.friday))
            try await page.click("Undo")
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "ginjinha"]))
        }
    }
}
