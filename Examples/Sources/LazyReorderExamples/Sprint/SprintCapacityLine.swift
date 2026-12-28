import SwiftUI

/// What the measure of a sprint says: its points, those of a held issue that would come to them, and the capacity.
nonisolated struct SprintCapacityReading: Equatable {
    let plannedPoints: Int
    /// The points of an issue that is held over the sprint and is not in it. `nil`: there is none.
    var addedPoints: Int?
    let capacity: Int

    var totalPoints: Int { plannedPoints + (addedPoints ?? 0) }
    var overrunPoints: Int { max(totalPoints - capacity, 0) }

    var text: String {
        guard let addedPoints else { return "\(plannedPoints) / \(capacity) pt" }
        return "\(plannedPoints) + \(addedPoints) = \(totalPoints) / \(capacity) pt"
    }

    var remainderText: String {
        overrunPoints > 0 ? "\(overrunPoints) over" : totalPoints == capacity ? "full" : "\(capacity - totalPoints) free"
    }
}

/// The capacity of a sprint as a dimension line, drawn to scale over its issues, each a segment as long as its points.
/// What does not fit breaks out of the witness lines in red pencil.
struct SprintCapacityLine: View {
    let sprintName: String
    let reading: SprintCapacityReading
    let issues: [SprintIssue]
    /// The same in all sprints, so that their lengths can be compared.
    let pointWidth: CGFloat
    var heldIssue: SprintIssue?
    var selectedIssueID: SprintIssue.ID?
    var isRefused = false
    /// The bar alone, for a sprint that is over: its measure takes no more changes.
    var isCompact = false

    /// A scale at which every sprint fits, also with a large issue held over it, in half points so that edges stay sharp.
    static func pointWidth(for plan: SprintPlan, width: CGFloat) -> CGFloat {
        let most = plan.sprints.map { max($0.capacity + 5, plan.group(.sprint($0.id))?.points ?? 0) }.max() ?? 0
        // In steps, so that one more issue seldom changes the scale of all the others.
        let longest = (most + 4) / 5 * 5
        let widest = min((width - 55) / CGFloat(longest + 8), width / CGFloat(longest + 13))
        return max((widest * 2).rounded(.down) / 2, 1)
    }

    private static let lineY: CGFloat = 8
    private static let bar = (top: 20.0, height: 20.0)

    var body: some View {
        if isCompact { compactBar } else { line }
    }

