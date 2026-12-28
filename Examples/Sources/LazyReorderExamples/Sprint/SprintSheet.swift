import SwiftUI

/// Where the parts of the page stand, in whole squares of the grid.
struct SprintLayout {
    let pageSize: CGSize
    let sprintList: CGRect
    let backlogList: CGRect
    let titleBlock: CGRect

    /// From the edge of the page to the inner frame of the sheet.
    static let margin: CGFloat = 20
    static let headerBottom: CGFloat = 100
    private static let listTop: CGFloat = 130

    init(pageSize: CGSize) {
        self.pageSize = pageSize
        let sprintWidth = ((pageSize.width - 70) * 0.056).rounded(.down) * 10
        sprintList = CGRect(x: 30, y: Self.listTop, width: sprintWidth, height: max(pageSize.height - Self.listTop - 60, 0))
        let backlogX = sprintList.maxX + 20
        backlogList = CGRect(
            x: backlogX, y: Self.listTop, width: max(pageSize.width - backlogX - 30, 0),
            height: max(pageSize.height - Self.listTop - Self.margin - SprintTitleBlock.height, 0)
        )
        titleBlock = CGRect(
            x: backlogX - 10, y: pageSize.height - Self.margin - SprintTitleBlock.height,
            width: max(pageSize.width - Self.margin - backlogX + 10, 0), height: SprintTitleBlock.height
        )
    }

    var dividerX: CGFloat { titleBlock.minX }
    var noteLineY: CGFloat { sprintList.maxY }
}

/// The paper with its frame: a margin with the marks of the fields, 1 to 8 and A to F, and the lines between the parts.
struct SprintSheet: View {
    let layout: SprintLayout

    var body: some View {
        let size = layout.pageSize, margin = SprintLayout.margin
        ZStack(alignment: .topLeading) {
            SprintInk.margin
            SprintGrid(origin: CGPoint(x: margin, y: margin))
                .frame(width: max(size.width - 2 * margin, 0), height: max(size.height - 2 * margin, 0))
                .offset(x: margin, y: margin)
            Canvas { canvas, size in
                drawFrame(in: canvas, size)
                drawFields(in: canvas, size)
            }
        }
        .accessibilityHidden(true)
    }

    private func drawFrame(in canvas: GraphicsContext, _ size: CGSize) {
        let margin = SprintLayout.margin
        let sheet = CGRect(origin: .zero, size: size)
        canvas.stroke(Path(sheet.insetBy(dx: 6.5, dy: 6.5)), with: .color(SprintInk.line.opacity(0.6)), lineWidth: 1)
        canvas.stroke(Path(sheet.insetBy(dx: margin - 1, dy: margin - 1)), with: .color(SprintInk.chalk), lineWidth: 2)
        var lines = Path()
        lines.addRect(CGRect(x: margin, y: SprintLayout.headerBottom, width: size.width - 2 * margin, height: 1))
        lines.addRect(CGRect(x: layout.dividerX, y: SprintLayout.headerBottom, width: 1, height: size.height - margin - SprintLayout.headerBottom))
        lines.addRect(CGRect(x: margin, y: layout.noteLineY, width: layout.dividerX - margin, height: 1))
        canvas.fill(lines, with: .color(SprintInk.line))
    }

    private func drawFields(in canvas: GraphicsContext, _ size: CGSize) {
        func draw(_ mark: String, at point: CGPoint) {
            canvas.draw(Text(mark).font(SprintType.measure(9, .semibold)).foregroundStyle(SprintInk.note), at: point)
        }
        var ticks = Path()
        let columnWidth = size.width / 8, rowHeight = size.height / 6
        for column in 0..<8 {
            let x = (CGFloat(column) * columnWidth).rounded()
            for y in [13, size.height - 12.5] { draw("\(column + 1)", at: CGPoint(x: x + columnWidth / 2, y: y)) }
            if column > 0 { for y in [7, size.height - 20] { ticks.addRect(CGRect(x: x, y: y, width: 1, height: 13)) } }
        }
        for (row, letter) in "ABCDEF".enumerated() {
            let y = (CGFloat(row) * rowHeight).rounded()
            for x in [12.5, size.width - 12.5] { draw(String(letter), at: CGPoint(x: x, y: y + rowHeight / 2)) }
            if row > 0 { for x in [7, size.width - 20] { ticks.addRect(CGRect(x: x, y: y, width: 13, height: 1)) } }
        }
        canvas.fill(ticks, with: .color(SprintInk.line))
    }
}
