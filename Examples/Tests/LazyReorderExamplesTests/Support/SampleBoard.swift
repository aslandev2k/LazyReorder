import LazyReorder
import SwiftUI
@testable import LazyReorderExamples

struct SampleCard: Identifiable, Equatable {
    let id: String
    var isDraft = false
}

struct SampleColumn: Identifiable, Equatable {
    let id: String
    var cards: [SampleCard]
}

/// Two columns, small enough to see at once, that use all of `Shared/` as a page does. "Done" takes no draft, and
/// nothing above its first card.
///
/// Its colors are ones a picture can be searched for: red cards, a green line, a blue border around the column that
/// would take the held card.
struct SampleBoard: View {
    static let start = [
        SampleColumn(id: "To do", cards: [SampleCard(id: "Card 1"), SampleCard(id: "Card 2", isDraft: true), SampleCard(id: "Card 3")]),
        SampleColumn(id: "Done", cards: [SampleCard(id: "Card 4"), SampleCard(id: "Card 5")]),
    ]

    @State private var columns = Self.start
    @State private var undoStack = UndoStack<[SampleColumn]>()
    @State private var refusals = RefusalReasons<String>()
    @State private var lastAction = "Drag a card"
    @State private var search = ""
    @State private var selectedID: String?
    @FocusState private var isSearching: Bool
    @FocusState private var isBoardFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Search", text: $search).focused($isSearching).frame(width: 160)
                Button("Undo") { undoStack.undo(in: &columns) }.disabled(!undoStack.canUndo)
                Button("Redo") { undoStack.redo(in: &columns) }.disabled(!undoStack.canRedo)
            }
            HStack(alignment: .top, spacing: 16) {
                ForEach(columns) { column in columnView(column) }
            }
            .lazyReorderContainer(for: SampleCard.self, in: columns.map(\.id)) { move in
                perform(move)
            } allowsMove: { card, move in
                refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: refusalReason(card, move))
            } onDragChange: { drag in
                if !drag.isInProgress { refusals.forgetReasons() }
            }
            .lazyReorderStyle(dropLineColor: Color(red: 0, green: 1, blue: 0))
            .focusable()
            .focused($isBoardFocused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.downArrow], phases: .down) { press in
                guard press.modifiers.contains(.option), let selectedID else { return .ignored }
                perform(LazyReorderMove(itemID: selectedID, stepsForwardInGroup: 1, in: columns, items: \.cards))
                return .handled
            }
            LastActionText(message: lastAction).font(.callout)
        }
        .padding(16)
        .undoShortcuts(
            undo: undoStack.canUndo ? { undoStack.undo(in: &columns) } : nil,
            redo: undoStack.canRedo ? { undoStack.redo(in: &columns) } : nil,
            isEditingText: isSearching
        )
    }

    private func refusalReason(_ card: SampleCard, _ move: LazyReorderMove<String, String>) -> String? {
        guard move.destination.groupID == "Done" else { return nil }
        if move.destination.indexInGroup == 0 { return "Nothing goes above the first card" }
        return card.isDraft ? "Done takes no drafts" : nil
    }

    private func perform(_ move: LazyReorderMove<String, String>?) {
        guard let move = move?.apply(to: &columns, items: \.cards) else { return }
        undoStack.record(move) { move, columns in _ = move.apply(to: &columns, items: \.cards) }
        lastAction = "Moved \(move.itemID) to \(move.destination.groupID)"
    }

    private func columnView(_ column: SampleColumn) -> some View {
        VStack(alignment: .leading) {
            Text(column.id).font(.headline)
            ScrollView {
                LazyVStack(spacing: 8) {
                    LazyReorderForEach(column.cards.filter { search.isEmpty || $0.id.localizedStandardContains(search) }, in: column.id) { card in
                        row(card)
                    }
                }
                .padding(8)
            }
        }
        .frame(width: 280)
        .background {
            LazyReorderGroupReader(of: column.id) { group in
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(group.isTargeted && group.acceptsHeldItem ? Color(red: 0, green: 0, blue: 1) : .clear, lineWidth: 4)
            }
        }
        .overlay(alignment: .bottom) {
            RefusalReasonReader(of: column.id, in: refusals) { reason in Text(reason).padding(8) }
        }
    }

    private func row(_ card: SampleCard) -> some View {
        HStack {
            Text(card.id)
            Spacer()
            PersonPicture(name: "Ada Lovelace") { initials in Text(initials).font(.caption) }
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(Color(red: 1, green: 0, blue: 0))
        .onTapGesture {
            selectedID = card.id
            isBoardFocused = true
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(card.id)
    }
}
