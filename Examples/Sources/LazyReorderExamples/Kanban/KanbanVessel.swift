import LazyReorder
import SwiftUI

/// The ground of a column: a vessel that fills from below as the column nears its limit. A column with no limit stays
/// empty. The head of the column has the upper part of the same ground, to hide the cards that scroll under it.
struct KanbanVessel: View {
    let columnID: KanbanColumnID
    let count: Int
    let height: CGFloat
    let drag: KanbanDrag
    /// What the level shows of `count`. It follows after the drop has been drawn.
    @State private var drawnCount: Double?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack {
            KanbanColor.vessel
            if let limit = columnID.cardLimit {
                KanbanFill(share: (drawnCount ?? Double(count)) / Double(limit), height: height, colors: KanbanColor.fill)
                // Not around the fill: a reader may be built anew when the drag ends, and the level would not rise.
                LazyReorderGroupReader(of: columnID) { group in
                    if group.isTargeted, group.acceptsHeldItem, drag.sourceColumnID != columnID {
                        KanbanFill(share: Double(count + 1) / Double(limit), height: height, colors: [KanbanColor.lamp.opacity(0.14)])
                    }
                }
            }
        }
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: count) { before, count in
            drawnCount = Double(before)
            // After the drop: its first frame has the new order, and only then the level rises.
            Task { withAnimation(reducesMotion ? nil : .easeOut(duration: 0.45)) { drawnCount = Double(count) } }
        }
    }
}

/// What is in the vessel. It has no edge at its top but fades out there, so that no line runs across the cards.
private struct KanbanFill: View {
    let share: Double
    let height: CGFloat
    let colors: [Color]
    private static let fadeHeight: CGFloat = 96

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [colors[0].opacity(0), colors[0]], startPoint: .top, endPoint: .bottom).frame(height: Self.fadeHeight)
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom).frame(height: height)
        }
        // Half of the fade is above the level. That of a full vessel is out of sight, and an empty one has none.
        // A little is felt as little: the fuller the vessel, the warmer it is.
        .opacity(0.3 + 0.7 * min(share, 1))
        .offset(y: share >= 1 ? -Self.fadeHeight : share > 0 ? height * (1 - share) - Self.fadeHeight / 2 : height)
        .frame(height: height, alignment: .top)
        .clipped()
    }
}

/// What a column shows while a card is held: lit when it takes the card, a step back when it does not.
struct KanbanColumnLight: View {
    let columnID: KanbanColumnID
    let drag: KanbanDrag

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KanbanGrid.vesselCornerRadius, style: .continuous)
        LazyReorderGroupReader(of: columnID) { group in
            if drag.isCardHeld {
                if drag.takingColumnIDs.contains(columnID) {
                    let isPlace = group.isTargeted && group.acceptsHeldItem
                    shape.fill(KanbanColor.lamp.opacity(isPlace ? 0.05 : 0))
                    shape.strokeBorder(KanbanColor.lamp.opacity(isPlace ? 1 : 0.5), lineWidth: isPlace ? 2 : 1)
                } else {
                    shape.fill(KanbanColor.ground.opacity(group.isTargeted ? 0.5 : 0.68))
                }
            }
        }
        // An overlay that takes clicks keeps the list under it from scrolling at its edges.
        .allowsHitTesting(false)
    }
}
