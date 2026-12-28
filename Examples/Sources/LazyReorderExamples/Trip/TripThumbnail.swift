import SwiftUI

/// The page in small, for the sidebar: a day of light with its tickets on it, beside a wall of tiles.
struct TripThumbnail: View {
    var body: some View {
        Canvas { canvas, size in
            let day = CGRect(x: 0, y: 0, width: size.width - 9, height: size.height)
            let hours = [6.75, 8, 11, 15, 18.5, 20, 21.5].map { TripLight.sky(at: TripTime(minutes: Int($0 * 60))).color }
            canvas.fill(Path(day), with: .linearGradient(Gradient(colors: hours), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            for (y, height, stock) in [(3.0, 5.0, TripInk.tram), (11, 9, TripInk.facade), (23, 4, TripInk.paper)] {
                canvas.fill(Path(CGRect(x: 10, y: y, width: day.width - 15, height: height)), with: .color(stock.color))
                canvas.fill(Path(CGRect(x: 3, y: y, width: 4, height: 1.5)), with: .color(TripInk.paper.color))
            }
            for y in stride(from: 0, to: size.height, by: 7.5) {
                let tile = CGRect(x: size.width - 8, y: y, width: 8, height: 7.5)
                canvas.fill(Path(tile), with: .color(TripInk.glaze.color))
                canvas.fill(TripTilePattern.star.paint(on: tile), with: .color(TripInk.cobalt.color))
            }
        }
        .clipShape(.rect(cornerRadius: 3))
    }
}

#Preview {
    TripThumbnail().frame(width: 44, height: 30).padding().preferredColorScheme(.dark)
}
