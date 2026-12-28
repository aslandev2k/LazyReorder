import LazyReorder
import SwiftUI

/// A card in its column: type on the ink of the page. Only an urgent one has a ground of its own.
struct KanbanCardRow: View {
    let card: KanbanCard
    let columnID: KanbanColumnID
    let board: KanbanBoard
    let focusBoard: () -> Void
    @State private var isHovered = false

    var body: some View {
        KanbanCardFace(card: card)
            .background { if card.isUrgent { KanbanColor.vermilion } }
            .overlay { KanbanColor.bone.opacity(isHovered ? 0.07 : 0).allowsHitTesting(false) }
            .overlay { KanbanSelectionMark(cardID: card.id, isUrgent: card.isUrgent, board: board) }
            .overlay { KanbanPlaceMark(isUrgent: card.isUrgent) }
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .onTapGesture {
                board.select(card.id)
                focusBoard()
            }
            .contextMenu { KanbanCardMenu(card: card, columnID: columnID, board: board) }
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier(card.id)
            .accessibilityLabel(card.spokenSummary)
            .accessibilityAddTraits(.isButton)
    }
}

/// The type of a card.
private struct KanbanCardFace: View {
    let card: KanbanCard

    var body: some View {
        let secondary = card.isUrgent ? KanbanColor.ink : KanbanColor.ash
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(card.id).foregroundStyle(secondary)
                switch card.priority {
                case .urgent: Text("Urgent").font(.kanbanBold(11))
                case .high: Text("High").font(.kanbanBold(11))
                case .normal: EmptyView()
                }
                Spacer(minLength: 0)
                KanbanCardSigns(card: card)
            }
            // A sign is higher than the words, and a card with one would be higher than the one beside it.
            .frame(height: 13)
            Text(card.title)
                .font(.kanbanBold(14))
                .tracking(-0.15)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .help(card.title)
                .padding(.top, 5)
            HStack(spacing: 6) {
                Text(labels).foregroundStyle(secondary).lineLimit(1).help(labels)
                Spacer(minLength: 0)
                if card.commentCount > 0 { KanbanCommentCount(count: card.commentCount) }
                // A card with no date and no subtasks is one line lower.
                if !hasProgress { person }
            }
            .padding(.top, 5)
            if hasProgress {
                HStack(spacing: 6) {
                    if let dueDate = card.dueDate {
                        Text(dueDate.isLate ? "Late \(dueDate.text)" : dueDate.text).font(.kanbanBold(11))
                    }
                    if card.subtaskCount > 0 { KanbanSubtasks(doneCount: card.doneSubtaskCount, count: card.subtaskCount) }
                    Spacer(minLength: 0)
                    person
                }
                .padding(.top, 5)
            }
        }
        .font(.kanbanMedium(11))
        .foregroundStyle(card.isUrgent ? KanbanColor.ink : KanbanColor.bone)
        .padding(EdgeInsets(top: 9, leading: KanbanGrid.cellInset, bottom: 12, trailing: KanbanGrid.cellInset))
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { KanbanColor.hairline.frame(height: card.isUrgent ? 0 : 1) }
    }

    private var labels: String { card.labels.map(\.rawValue).joined(separator: ", ") }
    private var hasProgress: Bool { card.dueDate != nil || card.subtaskCount > 0 }
    private var person: some View {
        PersonPicture(name: card.personName) { initials in Text(initials).font(.kanbanBold(11)) }
    }
}

private struct KanbanCardSigns: View {
    let card: KanbanCard

    var body: some View {
        HStack(spacing: 5) {
            if let blockedBy = card.blockedBy {
                Image(systemName: "nosign").help("Waits for \(blockedBy). It can go back, not on.")
            }
            if card.isLocked { Image(systemName: "lock.fill").help("Locked. Others move past it.") }
            if card.isPinned { Image(systemName: "pin.fill").help("Pinned to the top of its column.") }
        }
        .font(.system(size: 10, weight: .heavy))
    }
}

