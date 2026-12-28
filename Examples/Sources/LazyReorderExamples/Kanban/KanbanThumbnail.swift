import SwiftUI

/// The page in small, for the sidebar: three columns, each filled a little more, with their cards. It is one drawing,
/// with all places as shares of it.
struct KanbanThumbnail: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(KanbanColor.ground))
            for (column, level) in [0, 0.5, 1.0].enumerated() {
                let x = 0.07 + 0.3 * Double(column)
                func draw(_ y: Double, _ height: Double, inset: Double = 0, corner: Double = 0, _ color: Color) {
                    let place = CGRect(
                        x: (x + inset) * size.width, y: y * size.height, width: (0.26 - 2 * inset) * size.width, height: height * size.height
                    )
                    context.fill(Path(roundedRect: place, cornerRadius: corner), with: .color(color))
                }
                draw(0.1, 0.8, KanbanColor.vessel)
                draw(0.9 - 0.8 * level, 0.8 * level, KanbanColor.fill[0])
                for card in 0...column {
                    draw(0.17 + 0.24 * Double(card), 0.17, inset: 0.04, corner: 1, column == 2 && card == 0 ? KanbanColor.ember : KanbanColor.bone.opacity(0.85))
                }
            }
        }
        .clipShape(.rect(cornerRadius: 5, style: .continuous))
    }
}

#Preview {
    KanbanThumbnail().frame(width: 44, height: 30).padding().preferredColorScheme(.dark)
}
