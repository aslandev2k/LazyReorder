import SwiftUI

nonisolated enum FormScene: Equatable, Sendable { case museum, planets }

/// The pictures of the form, put together from the same shapes as the blocks.
struct FormScenePicture: View {
    let scene: FormScene
    /// For the visitor: the same picture in the tones of the ground.
    var isQuiet = false

    var body: some View {
        Canvas { canvas, size in
            switch scene {
            case .museum: drawMuseum(in: &canvas, size)
            case .planets: drawPlanets(in: &canvas, size)
            }
        }
        .background(FormColor.ink)
        .clipShape(.rect(cornerRadius: 8))
        .accessibilityElement()
        .accessibilityLabel(scene == .museum ? "Picture of the museum" : "Picture of the planets")
        .accessibilityAddTraits(.isImage)
    }

    private func color(_ kind: FormBlockKind, isShade: Bool = false) -> GraphicsContext.Shading {
        guard isQuiet else { return .color(isShade ? kind.paint.shade : kind.paint.face) }
        let tone: Double = switch kind {
        case .shortText: 0.46
        case .choice: 0.62
        case .date: 0.26
        case .longText: 0.36
        case .rating: 0.54
        default: 0.8
        }
        return .color(FormColor.ink.mix(with: FormColor.quiet, by: isShade ? tone * 0.6 : tone))
    }

    private func piece(_ kind: FormBlockKind, _ count: Int, _ rect: CGRect) -> Path {
        FormPieceShape(kind: kind, partCount: count, isCutOnBothSides: true, cornerRadius: 1).path(in: rect)
    }

    private func drawStars(in canvas: inout GraphicsContext, _ size: CGSize) {
        // The same sky each time: places that spread evenly without a pattern.
        for index in 1...26 {
            let x = (Double(index) * 0.7549).truncatingRemainder(dividingBy: 1), y = (Double(index) * 0.5698).truncatingRemainder(dividingBy: 1)
            let side = index.isMultiple(of: 5) ? 3.5 : 2.0
            canvas.fill(Path(ellipseIn: CGRect(x: x * size.width, y: y * size.height * 0.72, width: side, height: side)), with: .color(FormColor.bone.opacity(0.75)))
        }
    }

    private func drawMuseum(in canvas: inout GraphicsContext, _ size: CGSize) {
        drawStars(in: &canvas, size)
        // The width counts too, so that a narrow block has all of the museum.
        let u = min(size.height / 10, size.width / 21.5), middle = size.width / 2, floor = size.height - u * 1.4
        func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: middle + x * u, y: floor - (y + height) * u, width: width * u, height: height * u)
        }
        // The moon, the dome, the hall with its toothed roof, the tower, the stairs, the meadow.
        canvas.fill(Path(ellipseIn: rect(7.4, 5.4, 1.7, 1.7)), with: color(.statement))
        var dome = canvas
        dome.clip(to: Path(rect(-9.5, 3.2, 6, 3.4)))
        dome.fill(Path(ellipseIn: rect(-9.3, 0.6, 5.6, 5.6)), with: color(.longText))
        canvas.fill(Path(rect(-9.8, 0, 6.6, 3.2)), with: color(.longText, isShade: true))
        canvas.fill(Path(rect(-3.2, 0, 6.6, 4.4)), with: color(.shortText))
        var roof = Path()
        roof.move(to: CGPoint(x: middle - 3.2 * u, y: floor - 4.4 * u))
        for tooth in 0..<4 {
            let left = -3.2 + CGFloat(tooth) * 1.65
            roof.addLine(to: CGPoint(x: middle + (left + 0.82) * u, y: floor - 5.9 * u))
            roof.addLine(to: CGPoint(x: middle + (left + 1.65) * u, y: floor - 4.4 * u))
        }
        canvas.fill(roof, with: color(.choice))
        for window in 0..<3 { canvas.fill(Path(ellipseIn: rect(-2.5 + CGFloat(window) * 1.9, 2.7, 1.1, 1.1)), with: .color(FormColor.ink)) }
        let door = Path(roundedRect: rect(-0.65, -1, 1.5, 3), cornerRadius: 0.75 * u)
        var hall = canvas
        hall.clip(to: Path(rect(-3.2, 0, 6.6, 4.4)))
        hall.fill(door, with: .color(FormColor.ink))
        canvas.fill(piece(.rating, 5, rect(3.4, 0, 3.6, 5.2)), with: color(.rating))
        canvas.fill(piece(.welcome, 1, rect(4.45, 5.2, 1.5, 1.9)), with: color(.statement))
        canvas.fill(piece(.shortText, 1, rect(8, 0.6, 2.2, 2.6)), with: color(.date))
        canvas.fill(Path(rect(8.95, 0, 0.3, 1.6)), with: color(.date, isShade: true))
        var meadow = Path()
        meadow.move(to: CGPoint(x: 0, y: size.height))
        for step in 0...60 {
            let x = size.width * CGFloat(step) / 60
            meadow.addLine(to: CGPoint(x: x, y: floor + 0.3 * u - 0.3 * u * cos(x / u * 1.6)))
        }
        meadow.addLine(to: CGPoint(x: size.width, y: size.height))
        canvas.fill(meadow, with: color(.date))
    }

    private func drawPlanets(in canvas: inout GraphicsContext, _ size: CGSize) {
        drawStars(in: &canvas, size)
        let middle = CGPoint(x: size.width / 2, y: size.height * 1.12)
        let planets: [(FormBlockKind, CGFloat, CGFloat, Double)] = [
            (.shortText, 0.5, 0.10, 235), (.date, 0.74, 0.17, 292), (.rating, 0.98, 0.12, 246), (.longText, 1.2, 0.2, 309), (.statement, 1.38, 0.09, 231),
        ]
        canvas.fill(circle(middle, size.height * 0.32), with: color(.choice))
        for (kind, orbit, radius, degrees) in planets {
            canvas.stroke(circle(middle, size.height * orbit), with: .color(FormColor.quiet.opacity(0.35)), lineWidth: 1.5)
            let angle = degrees * .pi / 180
            let center = CGPoint(x: middle.x + cos(angle) * size.height * orbit, y: middle.y + sin(angle) * size.height * orbit)
            canvas.fill(circle(center, size.height * radius), with: color(kind))
            var shade = canvas
            shade.clip(to: circle(center, size.height * radius))
            shade.fill(Path(CGRect(x: center.x - 200, y: center.y, width: 400, height: 200)), with: color(kind, isShade: true))
        }
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
