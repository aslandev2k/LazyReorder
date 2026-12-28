import LazyReorder
import SwiftUI

/// What a column shows of a drag, over all of it: a frame where the card is taken, a bar through the figure where it is
/// not, and the reason under the pointer.
struct KanbanColumnMarks: View {
    let columnID: KanbanColumnID
    let count: Int
    let isFolded: Bool
    let grid: KanbanGrid
    let board: KanbanBoard

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LazyReorderGroupReader(of: columnID) { group in
                let isTaking = board.drag.takingColumnIDs.contains(columnID)
                if board.drag.isCardHeld {
                    if isTaking {
                        Rectangle()
                            .strokeBorder(KanbanColor.bone, lineWidth: group.isTargeted && group.acceptsHeldItem ? 5 : 1)
                    } else {
                        // Paint only: a row that changed its size would change where the card lands.
                        KanbanColor.ink.opacity(group.isTargeted ? 0.4 : 0.66)
                        KanbanStrike(isUnderPointer: group.isTargeted, isStrip: isStrip, grid: grid)
                    }
                }
            }
            RefusalReasonReader(of: columnID, in: board.refusals) { reason in
                KanbanRefusal(reason: reason, isWholeColumnRefused: !board.drag.takingColumnIDs.contains(columnID))
                    .frame(width: isStrip ? 170 : nil)
                    // Never under the held card: with that at the foot, the reason stands below the head.
                    .frame(maxHeight: .infinity, alignment: board.drag.isSheetOverFoot ? .top : .bottom)
                    .padding(.top, grid.columnHeadHeight)
            }
            // Beside a strip there is no room for words: they stand over the column to its left.
            .frame(width: isStrip ? KanbanGrid.foldedCellWidth : nil, alignment: columnID == .backlog ? .bottomLeading : .bottomTrailing)
        }
        // An overlay that takes clicks keeps the list under it from scrolling at its edges.
        .allowsHitTesting(false)
    }

    private var isStrip: Bool { isFolded && !board.drag.openedColumnIDs.contains(columnID) }
}

/// The bar through the figure of a column that does not take the held card.
private struct KanbanStrike: View {
    let isUnderPointer: Bool
    let isStrip: Bool
    let grid: KanbanGrid

    var body: some View {
        let height = isStrip ? KanbanLettering.capHeight(ofSize: 40) : grid.figureHeight
        KanbanDiagonal()
            .stroke(isUnderPointer ? KanbanColor.vermilion : KanbanColor.ash, lineWidth: isUnderPointer ? (isStrip ? 6 : 12) : 2)
            .frame(height: height + 12)
            .padding(.horizontal, isStrip ? 9 : KanbanGrid.cellInset)
            .padding(.top, (isStrip ? 53 : KanbanGrid.figureTop) - 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

nonisolated private struct KanbanDiagonal: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
    }
}

/// Why the card can't go where the pointer is.
private struct KanbanRefusal: View {
    let reason: String
    /// Else it is only this place.
    let isWholeColumnRefused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(isWholeColumnRefused ? "No." : "Not here.")
                .font(.kanbanBold(isWholeColumnRefused ? 44 : 26))
                .tracking(-1)
            Text(reason).font(.kanbanBold(13)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(KanbanColor.ink)
        .padding(KanbanGrid.cellInset)
        .padding(.bottom, 4)
        // As high as a card, so that it cuts through no line of the one under it.
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(KanbanColor.vermilion)
        .accessibilityElement(children: .combine)
    }
}
