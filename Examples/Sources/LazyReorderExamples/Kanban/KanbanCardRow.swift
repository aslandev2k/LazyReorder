import LazyReorder
import SwiftUI

/// A card in its column, with all it answers to.
struct KanbanCardRow: View {
    let card: KanbanCard
    let columnID: KanbanColumnID
    let board: KanbanBoard
    var showsSteps = true
    let focusBoard: () -> Void
    /// Not private, so that a test can draw a card as it is under the pointer.
    @State var isHovered = false
    /// Until the pointer moves away with the card, or lets go of it.
    @GestureState private var isPressed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous)
        KanbanCardFace(card: card, columnID: columnID, board: board, showsSteps: showsSteps)
            .overlay(alignment: .leading) { if isHovered, canDrag { KanbanGrip().frame(width: KanbanSpace.inside) } }
            .background { KanbanCardGround(card: card, isHovered: isHovered, isPressed: isPressed) }
            .overlay { KanbanSelectionMark(cardID: card.id, board: board) }
            .overlay { KanbanPlaceMark() }
            .modifier(KanbanSettling(isPinned: card.isPinned))
            .contentShape(shape)
            .onHover { isHovered = $0 }
            .pointerStyle(canDrag ? .grabIdle : nil)
            .onTapGesture {
                board.select(card.id)
                focusBoard()
            }
            // It is never long enough, so it only tells. It gives up as the pointer moves, else no drag would begin.
            .simultaneousGesture(LongPressGesture(minimumDuration: 3_600, maximumDistance: 1).updating($isPressed) { isDown, isPressed, _ in isPressed = isDown })
            .help(card.tooltip(in: columnID))
            .contextMenu { KanbanCardMenu(card: card, columnID: columnID, board: board) }
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier(card.id)
            .accessibilityLabel(card.spokenSummary(in: columnID))
            .accessibilityAddTraits(.isButton)
    }

    private var canDrag: Bool { !card.isLocked && !board.isReadOnly }
}

/// A pinned card is warmer and nearer, a locked one flat: under the pointer it answers, but stays darker than any card at rest.
private struct KanbanCardGround: View {
    let card: KanbanCard
    let isHovered: Bool
    let isPressed: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous)
        Group {
            if card.isLocked {
                shape.fill(KanbanColor.lockedCard)
                    .overlay { shape.fill(KanbanColor.bone.opacity(isHovered ? 0.03 : 0)) }
            } else if card.isPinned {
                shape.fill(LinearGradient(colors: KanbanColor.pinnedCard, startPoint: .top, endPoint: .bottom))
                    .overlay { shape.fill(KanbanColor.bone.opacity(isHovered ? 0.03 : 0)) }
            } else {
                shape.fill(isHovered ? KanbanColor.hoveredCard : KanbanColor.card)
            }
        }
        // Over the ground of its kind: a card that is taken at once has it in its picture, and a pinned one stays warm.
        .overlay { shape.fill(KanbanColor.dark.opacity(isPressed ? 0.25 : 0)) }
    }
}

/// The card gives way for a moment as the pin goes in. Only a pin that changes starts it, so nothing moves after a drop.
private struct KanbanSettling: ViewModifier {
    let isPinned: Bool
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 1.0, trigger: isPinned) { content, scale in
            content.scaleEffect(scale)
        } keyframes: { _ in
            CubicKeyframe(isPinned && !reducesMotion ? 0.98 : 1, duration: 0.12)
            CubicKeyframe(1, duration: 0.2)
        }
    }
}

/// Six dots, as on all that can be taken and moved. They hang outside of the edge of the words.
private struct KanbanGrip: View {
    var body: some View {
        Path { path in
            for column in 0..<2 { for row in 0..<3 { path.addEllipse(in: CGRect(x: 4.5 * Double(column), y: 4.5 * Double(row), width: 2.5, height: 2.5)) } }
        }
        .fill(KanbanColor.ash)
        .frame(width: 7, height: 11.5)
        .allowsHitTesting(false)
    }
}

/// Reads the selection for one row, so that a new one evaluates no other view of it.
private struct KanbanSelectionMark: View {
    let cardID: KanbanCard.ID
    let board: KanbanBoard
    @Environment(\.isKanbanBoardFocused) private var isBoardFocused

    var body: some View {
        if board.selectedCardID == cardID {
            RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous)
                .strokeBorder(isBoardFocused ? KanbanColor.bone : KanbanColor.ash.opacity(0.7), lineWidth: 2)
                .allowsHitTesting(false)
        }
    }
}

/// The light of the line falls on the card it is at.
private struct KanbanPlaceMark: View {
    var body: some View {
        LazyReorderRowReader { row in
            if let edge = row.dropLineEdge {
                LinearGradient(
                    colors: [KanbanColor.lamp.opacity(0.2), .clear], startPoint: edge == .top ? .top : .bottom, endPoint: .center
                )
                .clipShape(.rect(cornerRadius: KanbanGrid.cornerRadius, style: .continuous))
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
            Button(card.isLocked ? "Unlock" : "Lock in Place") { board.toggleLock(of: card.id) }
            Button(card.isBlocked ? "No Longer Waiting" : "Mark as Waiting") { board.toggleBlock(of: card.id) }
        }
    }
}
