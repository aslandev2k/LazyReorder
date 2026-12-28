import SwiftUI

/// The sign of a kind of place: what is painted on one wall tile of the city. A group of ideas has it at its name, and an
/// entry on its ticket.
nonisolated enum TripTilePattern {
    case star, petals, leaves, waves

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
                // Eight points: two squares, one of them turned.
                for turn in [0.0, .pi / 4] {
                    for corner in 0..<4 {
                        let angle = turn + Double(corner) * .pi / 2 + .pi / 4, point = CGPoint(x: tile.midX + cos(angle) * side * 0.5, y: tile.midY + sin(angle) * side * 0.5)
                        if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                    path.closeSubpath()
                }
            case .petals:
                // Four petals that meet in the middle.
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
                // Quarter rounds from two corners meet in a leaf.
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

struct TripTileSign: View {
    nonisolated static let side: CGFloat = 24
    let pattern: TripTilePattern

    var body: some View {
        pattern.paint(on: CGRect(x: 0, y: 0, width: Self.side, height: Self.side))
            .fill(TripInk.glaze.color.opacity(0.7))
            .frame(width: Self.side, height: Self.side)
            .accessibilityHidden(true)
    }
}
