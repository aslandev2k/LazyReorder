import SwiftUI

/// The page in small, for the sidebar: the board with its lines of flaps, and a yellow gate beside it.
struct SupportThumbnail: View {
    var body: some View {
        HStack(spacing: 0) {
            Canvas { canvas, size in
                for row in 0..<5 {
                    let y = 3.5 + CGFloat(row) * 5
                    let isUrgent = row == 1
                    canvas.fill(Path(CGRect(x: 3, y: y, width: 5, height: 3)), with: .color(SupportPaint.amber.color.opacity(isUrgent ? 1 : 0.6)))
                    for (place, width) in [CGFloat(4), 6, [3, 5, 2, 4, 3][row]].enumerated() {
                        let x = 9.5 + [CGFloat(0), 5, 12][place]
                        canvas.fill(Path(CGRect(x: x, y: y, width: width, height: 3)), with: .color(SupportPaint.warmWhite.color.opacity(place == 1 ? 0.9 : 0.45)))
                    }
                }
            }
            .frame(width: 27)
            .background(SupportPaint.graphite.color)
            SupportGateDigit(number: 1, height: 26)
                .foregroundStyle(SupportPaint.ink.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(SupportPaint.signal.color)
        }
        .clipShape(.rect(cornerRadius: 2))
    }
}

#Preview {
    SupportThumbnail().frame(width: 44, height: 30).padding().preferredColorScheme(.dark)
}
