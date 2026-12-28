import SwiftUI

/// The page in small, for the sidebar: a day of light with its cards on it, beside the ideas.
struct TripThumbnail: View {
    var body: some View {
        Canvas { canvas, size in
            let day = CGRect(x: 0, y: 0, width: size.width - 12, height: size.height)
            let hours = [6.75, 8, 11, 15, 18.5, 20, 21.5].map { TripLight.sky(at: TripTime(minutes: Int($0 * 60))).color }
            canvas.fill(Path(day), with: .linearGradient(Gradient(colors: hours), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            canvas.fill(Path(CGRect(x: day.maxX, y: 0, width: 12, height: size.height)), with: .color(TripInk.panel.color))
            for y in [4.0, 12, 20] {
                canvas.fill(Path(roundedRect: CGRect(x: 8, y: y, width: 20, height: 6), cornerRadius: 2), with: .color(TripInk.night.color.opacity(TripInk.nightOverSky)))
                canvas.fill(Path(roundedRect: CGRect(x: day.maxX + 2, y: y, width: 8, height: 6), cornerRadius: 2), with: .color(TripInk.cardUnderPointer.color))
            }
        }
        .clipShape(.rect(cornerRadius: 4))
    }
}

#Preview {
    TripThumbnail().frame(width: 44, height: 30).padding().preferredColorScheme(.dark)
}
