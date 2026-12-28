import SwiftUI

/// The inks of the sheet: a deep Prussian blue, pale lines, chalk for what counts, and one red pencil for what does
/// not fit. The four soft pencils belong to the epics, each with a hatch of its own, as materials have in a drawing.
enum SprintInk {
    static let ground = Color(red: 0.043, green: 0.169, blue: 0.314)
    static let margin = Color(red: 0.027, green: 0.122, blue: 0.239)
    static let raised = Color(red: 0.075, green: 0.243, blue: 0.424)
    static let line = Color(red: 0.443, green: 0.627, blue: 0.808)
    static let note = Color(red: 0.675, green: 0.804, blue: 0.918)
    static let chalk = Color(red: 0.957, green: 0.965, blue: 0.937)
    static let redPencil = Color(red: 1, green: 0.494, blue: 0.424)

    static func pencil(for epic: SprintEpic) -> Color {
        switch epic {
        case .offline: Color(red: 0.525, green: 0.878, blue: 0.918)
        case .gates: Color(red: 0.953, green: 0.824, blue: 0.545)
        case .timetables: Color(red: 0.698, green: 0.890, blue: 0.608)
        case .refunds: Color(red: 0.843, green: 0.749, blue: 0.973)
        }
    }
}

/// Lettering of the sheet: DIN, as on German drawings, and a monospaced type for all that is measured. Both DIN types
/// come with macOS; without them the system's own takes their place.
enum SprintType {
    static func heading(_ size: CGFloat) -> Font { .custom("DINCondensed-Bold", fixedSize: size) }
    static func lettering(_ size: CGFloat) -> Font { .custom("DINAlternate-Bold", fixedSize: size) }
    static func measure(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

/// The squared paper, 10 points to a square, a stronger line each 50. All sizes of the page are whole squares.
struct SprintGrid: View {
    /// Where the view stands on the page, so that the squares of a heading go on from those around it.
    var origin = CGPoint.zero

    var body: some View {
        Canvas { canvas, size in
            for isStrong in [false, true] {
                let step: CGFloat = isStrong ? 50 : 10
                var lines = Path()
                for x in stride(from: -origin.x.truncatingRemainder(dividingBy: step), through: size.width, by: step) {
                    lines.addRect(CGRect(x: x, y: 0, width: 0.5, height: size.height))
                }
                for y in stride(from: -origin.y.truncatingRemainder(dividingBy: step), through: size.height, by: step) {
                    lines.addRect(CGRect(x: 0, y: y, width: size.width, height: 0.5))
                }
                canvas.fill(lines, with: .color(SprintInk.line.opacity(isStrong ? 0.20 : 0.09)))
            }
        }
        .background(SprintInk.ground)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The hatch of an epic, so that no epic is told by its color alone.
struct SprintHatch: Shape {
    let epic: SprintEpic

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        func addDiagonals(rising: Bool, gap: CGFloat) {
            for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: gap) {
                path.move(to: CGPoint(x: x, y: rising ? rect.maxY : rect.minY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rising ? rect.minY : rect.maxY))
            }
        }
        switch epic {
        case .offline:
            addDiagonals(rising: true, gap: 5)
        case .gates:
            for y in stride(from: rect.minY + 3, to: rect.maxY, by: 4) {
                path.move(to: CGPoint(x: rect.minX, y: y))
                path.addLine(to: CGPoint(x: rect.maxX, y: y))
            }
        case .timetables:
            addDiagonals(rising: true, gap: 8)
            addDiagonals(rising: false, gap: 8)
        case .refunds:
            for (row, y) in stride(from: rect.minY + 3, to: rect.maxY, by: 4).enumerated() {
                for x in stride(from: rect.minX + (row.isMultiple(of: 2) ? 2 : 4), to: rect.maxX, by: 4) {
                    path.addEllipse(in: CGRect(x: x - 0.4, y: y - 0.4, width: 0.8, height: 0.8))
                }
            }
        }
        return path
    }
}

struct SprintEpicSwatch: View {
    let epic: SprintEpic

    var body: some View {
        SprintHatch(epic: epic)
            .stroke(SprintInk.pencil(for: epic), lineWidth: 1)
            .background(SprintInk.pencil(for: epic).opacity(0.14))
            .clipped()
            .accessibilityHidden(true)
    }
}

/// The scalloped line a checker draws around what has to change.
struct SprintRevisionCloud: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let corners = [
            CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY),
        ]
        var path = Path()
        path.move(to: corners[0])
        for (index, start) in corners.enumerated() {
            let end = corners[(index + 1) % 4]
            let length = abs(end.x - start.x) + abs(end.y - start.y)
            let bowCount = max((length / 16).rounded(), 1)
            let step = CGVector(dx: (end.x - start.x) / bowCount, dy: (end.y - start.y) / bowCount)
            // Outward is to the left of the way around.
            let out = CGVector(dx: (end.y - start.y) / length * 8, dy: -(end.x - start.x) / length * 8)
            for bow in 0..<Int(bowCount) {
                let from = CGPoint(x: start.x + step.dx * CGFloat(bow), y: start.y + step.dy * CGFloat(bow))
                path.addQuadCurve(
                    to: CGPoint(x: from.x + step.dx, y: from.y + step.dy),
                    control: CGPoint(x: from.x + step.dx / 2 + out.dx, y: from.y + step.dy / 2 + out.dy)
                )
            }
        }
        return path
    }
}

/// The corners of a rectangle, as crop marks: around what is selected, and around what would take the held issue.
struct SprintCornerMarks: Shape {
    var length: CGFloat = 8

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        for (x, dx) in [(rect.minX, length), (rect.maxX, -length)] {
            for (y, dy) in [(rect.minY, length), (rect.maxY, -length)] {
                path.move(to: CGPoint(x: x + dx, y: y))
                path.addLine(to: CGPoint(x: x, y: y))
                path.addLine(to: CGPoint(x: x, y: y + dy))
            }
        }
        return path
    }
}

/// A slim arrow head, as at the ends of a measure. Its point is at the given side.
struct SprintArrowHead: Shape {
    let pointsTo: HorizontalEdge

    nonisolated func path(in rect: CGRect) -> Path {
        let tip = pointsTo == .leading ? rect.minX : rect.maxX, back = pointsTo == .leading ? rect.maxX : rect.minX
        return Path { path in
            path.addLines([CGPoint(x: tip, y: rect.midY), CGPoint(x: back, y: rect.minY), CGPoint(x: back, y: rect.maxY)])
            path.closeSubpath()
        }
    }
}

/// A word in a box with square corners.
struct SprintButtonStyle: ButtonStyle {
    var height: CGFloat = 30
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        Label(configuration: configuration, height: height, isOn: isOn)
    }

    private struct Label: View {
        let configuration: Configuration
        let height: CGFloat
        let isOn: Bool
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let isInverted = configuration.isPressed || isOn
            configuration.label
                .font(SprintType.lettering(12.5))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isInverted ? SprintInk.ground : SprintInk.chalk)
                .padding(.horizontal, 10)
                .frame(height: height)
                .background(isInverted ? SprintInk.chalk : isHovered && isEnabled ? SprintInk.raised : SprintInk.ground)
                .overlay { Rectangle().strokeBorder(isHovered && isEnabled ? SprintInk.chalk : SprintInk.line, lineWidth: 1) }
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }
    }
}
