import AppKit
import SwiftUI
import Testing
@testable import LazyReorderExamples

/// The page speaks as one would to a colleague.
struct KanbanWordsTests {
    @Test func aDayNearByIsSaidAsADay() {
        // The board's today is Wednesday, 16 December.
        let words = [14: "2 days late", 15: "1 day late", 16: "Due today", 17: "Due tomorrow", 18: "Due Friday", 21: "Due Monday", 22: "Due Tuesday", 23: "Due 23 December"]
        for (day, text) in words {
            let dueDate = KanbanDueDate.december(day)
            #expect(dueDate.text == text && dueDate.isLate == (day < 16) && dueDate.isToday == (day == 16))
        }
        #expect(KanbanDueDate.january(8).text == "Due 8 January" && !KanbanDueDate.january(8).isLate)
    }

    @Test func aColumnSaysHowMuchRoomIsLeft() {
        #expect((0...4).map { KanbanWords.room(in: .inProgress, count: $0) } == ["Room for 4 more", "Room for 3 more", "Room for 2 more", "Room for 1 more", "Full"])
        #expect((0...2).map { KanbanWords.roomAfterDrop(in: .testing, count: $0) } == ["Then room for 2 more", "Then room for 1 more", "Full with this one"])
        #expect(KanbanWords.room(in: .backlog, count: 12) == "Ideas for later")
    }

    @Test func aPersonIsFreeOrBusyInWords() {
        #expect((0...4).map(KanbanWords.load) == ["Free to help", "On 1 card", "On 2 cards", "Full plate, 3 cards", "Full plate, 4 cards"])
        #expect((0...4).map(KanbanWords.loadWorthSaying) == ["free to help", nil, nil, "full plate", "full plate"])
        let board = KanbanBoard()
        let loads = KanbanData.personNames.map(board.cardCountUnderWay)
        #expect(loads == [1, 2, 3, 0, 1])
        board.moveCard("PAY-166", to: .inProgress)
        #expect(board.cardCountUnderWay(of: "Tomas Rey") == 1, "it follows a move")
    }

    @Test func theTopOfThePageSaysWhatNeedsSomebody() {
        func words(_ late: Int, _ today: Int, _ full: [String]) -> String {
            let attention = KanbanWords.attention(lateCount: late, dueTodayCount: today, fullColumnTitles: full)
            return attention.late + attention.others
        }
        #expect(words(2, 1, ["Review"]) == "2 cards are late, 1 is due today, and Review is full.")
        #expect(words(1, 0, ["Review", "Testing"]) == "1 card is late, and Review and Testing are full.")
        #expect(words(1, 0, []) == "1 card is late.")
        #expect(words(0, 1, []) == "1 card is due today.")
        #expect(words(2, 2, []) == "2 cards are late, and 2 are due today.")
        #expect(words(0, 2, ["Review"]) == "2 cards are due today, and Review is full.")
        #expect(words(0, 0, []) == "Nothing is late, and there is room everywhere.")
    }

