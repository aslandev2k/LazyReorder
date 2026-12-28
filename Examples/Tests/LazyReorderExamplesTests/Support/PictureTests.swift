import SwiftUI
import Testing

/// Each thing a page may paint with, at a place of its own, 100 points wide.
private struct Paints: View {
    var body: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)], startPoint: .top, endPoint: .bottom)
                .frame(width: 100)
            Canvas { canvas, size in
                canvas.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: size.height / 2)), with: .color(Color(red: 0, green: 1, blue: 0)))
            }
            .frame(width: 100)
            Color(red: 1, green: 1, blue: 1)
                .frame(width: 50, height: 50)
                .shadow(color: .black, radius: 0, x: 20, y: 20)
                .frame(width: 100)
            ZStack {
                Color(red: 1, green: 1, blue: 0)
                Color(red: 0, green: 1, blue: 1).blendMode(.multiply)
            }
            .compositingGroup()
            .frame(width: 100)
            Color.black.frame(width: 50, height: 50).blur(radius: 8).frame(width: 100)
            Text("Aa 10").font(.custom("Didot", size: 30)).frame(width: 100)
            Text("Aa 10").font(.system(size: 30)).frame(width: 100)
        }
        .frame(width: 700, height: 100)
        .background(Color(red: 1, green: 1, blue: 1))
        .foregroundStyle(.black)
    }
}

extension HiddenWindowPageTests {
    struct PictureTests {
        @Test func aPictureShowsWhatAPagePaintsWith() async throws {
            let page = try await HiddenPageWindow(Paints(), size: CGSize(width: 700, height: 100))
            defer { page.close() }
            let picture = try await page.stillPicture()
            try await page.writePicture(named: "paints")

            let top = picture.color(at: CGPoint(x: 50, y: 5)), bottom = picture.color(at: CGPoint(x: 50, y: 95))
            #expect(top.red > 0.8 && top.blue < 0.2 && bottom.blue > 0.8 && bottom.red < 0.2, "a gradient, the right way up")
            let canvas = picture.color(at: CGPoint(x: 150, y: 20))
            #expect(canvas.green > 0.8 && canvas.red < 0.2, "a Canvas")
            let shadow = picture.color(at: CGPoint(x: 260, y: 85))
            #expect(shadow.red < 0.1 && shadow.green < 0.1, "a shadow: \(shadow)")
            let multiplied = picture.color(at: CGPoint(x: 350, y: 50))
            #expect(multiplied.green > 0.8 && multiplied.red < 0.2 && multiplied.blue < 0.2, "a blend mode: \(multiplied)")
            // Right at the edge of the box a blur is half gray.
            let edge = picture.color(at: CGPoint(x: 425, y: 50))
            #expect(edge.red > 0.2 && edge.red < 0.8, "a blur: \(edge)")
            func ink(_ x: CGFloat) -> [Bool] {
                stride(from: 0.0, to: 100, by: 0.5).flatMap { dx in
                    stride(from: 20.0, to: 80, by: 0.5).map { y in picture.color(at: CGPoint(x: x + dx, y: y)).red < 0.5 }
                }
            }
            let didot = ink(500), system = ink(600)
            #expect(didot.contains(true) && didot != system, "a font of its own")
        }
    }
}
