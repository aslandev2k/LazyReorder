import SwiftUI

/// The sign of a kind of block, as a shape one would find in a box of wooden toys. It always stands beside words that
/// say the kind too.
struct FormKindSign: View {
    let kind: FormBlockKind

    var body: some View {
        let shape = FormKindShape(kind: kind)
        ZStack {
            // Seen through the window of a picture too, as its back.
            shape.fill(kind.paint.shade).offset(y: 2)
            shape.fill(kind.paint.shade)
            shape.fill(kind.paint.face, style: FillStyle(eoFill: true))
        }
        .frame(width: FormSize.sign - 2, height: FormSize.sign - 2)
        .frame(width: FormSize.sign, height: FormSize.sign, alignment: .top)
        .accessibilityHidden(true)
    }
}

nonisolated struct FormKindShape: Shape {
    let kind: FormBlockKind

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        // Drawn in a square of 1, and the right half is the left one in a mirror.
        let left = Self.leftSide(of: kind)
        let points = (left + left.reversed().map { CGPoint(x: 1 - $0.x, y: $0.y) })
            .map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) }
        var path = Self.outline(through: points, cornerRadius: min(rect.width, rect.height) * 0.07)
        if kind == .picture {
            let side = min(rect.width, rect.height) * 0.42
            // Around the same way as the outline, so that the shade has no window: one would see through it else.
            path.move(to: CGPoint(x: rect.midX + side / 2, y: rect.midY))
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: side / 2, startAngle: .zero, endAngle: .degrees(360), clockwise: true)
            path.closeSubpath()
        }
        return path
    }

    /// From the top to the bottom.
    private static func leftSide(of kind: FormBlockKind) -> [CGPoint] {
        switch kind {
        case .shortText:
            return arc(center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, from: -90, to: -270)
        case .longText:
            return (0...24).map { step in
                let share = CGFloat(step) / 24
                return CGPoint(x: 0.09 + 0.09 * cos(4 * .pi * share), y: share)
            }
        case .choice:
            return [CGPoint(x: 0.5, y: 0), CGPoint(x: 0, y: 0.5), CGPoint(x: 0.5, y: 1)]
        case .rating:
            return (0..<4).flatMap { index in
                let x = 0.375 - 0.125 * CGFloat(index)
                return [CGPoint(x: x, y: CGFloat(index) / 4), CGPoint(x: x, y: CGFloat(index + 1) / 4)]
            }
        case .date:
            return [.zero] + arc(center: CGPoint(x: 0, y: 0.5), radius: 0.25, from: -90, to: 90) + [CGPoint(x: 0, y: 1)]
        case .picture:
            return [.zero, CGPoint(x: 0, y: 1)]
        case .statement:
            return arc(center: CGPoint(x: 0.5, y: 0.5), radius: 0.5, from: -90, to: -180) + [CGPoint(x: 0, y: 1)]
        case .welcome:
            return [CGPoint(x: 0.5, y: 0), CGPoint(x: 0, y: 0.5), CGPoint(x: 0, y: 1)]
        case .consent:
            return [CGPoint(x: 0.22, y: 0.12), CGPoint(x: 0, y: 1)]
        }
    }

    private static func arc(center: CGPoint, radius: CGFloat, from start: Double, to end: Double) -> [CGPoint] {
        (0...24).map { step in
            let angle = (start + (end - start) * Double(step) / 24) * .pi / 180
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
    }

    /// A closed line through all points. A curve comes as many points with small turns, and only real corners are rounded.
    private static func outline(through points: [CGPoint], cornerRadius: CGFloat) -> Path {
        // Two halves of a round shape meet in the same point.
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
}
