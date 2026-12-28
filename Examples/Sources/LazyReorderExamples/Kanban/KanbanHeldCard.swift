import LazyReorder
import SwiftUI

/// The card in the hand: the same card, lifted and in the light of the lamp. Over a place that does not take it the
/// light goes out.
struct KanbanHeldCard: View {
    let rowPicture: LazyReorderHeldRowPicture
    let isPinned: Bool
    let drag: KanbanDrag

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous)
        let isLit = !drag.isOverRefusedPlace
        rowPicture
            .overlay {
                // It lies over the words too, and the picture is one of the card under the pointer, which is lighter: with
                // more of it the words are hard to read. A pinned card is warm already.
                KanbanColor.lamp.opacity(isLit && !isPinned ? 0.07 : 0)
            }
            // The picture is a box, with the ground of the column in its corners.
            .clipShape(shape)
            .background { shape.fill(.black).shadow(color: .black.opacity(0.6), radius: 14, y: 8) }
            .rotationEffect(.degrees(-2))
    }
}

/// Why the card can't go where it is held, and what would work, on a note right beside it. It is over the board and not
/// in a column, so that it has room beside a folded one too.
struct KanbanRefusalNote: View {
    let board: KanbanBoard
    let boardSize: CGSize

    private static let width: CGFloat = 240
    /// From the card, which is turned a little.
    private static let distance = KanbanSpace.section
    /// A note of four lines.
    private static let heightAtMost: CGFloat = 112

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(KanbanColumnID.allCases, id: \.self) { columnID in
                RefusalReasonReader(of: columnID, in: board.refusals) { note($0) }
            }
        }
        .allowsHitTesting(false)
    }

    private func note(_ reason: String) -> some View {
        let card = board.drag.heldCardFrame
        let isBelow = card.maxY + Self.distance + Self.heightAtMost < boardSize.height
        let x = min(max(card.midX - Self.width / 2, KanbanSpace.near), boardSize.width - Self.width - KanbanSpace.near)
        // The first sentence says why, the rest what would work.
        let sentences = reason.split(separator: ". ", maxSplits: 1)
        return VStack(alignment: .leading, spacing: KanbanSpace.line) {
            Text(sentences.count > 1 ? "\(sentences[0])." : reason).font(.kanbanCardTitle)
            if sentences.count > 1 { Text(sentences[1]).font(.kanbanText) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(KanbanColor.dark)
        .lineSpacing(KanbanSpace.betweenWrappedLines)
        .padding(KanbanSpace.inside)
        .frame(width: Self.width, alignment: .leading)
        .background {
            // Of the paper alone: around the note it would be one of its letters too.
            RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous).fill(KanbanColor.bone).shadow(color: .black.opacity(0.5), radius: 10, y: 5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reason)
        .frame(height: isBelow ? nil : max(card.minY - Self.distance, 0), alignment: .bottom)
        .offset(x: x, y: isBelow ? card.maxY + Self.distance : 0)
    }
}
