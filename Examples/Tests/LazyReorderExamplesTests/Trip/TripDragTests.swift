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

        private func isLike(_ ink: TripColor, _ color: PagePicture.Color) -> Bool {
            abs(color.red - ink.red) + abs(color.green - ink.green) + abs(color.blue - ink.blue) < 0.1
        }

        /// In the light around the time at the line, left of its figures.
        private func lineStart(above id: String, _ page: HiddenPageWindow) throws -> CGPoint { CGPoint(x: 26, y: try page.frame(of: id).minY) }

        @Test func aDropLandsAtTheLineWithTheTimesRightAtOnceAndCanBeUndone() async throws {
            let page = try await trip()
            defer { page.close() }
            #expect(plan(page).starts(with: Self.friday))
            let castleIsAtNine = says(page, "castle", "9:00")
            #expect(castleIsAtNine)

            let place = try page.point(in: "castle", x: 0.6, y: 0.2)
            let line = try lineStart(above: "castle", page)
            try await page.hold("ginjinha", at: place)
            try await page.waitUntil("the day says when it would start") { says(page, "heading-friday", "From 9:00 to 9:30") }
            #expect(page.isShown("Let go, and it starts at 9:00."))
            let shown = try await page.stillPicture()
            #expect(isLike(TripInk.lamp, shown.color(at: line)), "the light around the time")
            #expect(isLike(TripInk.lamp, shown.color(at: CGPoint(x: 130, y: line.y))), "and the ray that comes from it")
            try await page.release()
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "ginjinha", "castle", "sardines"]))
            #expect(says(page, "ginjinha", "9:00") && says(page, "castle", "9:45"), "worked out anew with the drop")

            try await page.pressKey("z", modifiers: .command)
            #expect(plan(page).starts(with: Self.friday))
            #expect(says(page, "castle", "9:00"))
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(says(page, "castle", "9:45"))
        }

        @Test func anEntryGoesToAnotherDayAndBackToTheIdeas() async throws {
            let page = try await trip()
            defer { page.close() }
            // The viewpoint from Friday to the head of Saturday.
            try await page.dragAndDrop("viewpoint", to: try page.point(in: "jeronimos", x: 0.6, y: 0.2))
            #expect(plan(page).starts(with: ["flight-in", "tarts-chiado", "castle", "sardines", "hotel", "fado", "viewpoint", "jeronimos"]))
            #expect(says(page, "viewpoint", "9:30"))
            // The tarts to the ideas.
            try await page.dragAndDrop("tarts-chiado", to: try page.point(in: "bifana", y: 0.2))
            #expect(!plan(page).contains("tarts-chiado"))
            let tarts = try page.frame(of: "tarts-chiado"), bifana = try page.frame(of: "bifana")
            #expect(tarts.minX > 600 && abs(bifana.minY - tarts.maxY - TripSpace.part) < 1)
            let isSaid = page.isShown("is an idea again, in Food")
            #expect(isSaid)
        }

        @Test func aRefusedPlaceSaysWhyWhileTheEntryIsHeldAndTakesNothing() async throws {
            let page = try await trip()
            defer { page.close() }
            let reason = "The hotel expects you at 15:00, and you would arrive at 15:"
            // An hour and a half more before the hotel is too much.
            try await page.hold("tile-museum", at: try page.point(in: "hotel", x: 0.6, y: 0.2))
            try await page.waitUntil("the day says why") { page.isShown(reason) }
            let shown = try await page.stillPicture().color(at: try lineStart(above: "hotel", page))
            #expect(says(page, "heading-friday", reason) && !isLike(TripInk.lamp, shown), "the words are at the day, and there is no line")
            #expect(says(page, "heading-friday", "It would fit at"), "and what would work")
            let isAtTheFoot = page.shownElements.contains { $0.frame.minY > 1_350 && $0.texts.contains { $0.contains(reason) } }
            #expect(isAtTheFoot, "where the ticket in the hand never hides it")
            // Another place of the same day, refused for another reason.
            try await page.drag(to: try page.point(in: "flight-in", x: 0.6, y: 0.2))
            try await page.waitUntil("the reason of the new place") { page.isShown("Nothing fits before the flight lands.") && !page.isShown(reason) }
            try await page.release()
            #expect(plan(page).starts(with: Self.friday))
            let isStillSaid = page.isShown("Nothing fits before")
            #expect(!isStillSaid)
        }

        @Test func aBookedEntryIsNotDragged() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.hold("hotel", at: try page.point(in: "castle", x: 0.6, y: 0.2))
            // The rule refuses it as well, and would say so, if it were in the hand.
            let isHeld = page.isShown("is booked, so it stays where it is")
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
            let isSaid = page.isShown("National Tile Museum is now on Friday at 10:00.")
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
            let line = try lineStart(above: "castle", page)
            let held = try await page.stillPicture().color(at: line)
            #expect(isLike(TripInk.lamp, held) && says(page, "heading-friday", "From 9:00 to 9:30"))
            try await page.pressEscape()
            let after = try await page.stillPicture().color(at: line)
            #expect(!isLike(TripInk.lamp, after) && !says(page, "heading-friday", "From 9:00 to 9:30"))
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
            #expect(page.isShown("São Jorge Castle is now on Saturday at"))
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
            #expect(page.isShown("Belém Tower is now on Sunday at 9:30."))
        }

        @Test func theSearchFindsIdeasAndRainShowsWhatGetsWet() async throws {
            let page = try await trip()
            defer { page.close() }
            try await page.click("Search the ideas")
            try await page.type("ferry")
            #expect(page.shownFrame(of: "ferry") != nil && page.shownFrame(of: "bifana") == nil)
            #expect(says(page, "heading-outdoors", "1 found") && says(page, "heading-food", "nothing found"))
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

        /// Before the pointer is anywhere near them, the days say who has room, and one that has none lies in the dark.
        @Test func whileAnEntryIsHeldEveryDaySaysWhetherItHasRoom() async throws {
            let page = try await trip(height: 1_500)
            defer { page.close() }
            for day in ["friday", "saturday"] { try await page.click("heading-\(day)") }
            let sky = CGPoint(x: 10, y: try page.point(in: "tram-28", y: 0.9).y)
            let atRest = try await page.stillPicture().color(at: sky)
            let tile = try page.point(in: "tile-museum")
            try await page.hold("tile-museum", at: CGPoint(x: tile.x, y: tile.y + 30))
            try await page.waitUntil("Monday says why") { says(page, "heading-monday", "The tile museum is closed on Mondays.") }
            for day in ["friday", "saturday", "sunday"] { #expect(says(page, "heading-\(day)", "There is room for this.")) }
            let held = try await page.stillPicture().color(at: sky)
            #expect(held.red + held.green + held.blue < 0.7 * (atRest.red + atRest.green + atRest.blue), "\(atRest), then \(held)")
            try await page.pressEscape()
            let after = try await page.stillPicture().color(at: sky)
            #expect(after == atRest && says(page, "heading-monday", "Planned until"))
            try await page.release()
        }

        @Test(arguments: [true, false]) func aDayThatTheHeldEntryOpenedIsClosedAgain(byEscape: Bool) async throws {
            for _ in 0..<4 {
                let page = try await trip()
                defer { page.close() }
                // With Friday closed too, Sunday is seen while Saturday is open.
                for day in ["friday", "saturday"] { try await page.click("heading-\(day)") }
                let shown = page.shownElements, sunday = try page.frame(of: "heading-sunday")
                #expect(page.shownFrame(of: "jeronimos") == nil)
                try await page.hold("tile-museum", at: try page.point(in: "heading-saturday", x: 0.4))
                try await page.waitUntil("Saturday opens") { page.shownFrame(of: "jeronimos") != nil }
                try await page.waitUntilStill()
                #expect(try page.frame(of: "heading-sunday").minY > sunday.minY)
                if byEscape { try await page.pressEscape() } else { try await page.drag(to: CGPoint(x: -40, y: 300)) }
                try await page.release()
                let shownAfter = page.shownElements
                #expect(try page.frame(of: "heading-sunday") == sunday && plan(page).allSatisfy { !["jeronimos", "market-hall"].contains($0) })
                if byEscape { #expect(shownAfter == shown, "all is as it was") }
            }
        }

        /// What belongs together is nearer than what does not.
        @Test func aHeadingOfIdeasIsNearerToItsCardsThanToTheGroupBefore() async throws {
            let page = try await trip()
            defer { page.close() }
            let last = try page.frame(of: "sao-roque"), first = try page.frame(of: "bifana"), before = try page.frame(of: "belem-tower")
            #expect(try page.frame(of: "tile-museum").maxY + TripSpace.part == before.minY)
            // The name stands `part` below the edge of its heading.
            let name = first.minY - last.maxY - TripSpace.group - TripSpace.part
            #expect(name > 20 && name < 30, "24 above it and 12 below: \(name)")
        }

        /// There is no row at the pointer, so the time comes from the day itself.
        @Test func lettingGoIsSaidBeforehandInAnEmptyDayOnAClosedOneAndAmongTheIdeas() async throws {
            let page = try await trip()
            defer { page.close() }
            for day in ["friday", "saturday"] { try await page.click("heading-\(day)") }
            try await page.hold("tile-museum", at: try page.point(in: "empty-sunday", x: 0.4))
            try await page.waitUntil("Sunday") { page.isShown("Let go, and it starts at 10:00.") && says(page, "heading-sunday", "From 10:00 to 11:30") }
            #expect(!page.isShown("Drag an idea into a day."))
            try await page.drag(to: try page.point(in: "heading-saturday", x: 0.4))
            try await page.waitUntil("Saturday") { page.isShown("Let go, and it starts at 16:20.") && says(page, "heading-saturday", "From 16:20 to 17:50") }
            try await page.drag(to: try page.point(in: "pantheon", y: 0.2))
            try await page.waitUntil("the ideas") { page.isShown("Let go, and it waits among the ideas.") }
            try await page.release()
        }

        @Test func undoStandsBesideTheSentenceAfterADropAndNotBefore() async throws {
            let page = try await trip()
            defer { page.close() }
            #expect(page.shownFrame(of: "Undo") == nil && page.isShown("Drag an idea into a day."))
            try await page.dragAndDrop("ginjinha", to: try page.point(in: "castle", x: 0.6, y: 0.2))
            let sentence = try page.frame(of: "Ginjinha, one small glass is now on Friday at 9:00."), undo = try page.frame(of: "Undo")
            #expect(abs(sentence.midY - undo.midY) < 2 && undo.minX - sentence.maxX < 24)
            // With an entry in the hand the sentence is about that one, and nothing else at the foot moves.
            let startOver = try page.frame(of: "Start over")
            try await page.hold("bifana", at: try page.point(in: "flight-in", x: 0.6, y: 0.2))
            try await page.waitUntil("the reason") { page.isShown("Nothing fits before the flight lands.") }
            #expect(page.shownFrame(of: "Undo") == nil && page.shownFrame(of: "Start over") == startOver)
            try await page.pressEscape()
            try await page.waitUntil("Undo is back") { page.shownFrame(of: "Undo") != nil }
            try await page.release()
        }
    }
}