/// One square for each subtask, filled when it is done.
private struct KanbanSubtasks: View {
    let doneCount: Int
    let count: Int

    var body: some View {
        HStack(spacing: 1.5) {
            ForEach(0..<count, id: \.self) { index in
                Rectangle().strokeBorder(lineWidth: 1).background { if index < doneCount { Rectangle() } }.frame(width: 5, height: 5)
            }
        }
        .help("\(doneCount) of \(count) subtasks done")
    }
}

private struct KanbanCommentCount: View {
    let count: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "bubble.left.fill").font(.system(size: 8))
            Text("\(count)")
        }
        .fixedSize()
        .help(count == 1 ? "1 comment" : "\(count) comments")
    }
}

/// Reads the selection for one row, so that a new one evaluates no other view of it.
private struct KanbanSelectionMark: View {
    let cardID: KanbanCard.ID
    let isUrgent: Bool
    let board: KanbanBoard
    @Environment(\.isKanbanBoardFocused) private var isBoardFocused

    var body: some View {
        if board.selectedCardID == cardID {
            Rectangle()
                .strokeBorder(isUrgent ? KanbanColor.ink : isBoardFocused ? KanbanColor.bone : KanbanColor.ash, lineWidth: 2)
                .padding(isUrgent ? 3 : 0)
                .allowsHitTesting(false)
        }
    }
}

/// The row beside which the card would land lights up. Where it is refused, the row is hatched instead.
private struct KanbanPlaceMark: View {
    let isUrgent: Bool

    var body: some View {
        LazyReorderRowReader { row in
            if row.dropLineEdge != nil {
                (isUrgent ? KanbanColor.ink : KanbanColor.bone).opacity(0.14)
            } else if row.isNearestToPointer {
                KanbanHatching().stroke(isUrgent ? KanbanColor.ink : KanbanColor.vermilion, lineWidth: 1.5).clipped()
            }
        }
        // Without it the row takes no click.
        .allowsHitTesting(false)
    }
}

/// All that a drag does, and the marks of the card.
private struct KanbanCardMenu: View {
    let card: KanbanCard
    let columnID: KanbanColumnID
    let board: KanbanBoard

    var body: some View {
        Section("Move to") {
            ForEach(KanbanColumnID.allCases.filter { $0 != columnID }, id: \.self) { target in
                // SwiftUI builds the menu of a row with the row. So it asks only what the card alone can tell, and the
                // limit is looked at when the button is pressed.
                Button(target.title) { board.moveCard(card.id, to: target) }
                    .disabled(KanbanRules.refusalReason(for: card, from: columnID, into: target) != nil)
            }
        }
        Section {
            Button("Move Up") { board.moveCard(card.id, stepsDown: -1) }.disabled(card.isLocked)
            Button("Move Down") { board.moveCard(card.id, stepsDown: 1) }.disabled(card.isLocked)
        }
        Section {
            Button(card.isPinned ? "Unpin" : "Pin to Top") { board.togglePin(of: card.id) }.disabled(card.isLocked)
            Button(card.isLocked ? "Unlock" : "Lock") { board.toggleLock(of: card.id) }
            Button(card.isBlocked ? "No Longer Blocked" : "Mark as Blocked") { board.toggleBlock(of: card.id) }
        }
    }
}

extension KanbanCard {
    /// The card as VoiceOver reads it out.
    var spokenSummary: String {
        var parts = [id, title]
        if priority != .normal { parts.append(isUrgent ? "urgent" : "high priority") }
        if isPinned { parts.append("pinned") }
        if isLocked { parts.append("locked") }
        if let blockedBy { parts.append("blocked, waits for \(blockedBy)") }
        parts.append(labels.map(\.rawValue).joined(separator: " and "))
        if let dueDate { parts.append((dueDate.isLate ? "late, was due " : "due ") + dueDate.text) }
        if subtaskCount > 0 { parts.append("\(doneSubtaskCount) of \(subtaskCount) subtasks done") }
        parts.append(personName)
        return parts.joined(separator: ", ")
    }
}
