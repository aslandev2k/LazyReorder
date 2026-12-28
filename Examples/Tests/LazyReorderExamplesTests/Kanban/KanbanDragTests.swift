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

        /// Between the left edge of a column and its cards, at a share of its height from the top: only its ground is there.
        private func ground(of columnID: KanbanColumnID, down share: CGFloat) -> CGPoint {
            CGPoint(x: grid.boardMargin + CGFloat(columnID.rawValue) * grid.cellWidth + 7, y: KanbanGrid.headerHeight + grid.boardHeight * share)
        }

        /// On the left edge of a column: lit while it takes the held card.
        private func edge(of columnID: KanbanColumnID) -> CGPoint {
            CGPoint(x: grid.boardMargin + CGFloat(columnID.rawValue) * grid.cellWidth + KanbanGrid.vesselInset + 0.5, y: Self.size.height / 2)
        }

        private func isFilled(_ color: PagePicture.Color) -> Bool { color.red - color.blue > 0.12 }
        private func isLit(_ color: PagePicture.Color) -> Bool { color.red > 0.5 && color.red - color.blue > 0.2 }

        @Test func aDropLandsAtTheLineAndCommandZTakesItBack() async throws {
            let page = try await page()
            defer { page.close() }
            let ready = cardIDs(.ready, on: page)
            let before = try await page.stillPicture()
            #expect(!isFilled(before.color(at: ground(of: .inProgress, down: 0.15))) && isFilled(before.color(at: ground(of: .inProgress, down: 0.35))), "three of four")
            try await page.dragAndDrop("PAY-142", to: try page.point(in: "PAY-134", y: 0.75))
            #expect(cardIDs(.inProgress, on: page) == ["PAY-134", "PAY-142", "PAY-129", "PAY-136"])
            #expect(page.isShown("In Progress, 4 cards, Full") && page.isShown("Moved “Refund a part of an order” to In Progress."))
            #expect(isFilled(try await page.stillPicture().color(at: ground(of: .inProgress, down: 0.15))), "full up to its edge at the limit")

            try await page.pressKey("z", modifiers: .command)
            #expect(cardIDs(.ready, on: page) == ready && cardIDs(.inProgress, on: page) == ["PAY-134", "PAY-129", "PAY-136"])
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(cardIDs(.inProgress, on: page) == ["PAY-134", "PAY-142", "PAY-129", "PAY-136"])
        }

        @Test func aRefusedColumnSaysWhyWhileTheCardIsHeldAndTakesNothing() async throws {
            let page = try await page()
            defer { page.close() }
            let ready = cardIDs(.ready, on: page)
            let isShownBefore = page.isShown("Testing only takes cards from Review.")
            let before = try await page.stillPicture()
            #expect(!isShownBefore && !KanbanColumnID.allCases.contains { isLit(before.color(at: edge(of: $0))) }, "no column is lit")

            try await page.hold("PAY-142", at: try page.point(in: "PAY-124", y: 0.75))
            try await page.waitUntil("the column says why") { page.isShown("Testing only takes cards from Review. Review is full, so make room there first.") }
            let held = try await page.stillPicture()
            #expect(KanbanColumnID.allCases.filter { isLit(held.color(at: edge(of: $0))) } == [.backlog, .ready, .inProgress], "lit where it is taken")
            for columnID in [KanbanColumnID.review, .testing] {
                let foot = ground(of: columnID, down: 0.9)
                #expect(held.color(at: foot).red < before.color(at: foot).red * 0.8, "\(columnID) steps back")
            }

            // Full: another reason, in the column that has it.
            try await page.drag(to: try page.point(in: "PAY-131"))
            try await page.waitUntil("the other column says why") {
                page.isShown("Review is full with 3 cards. Move one of them on first.") && !page.isShown("Testing only takes cards from Review.")
            }
            try await page.release()
            #expect(cardIDs(.ready, on: page) == ready && cardIDs(.testing, on: page) == ["PAY-124"])
            let isShownAfter = page.isShown("Move one of them on first.")
            #expect(!isShownAfter)
        }

        @Test func onlyThePlaceAboveAPinnedCardIsRefused() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.hold("PAY-168", at: try page.point(in: "PAY-138", y: 0.25))
            try await page.waitUntil("the place is refused") { page.isShown("Put it right below them.") }
            try await page.writePicture(named: "kanban-refused-above-the-pinned")
            try await page.drag(to: try page.point(in: "PAY-138", y: 0.75))
            try await page.waitUntil("the place below is not") { !page.isShown("Put it right below them.") }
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
            // The words at the foot are the same, as a drag that is cancelled says nothing.
            #expect(after == before)
        }

        @Test func undoAndRedoStandBesideTheWordsOnTheLastMove() async throws {
            let page = try await page()
            defer { page.close() }
            let ready = cardIDs(.ready, on: page)
            #expect(page.shownFrame(of: "Undo") == nil && page.isShown("Drag a card to where its work is now."), "a first line for the first time")
            try await page.dragAndDrop("PAY-142", to: try page.point(in: "PAY-134", y: 0.75))
            let words = try page.frame(of: "Moved “Refund a part of an order” to In Progress."), undo = try page.frame(of: "Undo")
            #expect((0..<40).contains(undo.minX - words.maxX) && abs(undo.midY - words.midY) < 4)
            #expect(!page.isShown("Drag a card to where"))
            try await page.click("Undo")
            #expect(cardIDs(.ready, on: page) == ready && page.isShown("Took back the last step."))
            try await page.click("Redo")
            #expect(cardIDs(.inProgress, on: page).contains("PAY-142"))
        }

        @Test func theHeadOfAColumnSaysWhatADropWouldLeave() async throws {
            let page = try await page()
            defer { page.close() }
            let above = ground(of: .inProgress, down: 0.15)
            let before = try page.picture().color(at: above).red
            try await page.hold("PAY-142", at: try page.point(in: "PAY-134", y: 0.75))
            try await page.waitUntil("it says so") { page.isShown("Full with this one") }
            #expect(try await page.stillPicture().color(at: above).red > before + 0.08, "the next level is seen")
            try await page.pressEscape()
            try await page.waitUntil("it is as before") { page.isShown("Room for 1 more") && !page.isShown("Full with this one") }
        }

        // MARK: The folded column

        @Test func aFoldedColumnTakesACardOnItsStrip() async throws {
            let page = try await page()
            defer { page.close() }
            try await page.dragAndDrop("PAY-124", to: stripMiddle)
            #expect(page.isShown("Done, 9 cards") && page.isShown("Moved “Send payouts in the shop's own currency” to Done."))
            #expect(cardIDs(.testing, on: page) == [] && page.isShown("Drag a card here from Review."))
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
            try await page.waitUntil("the strip says why") { page.isShown("Done only takes cards from Testing. Let it be tested first.") }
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
            #expect(first.width == grid.cellWidth - 2 * KanbanGrid.cardInset && first.maxX <= Self.size.width && first.minX <= stripMiddle.x, "all of it is seen, under the pointer")
            try await page.writePicture(named: "kanban-opened-strip")

            try await page.drag(to: CGPoint(x: second.midX, y: second.minY + 10))
            try await page.release()
            #expect(page.isShown("Moved “Send payouts in the shop's own currency” to Done.") && page.isShown("Done, 9 cards"))
            let isToldOfACard = page.isShown("PAY-121") || page.isShown("PAY-118")
            #expect(!isToldOfACard, "the page tells VoiceOver of no card in it")
            let lowerStrip = CGRect(x: stripMiddle.x - 16, y: 560, width: 32, height: 280)
            let typeCount = try await page.stillPicture().count(in: lowerStrip) { $0.red > 0.4 }
            #expect(typeCount == 0, "the strip has no card in it")
            #expect(page.shownFrame(of: "Unfold Done") != nil)
            try await page.writePicture(named: "kanban-folded-after-the-drop")
            #expect(try page.frame(of: "PAY-168") == backlogBefore, "the others are where they were")
        }

        /// By what is seen, and by what the page tells VoiceOver: the narrow strip would hide cards that are left in it.
        @Test(arguments: [true, false]) func aColumnThatTheHeldCardOpenedIsFoldedAgain(byEscape: Bool) async throws {
            for _ in 0..<4 {
                let page = try await page()
                defer { page.close() }
                let before = try await page.stillPicture()
                try await page.hold("PAY-124", at: stripMiddle)
                try await page.waitUntil("the column opens") { page.isShown("PAY-121") }
                try await page.waitUntilStill()
                if byEscape { try await page.pressEscape() } else { try await page.drag(to: CGPoint(x: -40, y: 300)) }
                try await page.release()
                let isToldOfACard = page.isShown("PAY-121") || page.isShown("PAY-118")
                #expect(!isToldOfACard && page.isShown("Done, 8 cards"))
                let after = try await page.stillPicture()
                // Not to the bit: the level in a column, a gradient, can be rounded otherwise when it is drawn again.
                let isAsBefore = after == before || zip(after.bytes, before.bytes).allSatisfy { max($0, $1) - min($0, $1) <= 1 }
                if byEscape { #expect(isAsBefore, "the board is seen as it was") }
            }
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
            #expect(backlog.width == grid.cellWidth - 2 * KanbanGrid.cardInset && ready.width == backlog.width && backlog.maxX <= ready.minX)
            try await page.release()
        }

        @Test func aPressedCardAndAPressedStripAreSeenToBe() async throws {
            let page = try await page()
            defer { page.close() }
            let card = try page.frame(of: "PAY-142")
            // In the ground of the card, and of the strip far below its name.
            for place in [CGPoint(x: card.minX + 6, y: card.minY + 20), CGPoint(x: stripMiddle.x, y: 780)] {
                let before = try await page.stillPicture().color(at: place)
                try await page.press(at: place)
                #expect(try await abs(page.stillPicture().color(at: place).red - before.red) > 0.02)
                try await page.release()
            }
            try await page.waitUntil("a click on the foot of the strip opens it") { page.isShown("PAY-121") }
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
            try await page.waitUntil("the sheet is there") { page.isShown("Pick up a card") }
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
            try await page.click("Show all")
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
