import Foundation
import Testing
@testable import LazyReorderDemo

struct MarkedPixelsTests {
    /// A gray picture of 32 by 6 pixels with some rows in the mark's color.
    private func read(rows: Set<Int>, columns: Int = 32, tint: UInt8 = 255, extra: Int = 0) -> FrameContent {
        let width = 32, height = 6, bytesPerRow = width * 4 + extra
        var pixels = [UInt8](repeating: 90, count: bytesPerRow * height)
        for y in rows { for x in 0..<columns {
            let at = y * bytesPerRow + x * 4
            pixels[at] = tint; pixels[at + 1] = 0; pixels[at + 2] = tint
        } }
        return pixels.withUnsafeBytes { MarkedPixels.read($0, width: width, height: height, bytesPerRow: bytesPerRow) }
    }

    @Test func findsTheItemOnceTwiceOrNotAtAll() {
        #expect(read(rows: [1, 2, 3]).marked == content([1...3]).marked)
        #expect(read(rows: [0, 1, 4, 5]).marked == content([0...1, 4...5]).marked)
        #expect(read(rows: []).marked.isEmpty)
    }

    @Test func seesAPaleDragPictureButNotAFewPixels() {
        #expect(read(rows: [2], tint: 110).marked.count == 1)
        #expect(read(rows: [2], tint: 50).marked.isEmpty)
        #expect(read(rows: [2], columns: 8).marked.isEmpty)
    }

    @Test func fingerprintTellsPicturesApartAndIgnoresPadding() {
        #expect(read(rows: [1]).fingerprint == read(rows: [1]).fingerprint)
        #expect(read(rows: [1]).fingerprint != read(rows: [2]).fingerprint)
        #expect(read(rows: [1], columns: 1).fingerprint != read(rows: []).fingerprint)
        #expect(read(rows: [1], extra: 64) == read(rows: [1]))
    }

    /// A horizontal list is read by its columns: where the mark is from the left, each one once.
    @Test func findsTheItemOfAHorizontalListFromTheLeft() {
        let width = 12, height = 32, bytesPerRow = width * 4 + 8
        var pixels = [UInt8](repeating: 90, count: bytesPerRow * height)
        for y in 0..<height { for x in [2, 3, 4, 9] {
            let at = y * bytesPerRow + x * 4
            pixels[at] = 255; pixels[at + 1] = 0; pixels[at + 2] = 255
        } }
        let read = { (pixels: [UInt8]) in pixels.withUnsafeBytes { MarkedPixels.readColumns($0, width: width, height: height, bytesPerRow: bytesPerRow) } }
        #expect(read(pixels).marked == content([2...4, 9...9]).marked)
        var other = pixels
        other[6 * 4] = 1
        #expect(read(other).fingerprint != read(pixels).fingerprint)
    }

    @Test func findsThePartThatChanges() {
        let one = [UInt8](repeating: 9, count: 32 * 4 * 8)
        var two = one
        two[3 * 32 * 4 + 5 * 4] = 1
        two[6 * 32 * 4 + 20 * 4 + 2] = 1
        func box(_ other: [UInt8]) -> CGRect? {
            one.withUnsafeBytes { a in other.withUnsafeBytes { MarkedPixels.difference(a, $0, width: 32, height: 8, bytesPerRow: 32 * 4) } }
        }
        #expect(box(one) == nil && box(two) == CGRect(x: 5, y: 3, width: 16, height: 4))
    }

    @Test(arguments: 0..<24, MarkedPixels.Mark.allCases) func noOtherRowLooksMarked(hue: Int, mark: MarkedPixels.Mark) {
        // The rows' color over black and over white, as DemoRow mixes it.
        let color = Self.rgb(hue: Double(hue) / 24, saturation: 0.5, brightness: 0.5)
        for ground in [0.0, 1.0] {
            let mixed = color.map { UInt8((($0 * 0.35 + ground * 0.65) * 255).rounded()) }
            #expect(!MarkedPixels.isMarked(red: mixed[0], green: mixed[1], blue: mixed[2], as: mark))
        }
    }

    private static func rgb(hue: Double, saturation: Double, brightness: Double) -> [Double] {
        [5.0, 3.0, 1.0].map { n in
            let k = (n + hue * 6).truncatingRemainder(dividingBy: 6)
            return brightness * (1 - saturation * max(0, min(k, 4 - k, 1)))
        }
    }
}
