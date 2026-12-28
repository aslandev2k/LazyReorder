import CoreGraphics
import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page, driven by mouse and key events.
    struct KanbanDragTests {
        /// So large that all columns are seen, and enough of each.
        private static let size = CGSize(width: 1_200, height: 900)
        private let grid = KanbanGrid(pageSize: size, foldedCount: 1)

        private func page() async throws -> HiddenPageWindow { try await HiddenPageWindow(KanbanPage(), size: Self.size) }

        /// The cards that are seen in a column, from the top. As the page is at the start, with Done folded.
        private func cardIDs(_ columnID: KanbanColumnID, on page: HiddenPageWindow) -> [String] {
            let left = grid.boardMargin + CGFloat(columnID.rawValue) * grid.cellWidth
            return page.shownElements
                .filter { $0.identifier.hasPrefix("PAY-") && $0.frame.midX > left && $0.frame.midX < left + grid.cellWidth }
                .sorted { $0.frame.minY < $1.frame.minY }.map(\.identifier)
        }

        private var stripMiddle: CGPoint {
            CGPoint(x: Self.size.width - grid.boardMargin - KanbanGrid.foldedCellWidth / 2, y: Self.size.height * 0.6)
        }

        /// Where the large count of a column stands.
        private func figure(of columnID: KanbanColumnID) -> CGRect {
            CGRect(
                x: grid.boardMargin + CGFloat(columnID.rawValue) * grid.cellWidth, y: grid.headerHeight + KanbanGrid.figureTop,
                width: grid.cellWidth, height: grid.figureHeight
            )
        }

        /// On the left edge of a column, below its cards: the frame of one that takes the held card, else a hairline.
        private func edge(of columnID: KanbanColumnID) -> CGPoint {
            CGPoint(x: grid.boardMargin + CGFloat(columnID.rawValue) * grid.cellWidth + 0.5, y: Self.size.height - KanbanGrid.footerHeight - 12)
        }

        private func isBone(_ color: PagePicture.Color) -> Bool { color.red > 0.85 && color.green > 0.8 && color.blue > 0.75 }
        private func isVermilion(_ color: PagePicture.Color) -> Bool { color.red > 0.9 && color.green < 0.4 && color.blue < 0.25 }

        @Test func aDropLandsAtTheLineAndCommandZTakesItBack() async throws {
            let page = try await page()
            defer { page.close() }
            let ready = cardIDs(.ready, on: page)
            let filledBefore = try await page.stillPicture().count(in: figure(of: .inProgress), where: isBone)
            try await page.dragAndDrop("PAY-142", to: try page.point(in: "PAY-134", y: 0.75))
            #expect(cardIDs(.inProgress, on: page) == ["PAY-134", "PAY-142", "PAY-129", "PAY-136"])
            #expect(page.isShown("In Progress, 4 of 4 cards") && page.isShown("PAY-142 went from Ready to In Progress, 2 of 4."))
            let filled = try await page.stillPicture().count(in: figure(of: .inProgress), where: isBone)
            #expect(filled > filledBefore + 1_000, "the figure is full at the limit")

            try await page.pressKey("z", modifiers: .command)
            #expect(cardIDs(.ready, on: page) == ready && cardIDs(.inProgress, on: page) == ["PAY-134", "PAY-129", "PAY-136"])
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(cardIDs(.inProgress, on: page) == ["PAY-134", "PAY-142", "PAY-129", "PAY-136"])
        }

        @Test func aRefusedColumnSaysWhyWhileTheCardIsHeldAndTakesNothing() async throws {
            let page = try await page()
            defer { page.close() }
            let ready = cardIDs(.ready, on: page)
            let isShownBefore = page.isShown("Testing takes cards from Review only.")
            let before = try await page.stillPicture()
            #expect(!isShownBefore && before.count(in: figure(of: .testing), where: isVermilion) == 0)
            #expect(!KanbanColumnID.allCases.contains { isBone(before.color(at: edge(of: $0))) }, "no column has a frame")

            try await page.hold("PAY-142", at: try page.point(in: "PAY-124", y: 0.75))
            try await page.waitUntil("the column says why") { page.isShown("Testing takes cards from Review only.") }
            let held = try await page.stillPicture()
            #expect(held.count(in: figure(of: .testing), where: isVermilion) > 1_000, "the figure is struck through")
            #expect(KanbanColumnID.allCases.filter { isBone(held.color(at: edge(of: $0))) } == [.backlog, .ready, .inProgress], "a frame where it is taken")

            // Full: another reason, in the column that has it.
            try await page.drag(to: try page.point(in: "PAY-131"))
            try await page.waitUntil("the other column says why") {
                page.isShown("Review is full. Its limit is 3 cards.") && !page.isShown("Testing takes cards from Review only.")
            }
            try await page.release()
            #expect(cardIDs(.ready, on: page) == ready && cardIDs(.testing, on: page) == ["PAY-124"])
            let isShownAfter = page.isShown("Its limit is 3 cards.")
            #expect(!isShownAfter)
        }

        @Test func onlyThePlaceAboveAPinnedCardIsRefused() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.hold("PAY-168", at: try page.point(in: "PAY-138", y: 0.25))
            try await page.waitUntil("the place is refused") { page.isShown("Drop it below them.") }
            try await page.drag(to: try page.point(in: "PAY-138", y: 0.75))
            try await page.waitUntil("the place below is not") { !page.isShown("Drop it below them.") }
            try await page.release()
            #expect(cardIDs(.ready, on: page).prefix(3) == ["PAY-138", "PAY-168", "PAY-142"])
        }

        @Test func aLockedCardStaysAndOthersMovePastIt() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.dragAndDrop("PAY-133", to: try page.point(in: "PAY-126", y: 0.1))
            #expect(cardIDs(.review, on: page) == ["PAY-126", "PAY-131", "PAY-133"])
            try await page.dragAndDrop("PAY-126", to: try page.point(in: "PAY-133", y: 0.9))
            #expect(cardIDs(.review, on: page) == ["PAY-131", "PAY-133", "PAY-126"])
        }

        @Test func escapeMovesNothingAndLeavesNoMark() async throws {
            let page = try await page()
            defer { page.close() }
            let before = try await page.stillPicture()
            try await page.hold("PAY-142", at: try page.point(in: "PAY-134", y: 0.75))
            let held = try await page.stillPicture()
            #expect(held != before)
            try await page.pressEscape()
            let after = try await page.stillPicture()
            try await page.release()
            // The first line of the footer is the same, as a drag that is cancelled says nothing.
            #expect(after == before)
        }

        // MARK: The folded column

        @Test func aFoldedColumnTakesACardOnItsStrip() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.dragAndDrop("PAY-124", to: stripMiddle)
            #expect(page.isShown("Done, 9 cards") && page.isShown("PAY-124 went from Testing to Done, 1 of 9."))
            #expect(cardIDs(.testing, on: page) == [] && page.isShown("Drag a card here. From Review only."))
        }

        /// How long a card that is taken has to be held on the strip, on a page of its own.
        private func openingTimeOfTheStrip() async throws -> Duration {
            let page = try await page()
            defer { page.close() }
            let start = ContinuousClock.now
            try await page.hold("PAY-124", at: stripMiddle)
            try await page.waitUntil("the column opens") { page.isShown("PAY-121") }
            let openingTime = start.duration(to: .now)
            try await page.release()
            return openingTime
        }

        @Test func aStripThatRefusesSaysWhyAndStaysFolded() async throws {
            let openingTime = try await openingTimeOfTheStrip()
            let page = try await page()
            defer { page.close() }
            try await page.hold("PAY-142", at: stripMiddle)
            try await page.waitUntil("the strip says why") { page.isShown("Done takes cards from Testing only.") }
            try await Task.sleep(for: openingTime)
            let isOpened = page.isShown("PAY-121")
            #expect(!isOpened)
            try await page.release()
            let isUnchanged = page.isShown("Done, 8 cards")
            #expect(isUnchanged)
        }

        @Test func aFoldedColumnOpensUnderAHeldCardInViewAndIsFoldedAfterTheDrop() async throws {
            let page = try await page()
            defer { page.close() }
            let backlogBefore = try page.frame(of: "PAY-168")
            try await page.hold("PAY-124", at: stripMiddle)
            try await page.waitUntil("the column opens") { page.isShown("PAY-121") }
            try await page.waitUntilStill()
            let first = try page.frame(of: "PAY-121"), second = try page.frame(of: "PAY-118")
            #expect(first.width == grid.cellWidth && first.maxX <= Self.size.width && first.minX <= stripMiddle.x, "all of it is seen, under the pointer")
            try await page.writePicture(named: "kanban-opened-strip")

            try await page.drag(to: CGPoint(x: second.midX, y: second.minY + 10))
            try await page.release()
            #expect(page.isShown("PAY-124 went from Testing to Done, 2 of 9.") && page.isShown("Done, 9 cards"))
            // By what is seen: what the page tells VoiceOver can name the rows of a folded column a while longer.
            let lowerStrip = CGRect(x: stripMiddle.x - 16, y: 560, width: 32, height: 280)
            let typeCount = try await page.stillPicture().count(in: lowerStrip) { $0.red > 0.4 }
            #expect(typeCount == 0, "the strip has no card in it")
            #expect(page.shownFrame(of: "Unfold Done") != nil)
            try await page.writePicture(named: "kanban-folded-after-the-drop")
            #expect(try page.frame(of: "PAY-168") == backlogBefore, "the others are where they were")
        }

        @Test func twoFoldedColumnsThatACardHasOpenedAreBothWholeUntilTheDrop() async throws {
            let page = try await page()
            defer { page.close() }
            for sign in ["Unfold Done", "Fold Backlog", "Fold Ready"] { try await page.click(sign) }
            let grid = KanbanGrid(pageSize: Self.size, foldedCount: 2), strip = KanbanGrid.foldedCellWidth
            try await page.hold("PAY-134", at: CGPoint(x: grid.boardMargin + strip / 2, y: 540))
            try await page.waitUntil("Backlog opens") { page.isShown("PAY-168") }
            try await page.waitUntilStill()
            try await page.drag(to: CGPoint(x: grid.boardMargin + grid.cellWidth + strip / 2, y: 540))
            try await page.waitUntil("Ready opens") { page.isShown("PAY-145") }
            try await page.waitUntilStill()
            let backlog = try page.frame(of: "PAY-168"), ready = try page.frame(of: "PAY-145")
            #expect(backlog.width == grid.cellWidth && ready.width == grid.cellWidth && backlog.maxX <= ready.minX)
            try await page.release()
        }

        @Test func aColumnFoldsAndUnfoldsByItsSign() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("Unfold Done")
            try await page.waitUntil("its cards are shown") { page.isShown("PAY-121") }
            try await page.click("Fold Backlog")
            try await page.waitUntil("its cards are hidden") { !page.isShown("PAY-168") }
        }

        // MARK: Keys, filter, read only

        @Test func keysSelectAndMoveACard() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("PAY-142")
            try await page.pressKey(.downArrow, modifiers: .option)
            #expect(cardIDs(.ready, on: page).prefix(3) == ["PAY-138", "PAY-145", "PAY-142"])
            try await page.pressKey(.rightArrow, modifiers: .option)
            #expect(cardIDs(.inProgress, on: page) == ["PAY-142", "PAY-134", "PAY-129", "PAY-136"])
            // The next card down is selected now, and goes back.
            try await page.pressKey(.downArrow)
            try await page.pressKey(.leftArrow, modifiers: .option)
            #expect(cardIDs(.inProgress, on: page) == ["PAY-142", "PAY-129", "PAY-136"])
            try await page.pressKey(.leftArrow, modifiers: .option)
            #expect(cardIDs(.backlog, on: page).prefix(2) == ["PAY-171", "PAY-134"])
            for _ in 0..<4 { try await page.pressKey("z", modifiers: .command) }
            #expect(cardIDs(.ready, on: page).prefix(3) == ["PAY-138", "PAY-142", "PAY-145"])
        }

        @Test func theKeysMoveTheCardAgainAfterWhatToTryIsClosed() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("PAY-142")
            try await page.click("What to try")
            try await page.waitUntil("the sheet is there") { page.isShown("Take a card and look") }
            try await page.click("Close")
            try await page.pressKey(.downArrow, modifiers: .option)
            #expect(cardIDs(.ready, on: page).prefix(3) == ["PAY-138", "PAY-145", "PAY-142"])
        }

        @Test func aDropInAFilteredBoardStandsRightAmongTheHiddenCards() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.click("Find a card")
            try await page.type("card")
            // Of Backlog: PAY-166 and PAY-159, with two hidden between them. Of Ready: PAY-138 and PAY-150.
            #expect(cardIDs(.ready, on: page) == ["PAY-138", "PAY-150"])
            try await page.dragAndDrop("PAY-150", to: try page.point(in: "PAY-159", y: 0.25))
            // The keys are the board's again, though the search field had them.
            try await page.pressKey("z", modifiers: .command)
            #expect(cardIDs(.ready, on: page) == ["PAY-138", "PAY-150"])
            try await page.pressKey("z", modifiers: [.command, .shift])
            try await page.click("Clear the filter")
            #expect(cardIDs(.backlog, on: page).prefix(6) == ["PAY-171", "PAY-168", "PAY-166", "PAY-163", "PAY-160", "PAY-150"])
        }

        @Test func aReadOnlyBoardLetsNoCardBeTaken() async throws {
            let page = try await page()
            defer { page.close() }
            let ready = cardIDs(.ready, on: page)
            try await page.click("Read only")
            try await page.dragAndDrop("PAY-142", to: try page.point(in: "PAY-134", y: 0.75))
            #expect(cardIDs(.ready, on: page) == ready)
            try await page.click("Read only")
            try await page.dragAndDrop("PAY-142", to: try page.point(in: "PAY-134", y: 0.75))
            #expect(cardIDs(.inProgress, on: page).contains("PAY-142"))
        }
    }
}