    @Test func aCardIsReadOutWithItsNameFirstAndItsKeyLast() throws {
        let card = try #require(KanbanBoard().card("PAY-136"))
        #expect(card.spokenSummary(in: .inProgress) == "Keep the basket when the bank's page fails, Ada Lindqvist, important, Due Friday, "
            + "waits for the new certificate, Checkout and Mobile, 1 of 3 steps, 6 comments, PAY-136")
        // What is finished is not urgent, nor due.
        let urgent = try #require(KanbanBoard().card("PAY-129"))
        #expect(urgent.factText(in: .done) == nil && urgent.dueText(in: .done) == nil && urgent.stepsText(in: .done) == nil)
    }

    @Test func aCardSaysOneThingAtRestAndTheRestWhenItIsSelected() throws {
        let board = KanbanBoard()
        func fact(_ cardID: String, _ columnID: KanbanColumnID) throws -> String? {
            try #require(board.card(cardID)).factText(in: columnID).map { String($0.characters) }
        }
        #expect(try fact("PAY-129", .inProgress) == "Urgent, due today" && fact("PAY-142", .ready) == "Due Monday" && fact("PAY-168", .backlog) == nil)
        board.toggleBlock(of: "PAY-129")
        #expect(try fact("PAY-129", .inProgress) == "Urgent, waits for an answer" && fact("PAY-134", .inProgress) == nil, "that it is late stands in the pill")
        board.toggleBlock(of: "PAY-134")
        #expect(try fact("PAY-134", .inProgress) == nil && #require(board.card("PAY-134")).details(in: .inProgress, withSteps: false).first == "Waits for an answer")
        let waiting = try #require(board.card("PAY-136"))
        #expect(waiting.details(in: .inProgress, withSteps: true) == ["Due Friday", "Important", "1 of 3 steps", "Checkout and Mobile", "PAY-136, 6 comments"])
        #expect(try #require(board.card("PAY-134")).isLate(in: .inProgress) && !waiting.isLate(in: .inProgress))
        for part in ["Due Friday", "Important", "Checkout and Mobile", "PAY-136, 6 comments", "1 of 3 steps", "Ada Lindqvist"] {
            #expect(waiting.tooltip(in: .inProgress).contains(part))
        }
    }

    private static let narrowestCardWidth = KanbanGrid(pageSize: CGSize(width: 800, height: 720), foldedCount: 0).cellWidth - 2 * KanbanGrid.cardInset

    /// In the narrowest column there is.
    @Test func noTitleIsCut() {
        let board = KanbanBoard()
        func height(_ card: KanbanCard, title: String) -> CGFloat {
            var card = card
            card.title = title
            return NSHostingView(rootView: KanbanCardFace(card: card, columnID: .backlog, board: board).frame(width: Self.narrowestCardWidth)).fittingSize.height
        }
        for card in board.columns.flatMap(\.cards) {
            let whole = height(card, title: card.title), oneLine = height(card, title: "Fee"), twoLines = height(card, title: "Fee\nFee")
            // What the title takes in a text that has all the height it wants.
            let signWidth: CGFloat = card.isPinned || card.isLocked ? 24 : 0
            let title = NSHostingView(rootView: Text(card.title).font(.kanbanCardTitle).lineSpacing(KanbanSpace.betweenWrappedLines).frame(width: Self.narrowestCardWidth - 2 * KanbanSpace.inside - signWidth).fixedSize(horizontal: false, vertical: true))
            let lines = (title.fittingSize.height / (twoLines - oneLine)).rounded()
            #expect(abs(whole - oneLine - (lines - 1) * (twoLines - oneLine)) <= 2, "\(card.title)")
        }
    }
}

extension HiddenWindowPageTests {
    /// A hidden window has no pointer over it, so the card under one is drawn by itself.
    struct KanbanHoverTests {
        private struct Cards: View {
            var cardID = "PAY-142"
            var columnID = KanbanColumnID.ready
            let board = KanbanBoard()

