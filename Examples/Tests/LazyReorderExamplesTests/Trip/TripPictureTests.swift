import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// Writes the pictures of the page, to be looked at. What can be told from them by a test is told here too.
    struct TripPictureTests {
        private static let sizes = [
            (name: "smallest", size: CGSize(width: 870, height: 720)), (name: "start", size: CGSize(width: 1_050, height: 800)),
            (name: "largest", size: CGSize(width: 1_600, height: 1_000)),
        ]

        @Test func thePageAtRestHeldAndRefused() async throws {
            for (name, size) in Self.sizes {
                let page = try await HiddenPageWindow(TripPage(), size: size)
                defer { page.close() }
                try await page.writePicture(named: "trip-\(name)-rest")
                try await page.hold("carmo", at: try page.point(in: "castle", x: 0.55, y: 0.42))
                try await page.writePicture(named: "trip-\(name)-held")
                try await page.drag(to: try page.point(in: "flight-in", x: 0.5, y: 0.2))
                try await page.waitUntil("the day says why") { page.isShown("Nothing fits before") }
                try await page.writePicture(named: "trip-\(name)-refused")
                try await page.pressEscape()
                try await page.release()
                try await page.dragAndDrop("carmo", to: try page.point(in: "castle", x: 0.55, y: 0.9))
                try await page.writePicture(named: "trip-\(name)-dropped")
            }
        }

        @Test func aWholeDayOfLightAndTheSameInTheRain() async throws {
            let page = try await HiddenPageWindow(TripPage(), size: CGSize(width: 1_050, height: 2_300))
            defer { page.close() }
            let clear = try await page.stillPicture()
            try await page.writePicture(named: "trip-all-days")
            // Left of the times, where nothing but the sky is: the first and the last entry of Friday.
            let dawn = clear.color(at: try page.point(in: "tarts-chiado", x: 0.01)), night = clear.color(at: try page.point(in: "fado", x: 0.01, y: 0.7))
            #expect(dawn.red > dawn.blue && night.blue > night.green)

            // The light goes with the entries: behind the sardines the castle is later in the day.
            try await page.click("castle")
            try await page.pressKey(.downArrow, modifiers: .option)
            let moved = try await page.stillPicture()
            let isAnotherLight = moved.color(at: try page.point(in: "sardines", x: 0.01)) != clear.color(at: try page.point(in: "sardines", x: 0.01))
            #expect(isAnotherLight)
            try await page.pressKey("z", modifiers: .command)

            try await page.click("If it rains")
            try await page.writePicture(named: "trip-rain")
        }

        @Test func anEntryThatMovesWithinItsDay() async throws {
            let page = try await HiddenPageWindow(TripPage(), size: CGSize(width: 1_050, height: 960))
            defer { page.close() }
            try await page.hold("castle", at: try page.point(in: "sardines", x: 0.4, y: 0.85))
            try await page.writePicture(named: "trip-moving-within-a-day")
            try await page.pressEscape()
            // Cut off at the lower edge of the list, and whole in the hand.
            let seen = try page.frame(of: "viewpoint"), there = CGPoint(x: seen.minX + 300, y: seen.minY - 160)
            try await page.press(at: CGPoint(x: there.x, y: seen.minY + 10))
            try await page.drag(to: there)
            try await page.writePicture(named: "trip-cut-row-held")
            let held = try await page.stillPicture()
            #expect(held.count(in: CGRect(x: there.x - 320, y: there.y - 120, width: 640, height: 240), where: isLit) > 60_000)
            try await page.pressEscape()
        }

        /// A row that is partly under the heading is whole in the hand, with the pointer on it.
        @Test func aRowThatIsCutOffAtTheTopIsWholeInTheHand() async throws {
            let page = try await HiddenPageWindow(TripPage(), size: CGSize(width: 1_050, height: 720))
            defer { page.close() }
            let listTop = try page.frame(of: "heading-friday").maxY
            var cut: CGRect?
            try await page.click("castle")
            for _ in 0..<5 where cut == nil {
                try await page.pressKey(.downArrow)
                cut = ["tarts-chiado", "castle", "sardines", "viewpoint"].compactMap(page.shownFrame).first { $0.minY < listTop - 20 && $0.maxY > listTop + 40 }
            }
            let row = try #require(cut, "a row partly under the heading")
            let taken = CGPoint(x: row.midX, y: row.maxY - 24), there = CGPoint(x: taken.x, y: taken.y + 180)
            try await page.press(at: taken)
            try await page.drag(to: there)
            let held = try await page.stillPicture()
            try await page.writePicture(named: "trip-row-cut-at-the-top-held")
            // As wide as the card, and as high as a title, a line and what is around them.
            let area = CGRect(x: there.x - 300, y: there.y - 120, width: 600, height: 240)
            let height = stride(from: area.minY, to: area.maxY, by: 1).filter { y in
                held.count(in: CGRect(x: area.minX, y: y, width: area.width, height: 1), where: isLit) > 400
            }.count
            #expect(height > 60 && height < 90, "\(height)")
        }

        /// The card may lie over the words of the heading, so it says the reason itself.
        @Test func aClosedDayThatRefusesIsReadOnTheHeldCard() async throws {
            let page = try await HiddenPageWindow(TripPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            for day in ["friday", "saturday", "monday"] { try await page.click("heading-\(day)") }
            let there = try page.point(in: "heading-monday", x: 0.3)
            try await page.hold("tile-museum", at: there)
            try await page.waitUntil("Monday says why") { page.isShown("closed on Mondays") }
            try await page.writePicture(named: "trip-closed-day-refuses")
            let picture = try await page.stillPicture()
            func isCard(_ color: PagePicture.Color) -> Bool { isLike(TripInk.card, color) }
            func isReason(_ color: PagePicture.Color) -> Bool { isLike(TripInk.attention, color) }
            // The words on the card: the rows of the picture where there is much of its color, and which of them have the reason's.
            let area = CGRect(x: there.x - 330, y: there.y - 120, width: 660, height: 240)
            let rows = stride(from: area.minY, to: area.maxY, by: 1).map { CGRect(x: area.minX, y: $0, width: area.width, height: 1) }
            let height = rows.filter { picture.count(in: $0, where: isCard) > 600 && picture.count(in: $0, where: isReason) > 8 }.count
            #expect(height > 14, "two lines of it, not two words: \(height)")
            try await page.pressEscape()
            try await page.release()
        }

        private func isLike(_ ink: TripColor, _ color: PagePicture.Color) -> Bool {
            abs(color.red - ink.red) + abs(color.green - ink.green) + abs(color.blue - ink.blue) < 0.06
        }

        private func isLit(_ color: PagePicture.Color) -> Bool { color.red > 0.95 && color.green > 0.9 && color.blue > 0.8 }

        @Test func searchedAndSelected() async throws {
            let page = try await HiddenPageWindow(TripPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            try await page.click("castle")
            try await page.click("Search the ideas")
            try await page.type("museum")
            try await page.writePicture(named: "trip-searched-and-selected")
            let isOnlyWhatWasFound = page.shownFrame(of: "tile-museum") != nil && page.shownFrame(of: "carmo") == nil
            #expect(isOnlyWhatWasFound)
        }

        @Test func aClosedDayWithAnEntryOnItAndAnEmptyOne() async throws {
            let page = try await HiddenPageWindow(TripPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            try await page.click("heading-friday")
            try await page.click("heading-saturday")
            try await page.writePicture(named: "trip-closed-days")
            try await page.hold("tile-museum", at: try page.point(in: "heading-saturday", x: 0.4))
            try await page.writePicture(named: "trip-closed-day-takes")
            try await page.drag(to: try page.point(in: "empty-sunday", x: 0.4))
            try await page.writePicture(named: "trip-empty-day-takes")
            try await page.drag(to: try page.point(in: "tram-28", x: 0.6))
            try await page.waitUntil("Monday says why") { page.isShown("closed on Mondays") }
            try await page.writePicture(named: "trip-closed-on-mondays")
            try await page.pressEscape()
        }

        @Test func theLinesOfWhatToTry() async throws {
            let page = try await HiddenPageWindow(TripWhatToTry(), size: CGSize(width: 336, height: 340))
            defer { page.close() }
            try await page.writePicture(named: "trip-what-to-try")
            let isLastLineShown = page.isShown("Let it rain.")
            #expect(isLastLineShown)
        }

        @Test func theThumbnailShowsTheLight() async throws {
            let page = try await HiddenPageWindow(TripThumbnail().frame(width: 44, height: 30), size: CGSize(width: 88, height: 60))
            defer { page.close() }
            let picture = try await page.stillPicture()
            try await page.writePicture(named: "trip-thumbnail")
            let dawn = picture.color(at: CGPoint(x: 23, y: 17)), noon = picture.color(at: CGPoint(x: 23, y: 29))
            #expect(dawn.red > dawn.blue && noon.blue > noon.red)
        }
    }
}
