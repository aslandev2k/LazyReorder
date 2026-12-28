import SwiftUI

/// The outline of a block. Its left edge is cut by its kind, and by what the block holds: a choice has a tooth for each
/// of its options, a rating a step for each grade.
nonisolated struct FormPieceShape: Shape {
    let kind: FormBlockKind
    /// The teeth of a choice, or the steps of a rating.
    var partCount = 5
    /// A piece that stands alone is cut on both sides, a wide block on its left one.
    var isCutOnBothSides = false
    /// All corners are a little round, as on a toy.
    var cornerRadius: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let edge = leftEdge(size: rect.size).map { CGPoint(x: rect.minX + $0.x, y: rect.minY + $0.y) }
        let right = isCutOnBothSides
            ? edge.reversed().map { CGPoint(x: rect.minX + rect.maxX - $0.x, y: $0.y) }
            : [CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.minY)]
        var path = Self.outline(through: edge + right, cornerRadius: cornerRadius)
        if kind == .picture {
            // A round window: the handle of a picture is looked through.
            let side = isCutOnBothSides ? min(rect.width, rect.height) * 0.46 : 36
            let center = isCutOnBothSides ? CGPoint(x: rect.midX, y: rect.midY) : CGPoint(x: rect.minX + 42, y: rect.minY + 42)
            path.addEllipse(in: CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side))
        }
        return path
    }

    /// A closed line through all points. A curve comes as many points with small turns, and only real corners are rounded.
    private static func outline(through points: [CGPoint], cornerRadius: CGFloat) -> Path {
        // Two halves of a round piece meet in the same point.
        var corners: [CGPoint] = []
        for point in points where corners.last.map({ hypot($0.x - point.x, $0.y - point.y) > 0.01 }) ?? true { corners.append(point) }
        if let first = corners.first, let last = corners.last, hypot(first.x - last.x, first.y - last.y) < 0.01 { corners.removeLast() }
        guard corners.count > 2 else { return Path() }
        var path = Path()
        path.move(to: CGPoint(x: (corners[0].x + corners[corners.count - 1].x) / 2, y: (corners[0].y + corners[corners.count - 1].y) / 2))
        for index in corners.indices {
            let corner = corners[index], previous = corners[(index + corners.count - 1) % corners.count], next = corners[(index + 1) % corners.count]
            let into = atan2(corner.y - previous.y, corner.x - previous.x), out = atan2(next.y - corner.y, next.x - corner.x)
            let turn = abs(atan2(sin(out - into), cos(out - into)))
            guard turn > 0.35 else {
                path.addLine(to: corner)
                continue
            }
            let room = min(hypot(corner.x - previous.x, corner.y - previous.y), hypot(next.x - corner.x, next.y - corner.y)) / 2
            path.addArc(tangent1End: corner, tangent2End: next, radius: min(cornerRadius, room / tan(turn / 2)))
        }
        path.closeSubpath()
        return path
    }

    /// From the top to the bottom, with `x` from 0, the outermost, inwards.
    private func leftEdge(size: CGSize) -> [CGPoint] {
        let height = size.height, half = size.width / 2
        /// How deep the cut goes: a share of a small piece, some points of a wide block.
        func depth(_ share: CGFloat, _ points: CGFloat) -> CGFloat { isCutOnBothSides ? size.width * share : points }
        switch kind {
        case .shortText:
            let depth = min(height / 2, isCutOnBothSides ? half : 52)
            return (0...40).map { step in
                let angle = CGFloat.pi * CGFloat(step) / 40
                return CGPoint(x: depth * (1 - sin(angle)), y: height / 2 * (1 - cos(angle)))
            }
        case .longText:
            let depth = depth(0.15, 14), waves = max(2, (height / (isCutOnBothSides ? 16 : 34)).rounded())
            return (0...Int(waves * 12)).map { step in
                let share = CGFloat(step) / (waves * 12)
                return CGPoint(x: depth * (0.5 + 0.5 * cos(2 * .pi * waves * share)), y: share * height)
            }
        case .choice:
            let depth = depth(0.17, 18), tooth = height / CGFloat(max(partCount, 1))
            return (0..<max(partCount, 1)).flatMap { index in
                [CGPoint(x: depth, y: tooth * CGFloat(index)), CGPoint(x: 0, y: tooth * (CGFloat(index) + 0.5))]
            } + [CGPoint(x: depth, y: height)]
        case .rating:
            let count = max(partCount, 2), depth = depth(0.36, 28), step = height / CGFloat(count)
            return (0..<count).flatMap { index in
                let x = depth * (1 - CGFloat(index) / CGFloat(count - 1))
                return [CGPoint(x: x, y: step * CGFloat(index)), CGPoint(x: x, y: step * CGFloat(index + 1))]
            }
        case .date:
            let radius = min(depth(0.26, 26), height * 0.34)
            let arch = (0...30).map { step -> CGPoint in
                let angle = CGFloat.pi * (CGFloat(step) / 30 - 0.5)
                return CGPoint(x: radius * cos(angle), y: height / 2 + radius * sin(angle))
            }
            return [.zero] + arch + [CGPoint(x: 0, y: height)]
        case .picture:
            return [.zero, CGPoint(x: 0, y: height)]
        case .statement:
            let radius = min(isCutOnBothSides ? half : 48, height * 0.8)
            return (0...30).map { step in
                let angle = CGFloat.pi / 2 * CGFloat(step) / 30
                return CGPoint(x: radius * (1 - sin(angle)), y: radius * (1 - cos(angle)))
            } + [CGPoint(x: 0, y: height)]
        case .welcome:
            let depth = isCutOnBothSides ? half : 56, eaves = min(height * 0.62, isCutOnBothSides ? .infinity : 62)
            return [CGPoint(x: depth, y: 0), CGPoint(x: 0, y: eaves), CGPoint(x: 0, y: height)]
        case .consent:
            return [CGPoint(x: depth(0.2, 26), y: 0), CGPoint(x: 0, y: height)]
        }
    }
}

/// A piece of wood: its face, and the side below it.
struct FormPiece: View {
    let kind: FormBlockKind
    var partCount = 5
    var isCutOnBothSides = false
    var cornerRadius: CGFloat = 6
    var sideHeight: CGFloat = 6

    var body: some View {
        let shape = FormPieceShape(kind: kind, partCount: partCount, isCutOnBothSides: isCutOnBothSides, cornerRadius: cornerRadius)
        let holes = FillStyle(eoFill: true)
        ZStack {
            shape.fill(kind.paint.shade, style: holes).offset(y: sideHeight)
            shape.fill(kind.paint.shade, style: holes).offset(y: sideHeight / 2)
            shape.fill(kind.paint.face, style: holes)
        }
        // One layer, so that the row left behind is dimmed as one.
        .compositingGroup()
        .padding(.bottom, sideHeight)
    }
}

extension FormBlock {
    /// How much of a block of the form is its handle.
    static let edgeWidth: CGFloat = 80

    /// A question that depends on another one is a smaller block.
    var indentInForm: CGFloat { condition == nil ? 0 : 40 }

    /// Where on such a block the tongue is that reaches up into the block above.
    static let tongueInset: CGFloat = 96

    /// What the edge of this block shows of what it holds.
    var edgePartCount: Int { kind == .choice ? options.count : Self.gradeCount }
}