            var body: some View {
                HStack(spacing: 20) {
                    ForEach([false, true], id: \.self) { isHovered in
                        if let card = board.card(cardID) {
                            KanbanCardRow(card: card, columnID: columnID, board: board, focusBoard: {}, isHovered: isHovered).frame(width: 180)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(KanbanColor.vessel)
                .foregroundStyle(KanbanColor.bone)
            }
        }

        @Test func aLockedCardAnswersThePointerButDoesNotLookAsIfItCouldBeTaken() async throws {
            let page = try await HiddenPageWindow(Cards(cardID: "PAY-133", columnID: .review), size: CGSize(width: 440, height: 200))
            defer { page.close() }
            let picture = try await page.stillPicture()
            // Two cards of 180 with 20 between them, in the middle. Beside the words, where a grip would be.
            func ground(_ minX: CGFloat) -> PagePicture.Color { picture.color(at: CGPoint(x: minX + 4, y: 100)) }
            #expect(ground(230).red > ground(30).red + 0.01 && ground(230).red < 0.224)
            let left = CGRect(x: 231, y: 70, width: 14, height: 60)
            #expect(picture.count(in: left) { $0.red > 0.4 } == 0, "it has no grip")
        }

        @Test func aCardUnderThePointerIsLighterAndShowsItsGripInTheSamePlace() async throws {
            let page = try await HiddenPageWindow(Cards(), size: CGSize(width: 440, height: 200))
            defer { page.close() }
            try await page.writePicture(named: "kanban-hover")
            let cards = page.shownElements.filter { $0.identifier == "PAY-142" }.map(\.frame).sorted { $0.minX < $1.minX }
            try #require(cards.count == 2)
            #expect(cards[0].size == cards[1].size, "nothing moves under the pointer")
            let picture = try await page.stillPicture()
            // To the left of the words there is nothing but the card, or its grip.
            func edge(_ card: CGRect) -> CGRect { CGRect(x: card.minX, y: card.midY - 12, width: KanbanSpace.inside, height: 24) }
            #expect(picture.color(at: CGPoint(x: cards[1].minX + 5, y: cards[1].minY + 20)).red > picture.color(at: CGPoint(x: cards[0].minX + 5, y: cards[0].minY + 20)).red + 0.02)
            #expect(picture.count(in: edge(cards[0])) { $0.red > 0.6 } == 0 && picture.count(in: edge(cards[1])) { $0.red > 0.6 } > 60)
        }

        /// A plain card, a pinned and a locked one, with a title of one line and one of two.
        private struct Signs: View {
            let board = KanbanBoard()

            var body: some View {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(["Plain", "Pinned", "Locked"], id: \.self) { kind in
                        VStack(spacing: 12) {
                            ForEach(["Refund an order", "Renew the card network certificate"], id: \.self) { title in
                                let card = KanbanCard(
                                    id: "\(kind), \(title)", title: title, labels: [.checkout], personName: "Jonas Weber", dueDate: .december(18),
                                    doneSubtaskCount: 1, subtaskCount: 3, isPinned: kind == "Pinned", isLocked: kind == "Locked"
                                )
                                KanbanCardRow(card: card, columnID: .ready, board: board, focusBoard: {}).frame(width: 196)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(KanbanColor.vessel)
            }
        }

        @Test func aPinnedCardIsWarmAndALockedOneFlatAndTheirSignsStandOnTheEdgeOfTheWords() async throws {
            let page = try await HiddenPageWindow(Signs(), size: CGSize(width: 660, height: 300))
            defer { page.close() }
            try await page.writePicture(named: "kanban-pinned")
            let picture = try await page.stillPicture()
            for title in ["Refund an order", "Renew the card network certificate"] {
                let plain = try page.frame(of: "Plain, \(title)"), pinned = try page.frame(of: "Pinned, \(title)"), locked = try page.frame(of: "Locked, \(title)")
                // Beside the words, where there is no sign.
                func ground(_ card: CGRect) -> PagePicture.Color { picture.color(at: CGPoint(x: card.minX + 6, y: card.midY)) }
                #expect(ground(pinned).red > ground(plain).red + 0.04 && ground(pinned).red - ground(pinned).blue > ground(plain).red - ground(plain).blue + 0.03)
                #expect(ground(locked).red < ground(plain).red - 0.02)
                for card in [pinned, locked] {
                    let edge = card.maxX - KanbanSpace.inside
                    let beside = CGRect(x: edge + 1, y: card.minY + 8, width: 12, height: 28), slot = CGRect(x: edge - 16, y: card.minY + 8, width: 16, height: 28)
                    #expect(picture.count(in: beside) { $0.red > 0.6 } == 0 && picture.count(in: slot) { $0.red > 0.6 } > 80)
                    // The last two points before the edge have some of it.
                    #expect(picture.count(in: CGRect(x: edge - 2, y: slot.minY, width: 2, height: 28)) { $0.red > 0.5 } > 0)
                }
            }
        }
    }
}