    private var compactBar: some View {
        HStack(spacing: 1) {
            ForEach(issues) { issue in
                SprintInk.pencil(for: issue.epic).opacity(0.8)
                    .overlay { if issue.id == selectedIssueID { SprintInk.chalk } }
                    .frame(width: max(CGFloat(issue.points ?? 0) * pointWidth - 1, 0))
            }
        }
        .frame(width: capacityX, height: 8, alignment: .leading)
        .background(SprintInk.margin)
        .overlay(alignment: .trailing) { Rectangle().fill(SprintInk.chalk).frame(width: 1, height: 16) }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private var line: some View {
        Canvas { canvas, size in
            drawTrack(in: canvas)
            drawSegments(in: canvas)
            drawOverrun(in: canvas)
            drawNumbers(in: canvas)
            drawDimension(in: canvas)
            drawRemainder(in: canvas, width: size.width)
        }
        .frame(height: 50)
        .accessibilityElement()
        // All in the label: macOS tells no value of an element that is no control.
        .accessibilityLabel("\(sprintName): \(reading.text), \(reading.remainderText)")
    }

    private var capacityX: CGFloat { CGFloat(reading.capacity) * pointWidth }

    private func segment(from startPoints: Int, _ points: Int) -> CGRect {
        CGRect(x: CGFloat(startPoints) * pointWidth, y: Self.bar.top, width: CGFloat(points) * pointWidth, height: Self.bar.height)
    }

    /// The empty bar, with a tick for each point as on a ruler.
    private func drawTrack(in canvas: GraphicsContext) {
        let track = segment(from: 0, reading.capacity)
        canvas.fill(Path(track), with: .color(SprintInk.margin.opacity(0.7)))
        canvas.stroke(Path(track.insetBy(dx: 0.5, dy: 0.5)), with: .color(SprintInk.line.opacity(0.6)), lineWidth: 1)
        var ticks = Path()
        for point in 0...reading.capacity {
            ticks.addRect(CGRect(x: CGFloat(point) * pointWidth, y: track.maxY + 2, width: 0.5, height: point.isMultiple(of: 5) ? 6 : 3))
        }
        canvas.fill(ticks, with: .color(SprintInk.line))
        if issues.isEmpty, reading.addedPoints == nil {
            let words = Text("Nothing planned yet. Drop an issue here.").font(SprintType.lettering(12.5)).foregroundStyle(SprintInk.note)
            canvas.draw(words, in: CGRect(x: track.minX + 10, y: track.midY - 8, width: track.width - 20, height: 16))
        }
    }

    private func drawSegments(in canvas: GraphicsContext) {
        var startPoints = 0
        for issue in issues {
            guard let points = issue.points else { continue }
            draw(issue, segment(from: startPoints, points), in: canvas)
            startPoints += points
        }
        guard let heldIssue, let addedPoints = reading.addedPoints else { return }
        let added = segment(from: startPoints, addedPoints)
        canvas.fill(Path(added), with: .color(SprintInk.pencil(for: heldIssue.epic).opacity(0.16)))
        drawDashedOutline(added, isRefused ? SprintInk.redPencil : SprintInk.chalk, in: canvas)
    }

    /// Last, on a plate of their own, so that no hatch runs through them.
    private func drawNumbers(in canvas: GraphicsContext) {
        var startPoints = 0
        for issue in issues {
            guard let points = issue.points else { continue }
            let rect = segment(from: startPoints, points)
            startPoints += points
            if issue.id == heldIssue?.id { continue }
            let isFilled = issue.isDone || issue.id == selectedIssueID
            draw(points, in: rect, isFilled ? SprintInk.margin : SprintInk.chalk, onPlate: !isFilled, canvas)
        }
        guard let addedPoints = reading.addedPoints else { return }
        draw(addedPoints, in: segment(from: startPoints, addedPoints), isRefused ? SprintInk.redPencil : SprintInk.chalk, onPlate: true, canvas)
    }

    private func draw(_ issue: SprintIssue, _ rect: CGRect, in canvas: GraphicsContext) {
        let pencil = SprintInk.pencil(for: issue.epic)
        if issue.id == heldIssue?.id {
            // It is in the hand: its place in the bar is only outlined.
            drawDashedOutline(rect, SprintInk.note, in: canvas)
            return
        }
        let isSelected = issue.id == selectedIssueID
        if issue.isDone {
            canvas.fill(Path(rect), with: .color(pencil.opacity(0.8)))
        } else {
            canvas.fill(Path(rect), with: .color(isSelected ? SprintInk.chalk : pencil.opacity(0.16)))
            var clipped = canvas
            clipped.clip(to: Path(rect))
            if !isSelected { clipped.stroke(SprintHatch(epic: issue.epic).path(in: rect), with: .color(pencil.opacity(0.75)), lineWidth: 0.75) }
        }
        canvas.stroke(Path(rect.insetBy(dx: 0.5, dy: 0.5)), with: .color(isSelected ? SprintInk.chalk : pencil), lineWidth: 1)
    }

    private func drawDashedOutline(_ rect: CGRect, _ ink: Color, in canvas: GraphicsContext) {
        canvas.stroke(Path(rect.insetBy(dx: 0.75, dy: 0.75)), with: .color(ink), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
    }

    private func draw(_ points: Int, in rect: CGRect, _ ink: Color, onPlate hasPlate: Bool, _ canvas: GraphicsContext) {
        guard rect.width >= 14 else { return }
        var rect = rect
        // The end of the capacity runs through this one: the number goes into the longer part.
        if rect.minX < capacityX, capacityX < rect.maxX {
            let isLeftPartLonger = capacityX - rect.minX >= rect.maxX - capacityX
            rect = CGRect(
                x: isLeftPartLonger ? rect.minX : capacityX, y: rect.minY,
                width: isLeftPartLonger ? capacityX - rect.minX : rect.maxX - capacityX, height: rect.height
            )
        }
        let number = canvas.resolve(Text("\(points)").font(SprintType.measure(11, .bold)).foregroundStyle(ink))
        if hasPlate {
            let size = number.measure(in: rect.size)
            let plate = CGRect(x: rect.midX - size.width / 2 - 2, y: rect.midY - 7, width: size.width + 4, height: 14)
            canvas.fill(Path(plate), with: .color(SprintInk.ground))
        }
        canvas.draw(number, at: CGPoint(x: rect.midX, y: rect.midY))
    }

    /// What lies beyond the capacity, crossed out over the segments, with the way it goes too far.
    private func drawOverrun(in canvas: GraphicsContext) {
        guard reading.overrunPoints > 0 else { return }
        let overrun = segment(from: reading.capacity, reading.overrunPoints)
        var clipped = canvas
        clipped.clip(to: Path(overrun))
        clipped.fill(Path(overrun), with: .color(SprintInk.redPencil.opacity(0.18)))
        var strokes = Path()
        for x in stride(from: overrun.minX - overrun.height, to: overrun.maxX, by: 7) {
            strokes.move(to: CGPoint(x: x, y: overrun.minY))
            strokes.addLine(to: CGPoint(x: x + overrun.height, y: overrun.maxY))
        }
        clipped.stroke(strokes, with: .color(SprintInk.redPencil), lineWidth: 1.25)
        let isDashed = reading.addedPoints != nil
        canvas.stroke(
            Path(overrun.insetBy(dx: 0.75, dy: 0.75)), with: .color(SprintInk.redPencil),
            style: StrokeStyle(lineWidth: 1.5, dash: isDashed ? [4, 3] : [])
        )
        var way = Path()
        way.addRect(CGRect(x: overrun.minX, y: Self.lineY - 0.75, width: overrun.width - 6, height: 1.5))
        way.addRect(CGRect(x: overrun.maxX - 1, y: 1, width: 1, height: Self.bar.top + Self.bar.height + 6))
        canvas.fill(way, with: .color(SprintInk.redPencil))
        canvas.fill(arrowHead(endingAt: overrun.maxX - 1, pointsTo: .trailing), with: .color(SprintInk.redPencil))
    }

    private func arrowHead(endingAt x: CGFloat, pointsTo edge: HorizontalEdge) -> Path {
        SprintArrowHead(pointsTo: edge).path(in: CGRect(x: edge == .leading ? x : x - 10, y: Self.lineY - 3, width: 10, height: 6))
    }

    private func drawDimension(in canvas: GraphicsContext) {
        let ink = SprintInk.chalk
        let measure = canvas.resolve(
            Text(reading.text).font(SprintType.measure(12.5, .semibold)).foregroundStyle(reading.overrunPoints > 0 ? SprintInk.redPencil : ink)
        )
        let gap = measure.measure(in: CGSize(width: 400, height: 20)).width / 2 + 8
        var lines = Path()
        // The witness lines, from above the measure to below the bar.
        for x in [0, capacityX - 1] { lines.addRect(CGRect(x: x, y: 1, width: 1, height: Self.bar.top + Self.bar.height + 6)) }
        lines.addRect(CGRect(x: 6, y: Self.lineY - 0.5, width: max(capacityX / 2 - gap - 6, 0), height: 1))
        lines.addRect(CGRect(x: capacityX / 2 + gap, y: Self.lineY - 0.5, width: max(capacityX / 2 - gap - 6, 0), height: 1))
        canvas.fill(lines, with: .color(ink))
        canvas.fill(arrowHead(endingAt: 1, pointsTo: .leading), with: .color(ink))
        canvas.fill(arrowHead(endingAt: capacityX - 1, pointsTo: .trailing), with: .color(ink))
        canvas.draw(measure, at: CGPoint(x: capacityX / 2, y: Self.lineY))
    }

    private func drawRemainder(in canvas: GraphicsContext, width: CGFloat) {
        let isOver = reading.overrunPoints > 0
        let remainder = canvas.resolve(
            Text(reading.remainderText).font(SprintType.measure(11, .semibold)).foregroundStyle(isOver ? SprintInk.redPencil : SprintInk.note)
        )
        let endX = max(capacityX, CGFloat(reading.totalPoints) * pointWidth)
        // Beside the largest issue there may be no room for it. The measure says the same.
        guard endX + 8 + remainder.measure(in: CGSize(width: 200, height: 20)).width <= width else { return }
        canvas.draw(remainder, at: CGPoint(x: endX + 8, y: Self.bar.top + Self.bar.height / 2), anchor: .leading)
    }
}
