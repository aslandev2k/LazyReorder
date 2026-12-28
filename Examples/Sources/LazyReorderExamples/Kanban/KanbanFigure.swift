import SwiftUI

/// The count of a column, as large as on a poster. It is filled from below as the column nears its limit, and full at
/// it. A column with no limit has only the contour.
struct KanbanFigure: View {
    let count: Int
    let limit: Int?
    let fontSize: CGFloat
    /// What the figure shows of `count`. It follows after the drop has been drawn.
    @State private var drawnCount: Double?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let lettering = KanbanLettering("\(count)", fontSize: fontSize)
        HStack(alignment: .top, spacing: 8) {
            ZStack {
                if let limit {
                    let level = (drawnCount ?? Double(count)) / Double(limit)
                    lettering.fill(KanbanColor.bone).mask { KanbanLevel(from: 0, to: level) }
                }
                lettering.stroke(KanbanColor.bone, lineWidth: 1.25)
            }
            .frame(width: lettering.size.width, height: lettering.size.height)
            if let limit {
                KanbanGauge(count: count, level: (drawnCount ?? Double(count)) / Double(limit), limit: limit)
                    .frame(height: lettering.size.height)
            }
        }
        .onChange(of: count) { before, count in
            drawnCount = Double(before)
            // After the drop: its first frame has the number, and only then the level rises.
            Task { withAnimation(reducesMotion ? nil : .easeOut(duration: 0.35)) { drawnCount = Double(count) } }
        }
    }
}

/// The step the held card would add to the figure, hatched.
struct KanbanFigureNextStep: View {
    let count: Int
    let limit: Int
    let fontSize: CGFloat

    var body: some View {
        let lettering = KanbanLettering("\(count)", fontSize: fontSize)
        KanbanHatching()
            .stroke(KanbanColor.bone, lineWidth: 1.5)
            .mask { lettering }
            .mask { KanbanLevel(from: Double(count) / Double(limit), to: Double(count + 1) / Double(limit)) }
            .frame(width: lettering.size.width, height: lettering.size.height)
    }
}

/// A band of the figure, from one share of its height to another, counted from the foot.
nonisolated private struct KanbanLevel: Shape {
    var from: Double
    var to: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(from, to) }
        set { (from, to) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        guard to > from else { return Path() }
        // Round digits reach a little beyond a capital's height, at the foot and at the top.
        let overshoot = rect.height * 0.03
        let bottom = from <= 0 ? rect.maxY + overshoot : rect.maxY - rect.height * from
        let top = to >= 1 ? rect.minY - overshoot : rect.maxY - rect.height * to
        return Path(CGRect(x: rect.minX - overshoot, y: top, width: rect.width + 2 * overshoot, height: max(bottom - top, 0)))
    }
}

/// Lines that lean, five points apart.
nonisolated struct KanbanHatching: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: 5) {
                path.move(to: CGPoint(x: x, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            }
        }
    }
}

/// A scale beside the figure, one step for each card, with "3 / 4" at the level.
private struct KanbanGauge: View {
    let count: Int
    let level: Double
    let limit: Int

    var body: some View {
        GeometryReader { place in
            let height = place.size.height
            let y = (height * (1 - min(level, 1))).rounded()
            ForEach(0...limit, id: \.self) { step in
                KanbanColor.ash.frame(width: 6, height: 1)
                    .offset(x: place.size.width - 6, y: (height * CGFloat(step) / CGFloat(limit)).rounded() - (step == limit ? 1 : 0))
            }
            KanbanColor.bone.frame(height: 2).offset(y: min(y, height - 2))
            Text("\(count) / \(limit)")
                .font(.kanbanBold(15))
                .fixedSize()
                // Below the line, but near the foot, where there is no room.
                .offset(y: level < 0.3 ? y - 21 : y + 5)
        }
        .accessibilityHidden(true)
    }
}
