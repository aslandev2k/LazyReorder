import SwiftUI

/// The azulejos at the side of the ideas: a pattern for each group, made of one tile.
nonisolated enum TripTilePattern: CaseIterable {
    case star, petals, leaves, waves

    /// By the place of the group among the ideas.
    init(groupIndex: Int) { self = Self.allCases[groupIndex % Self.allCases.count] }

    /// `nil` for what belongs to no group of ideas.
    init?(of kind: TripKind) {
        switch kind {
        case .travel: return nil
        case .sight: self = .star
        case .food: self = .petals
        case .outdoors: self = .leaves
        case .indoors: self = .waves
        }
    }

    /// What is painted on one tile.
    func paint(on tile: CGRect) -> Path {
        let side = tile.width, x = tile.minX, y = tile.minY
        return Path { path in
            switch self {
            case .star:
                // Eight points in the middle, and a quarter of a square at each corner, which four tiles close.
                for turn in [0.0, .pi / 4] {
                    for corner in 0..<4 {
                        let angle = turn + Double(corner) * .pi / 2 + .pi / 4, point = CGPoint(x: tile.midX + cos(angle) * side * 0.4, y: tile.midY + sin(angle) * side * 0.4)
                        if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    path.closeSubpath()
                }
                for corner in [CGPoint(x: x, y: y), CGPoint(x: x + side, y: y), CGPoint(x: x, y: y + side), CGPoint(x: x + side, y: y + side)] {
                    let inward = CGPoint(x: corner.x == x ? 1 : -1, y: corner.y == y ? 1 : -1)
                    path.move(to: corner)
                    path.addLine(to: CGPoint(x: corner.x + inward.x * side * 0.2, y: corner.y))
                    path.addLine(to: CGPoint(x: corner.x, y: corner.y + inward.y * side * 0.2))
                    path.closeSubpath()
                }
            case .petals:
                // Four petals that meet in the middle, a round of four tiles between them.
                for (from, to) in [((0.0, 0.0), (1.0, 1.0)), ((1.0, 0.0), (0.0, 1.0))] {
                    let start = CGPoint(x: x + side * from.0, y: y + side * from.1), end = CGPoint(x: x + side * to.0, y: y + side * to.1)
                    let middle = CGPoint(x: tile.midX, y: tile.midY)
                    for (a, b) in [(start, middle), (middle, end)] {
                        let bend = CGPoint(x: (a.y - b.y) * 0.42, y: (b.x - a.x) * 0.42), half = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                        path.move(to: a)
                        path.addQuadCurve(to: b, control: CGPoint(x: half.x + bend.x, y: half.y + bend.y))
                        path.addQuadCurve(to: a, control: CGPoint(x: half.x - bend.x, y: half.y - bend.y))
                    }
                }
            case .leaves:
                // Quarter rounds from two corners: over several tiles a rank of leaves.
                path.move(to: CGPoint(x: x, y: y))
                path.addArc(center: CGPoint(x: x + side, y: y), radius: side, startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
                path.addArc(center: CGPoint(x: x, y: y + side), radius: side, startAngle: .degrees(0), endAngle: .degrees(270), clockwise: true)
                path.closeSubpath()
            case .waves:
                for band in 0..<3 {
                    let top = y + side * (CGFloat(band) / 3 + 0.05), height = side * 0.16
                    path.move(to: CGPoint(x: x, y: top + height))
                    path.addQuadCurve(to: CGPoint(x: x + side / 2, y: top + height), control: CGPoint(x: x + side / 4, y: top - height * 0.6))
                    path.addQuadCurve(to: CGPoint(x: x + side, y: top + height), control: CGPoint(x: x + side * 0.75, y: top + height * 2.6))
                    path.addLine(to: CGPoint(x: x + side, y: top + height * 1.9))
                    path.addQuadCurve(to: CGPoint(x: x + side / 2, y: top + height * 1.9), control: CGPoint(x: x + side * 0.75, y: top + height * 3.5))
                    path.addQuadCurve(to: CGPoint(x: x, y: top + height * 1.9), control: CGPoint(x: x + side / 4, y: top + height * 0.3))
                    path.closeSubpath()
                }
            }
        }
    }
}

/// Tiles printed on a ticket, so that its kind is known by the pattern of its group too.
nonisolated struct TripTilePrint: Shape {
    static let side: CGFloat = 16
    let pattern: TripTilePattern

    func path(in rect: CGRect) -> Path {
        Path { path in
            for y in stride(from: rect.minY, to: rect.maxY, by: Self.side) {
                for x in stride(from: rect.minX, to: rect.maxX, by: Self.side) {
                    path.addPath(pattern.paint(on: CGRect(x: x, y: y, width: Self.side, height: Self.side)))
                }
            }
        }
    }
}

/// A wall of one tile, as large as it is given room. Heights that are a multiple of the side go on without a cut.
struct TripTiles: View {
    static let side: CGFloat = 24
    let pattern: TripTilePattern

    var body: some View {
        Canvas { canvas, size in
            canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(TripInk.glaze.color))
            for y in stride(from: 0, to: size.height, by: Self.side) {
                for x in stride(from: 0, to: size.width, by: Self.side) {
                    let tile = CGRect(x: x, y: y, width: Self.side, height: Self.side)
                    canvas.fill(pattern.paint(on: tile), with: .color(TripInk.cobalt.color))
                    canvas.stroke(Path(tile), with: .color(TripInk.deep.color.opacity(0.5)), lineWidth: 0.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
