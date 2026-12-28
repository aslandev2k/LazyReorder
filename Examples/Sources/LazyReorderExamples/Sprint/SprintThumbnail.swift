import SwiftUI

/// The page in small, for the sidebar: a measure over its segments, and one that breaks out in red pencil.
struct SprintThumbnail: View {
    var body: some View {
        Canvas { canvas, size in
            canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(SprintInk.ground))
            var grid = Path()
            for x in stride(from: 4, to: size.width, by: 5) { grid.addRect(CGRect(x: x, y: 0, width: 0.5, height: size.height)) }
            for y in stride(from: 5, to: size.height, by: 5) { grid.addRect(CGRect(x: 0, y: y, width: size.width, height: 0.5)) }
            canvas.fill(grid, with: .color(SprintInk.line.opacity(0.25)))

            let left: CGFloat = 5, right = (size.width * 0.72).rounded(), end = size.width - 5, lineY: CGFloat = 9
            var measure = Path()
            for x in [left, right] { measure.addRect(CGRect(x: x, y: 5, width: 1, height: size.height - 10)) }
            measure.addRect(CGRect(x: left, y: lineY - 0.5, width: right - left, height: 1))
            canvas.fill(measure, with: .color(SprintInk.chalk))
            for (x, edge) in [(left, HorizontalEdge.leading), (right - 4, .trailing)] {
                canvas.fill(SprintArrowHead(pointsTo: edge).path(in: CGRect(x: x, y: lineY - 2.5, width: 5, height: 5)), with: .color(SprintInk.chalk))
            }
            canvas.fill(Path(CGRect(x: right + 1, y: lineY - 0.5, width: end - right - 1, height: 1)), with: .color(SprintInk.redPencil))

            var x = left + 1
            for (epic, share) in [(SprintEpic.offline, 0.42), (.gates, 0.24), (.timetables, 0.34)] {
                let segment = CGRect(x: x, y: 15, width: (right - left - 1) * share, height: size.height - 21)
                canvas.fill(Path(segment.insetBy(dx: 0.5, dy: 0)), with: .color(SprintInk.pencil(for: epic).opacity(0.8)))
                x = segment.maxX
            }
            let overrun = CGRect(x: right + 1, y: 15, width: end - right - 1, height: size.height - 21)
            canvas.stroke(Path(overrun.insetBy(dx: 0.5, dy: 0.5)), with: .color(SprintInk.redPencil), lineWidth: 1)
        }
    }
}

#Preview {
    SprintThumbnail().frame(width: 44, height: 30).padding()
}
