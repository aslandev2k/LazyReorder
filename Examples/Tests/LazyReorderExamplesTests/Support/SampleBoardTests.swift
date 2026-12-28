import AppKit
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// What a test of a page can do, each on the small board, and with it what `Shared/` does.
    struct SampleBoardTests {
        private static let size = CGSize(width: 640, height: 420)

        private func board() async throws -> HiddenPageWindow {
            try await HiddenPageWindow(SampleBoard(), size: Self.size)
        }

        /// The cards of each column, from the top.
        private func order(_ page: HiddenPageWindow) -> [[String]] {
            let cards = (1...5).compactMap { number in
                page.shownFrame(of: "Card \(number)").map { (name: "Card \(number)", frame: $0) }
            }.sorted { $0.frame.minY < $1.frame.minY }
            return [cards.filter { $0.frame.midX < 300 }.map(\.name), cards.filter { $0.frame.midX >= 300 }.map(\.name)]
        }

        private let start = [["Card 1", "Card 2", "Card 3"], ["Card 4", "Card 5"]]

        @Test func aDropLandsAtTheLineAndTheShortcutsUndoAndRedoIt() async throws {
            let page = try await board()
            defer { page.close() }
            #expect(order(page) == start)

            try await page.dragAndDrop("Card 1", to: try page.point(in: "Card 5", y: 0.25))
            #expect(order(page) == [["Card 2", "Card 3"], ["Card 4", "Card 1", "Card 5"]])
            let isSaid = page.isShown("Moved Card 1 to Done")
            #expect(isSaid)

            try await page.pressKey("z", modifiers: .command)
            #expect(order(page) == start)
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(order(page) == [["Card 2", "Card 3"], ["Card 4", "Card 1", "Card 5"]])
            try await page.click("Undo")
            #expect(order(page) == start)
        }

        @Test func aRefusedPlaceSaysWhyWhileTheCardIsHeldAndTakesNothing() async throws {
            let page = try await board()
            defer { page.close() }
            let isSaidBefore = page.isShown("Done takes no drafts")
            #expect(!isSaidBefore)

            try await page.hold("Card 2", at: try page.point(in: "Card 5", y: 0.25))
            try await page.waitUntil("the column says why it refuses") { page.isShown("Done takes no drafts") }

            try await page.release()
            #expect(order(page) == start)
            let isSaidAfter = page.isShown("Done takes no drafts") || page.isShown("Moved")
            #expect(!isSaidAfter)
        }

        @Test func theReasonIsTheOneOfThePlaceUnderThePointer() async throws {
            let page = try await board()
            defer { page.close() }
            let drafts = "Done takes no drafts", first = "Nothing goes above the first card"

            try await page.hold("Card 2", at: try page.point(in: "Card 5", y: 0.25))
            try await page.waitUntil("the reason of this place") { page.isShown(drafts) }
            // Another place of the same column, refused too.
            try await page.drag(to: try page.point(in: "Card 4", y: 0.25))
            try await page.waitUntil("the reason of the new place") { page.isShown(first) && !page.isShown(drafts) }
            try await page.drag(to: try page.point(in: "Card 5", y: 0.25))
            try await page.waitUntil("the reason of the first place again") { page.isShown(drafts) && !page.isShown(first) }
            try await page.release()
            #expect(order(page) == start)
        }

        @Test func escapeLetsTheCardGoAndMovesNothing() async throws {
            let page = try await board()
            defer { page.close() }
            let place = try page.point(in: "Card 5", y: 0.25)
            try await page.hold("Card 1", at: place)
            let held = try await page.stillPicture()

            try await page.pressEscape()
            let after = try await page.stillPicture()
            #expect(held.count(where: isGreen) > 0 && after.count(where: isGreen) == 0, "the line is gone at once")
            try await page.release()
            #expect(order(page) == start)
        }

        @Test func aPictureShowsTheHeldCardTheLineAndTheMarks() async throws {
            let page = try await board()
            defer { page.close() }
            let rest = try await page.stillPicture()
            let restFile = try await page.writePicture(named: "sample-rest")
            // Right of the cards of "Done" and below them: nothing but the window there at rest.
            let place = try page.point(in: "Card 5", x: 0.8, y: 0.9)
            try await page.hold("Card 1", at: CGPoint(x: place.x, y: place.y + 4))
            let held = try await page.stillPicture()
            let heldFile = try await page.writePicture(named: "sample-held")

            // The held card hangs below the last one, where the pointer took it along.
            let underThePointer = CGPoint(x: place.x - 20, y: place.y + 14)
            #expect(!isRed(rest.color(at: underThePointer)) && isRed(held.color(at: underThePointer)), "the picture")
            #expect(rest.count(where: isGreen) == 0 && held.count(where: isGreen) > 100, "the line")
            #expect(rest.count(where: isBlue) == 0 && held.count(where: isBlue) > 100, "the border of the column")
            #expect(held.color(at: CGPoint(x: 4, y: 4)).red < 0.3, "the window is dark")
            for file in [restFile, heldFile] {
                let written = try #require(NSBitmapImageRep(data: try Data(contentsOf: file)))
                #expect(written.pixelsWide == 1_280 && written.pixelsHigh == 840, "two pixels for a point")
            }
            try await page.pressEscape()
        }

        @Test func keysReachThePageAndTheSearchFieldKeepsCommandZ() async throws {
            let page = try await board()
            defer { page.close() }
            try await page.click("Card 1")
            try await page.pressKey(.downArrow, modifiers: .option)
            #expect(order(page) == [["Card 2", "Card 1", "Card 3"], ["Card 4", "Card 5"]])

            try await page.click("Search")
            try await page.type("card 3")
            #expect(order(page) == [["Card 3"], []])
            try await page.pressKey("z", modifiers: .command)
            for _ in "card 3" { try await page.pressKey(.delete) }
            #expect(order(page) == [["Card 2", "Card 1", "Card 3"], ["Card 4", "Card 5"]], "the move was not undone")
        }

        private func isRed(_ color: PagePicture.Color) -> Bool { color.red > 0.8 && color.green < 0.3 && color.blue < 0.3 }
        private func isGreen(_ color: PagePicture.Color) -> Bool { color.green > 0.8 && color.red < 0.3 && color.blue < 0.3 }
        private func isBlue(_ color: PagePicture.Color) -> Bool { color.blue > 0.8 && color.red < 0.3 && color.green < 0.3 }
    }
}
