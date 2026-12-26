import SwiftUI

/// Rows of pixels, from the first to the last, counted from the top of the picture.
nonisolated struct PixelRange: Codable, Equatable, Sendable {
    let top: Int
    let bottom: Int
    var height: Int { bottom - top + 1 }
}

/// What the recorder reads out of one picture. The picture itself is never kept.
nonisolated struct PictureContent: Equatable, Sendable {
    /// Where the marked item is. Empty: not in the picture. Two: in it twice.
    let marked: [PixelRange]
    /// Equal for two pictures that look the same.
    let fingerprint: UInt64
    /// The same for the columns a ripple does not reach. Every row runs through them, so an item that
    /// still moves is seen there. Without a ripple: the whole picture.
    let beside: UInt64

    init(marked: [PixelRange], fingerprint: UInt64, beside: UInt64? = nil) {
        self.marked = marked
        self.fingerprint = fingerprint
        self.beside = beside ?? fingerprint
    }
}

nonisolated enum MarkedPixels {
    /// No other row comes near this color, also when a drag picture is half see-through.
    static let color = Color(red: 1, green: 0, blue: 1)

    static func isMarked(red: UInt8, green: UInt8, blue: UInt8) -> Bool {
        Int(min(red, blue)) - Int(green) > 60
    }

    /// The smallest part, in pixels, that holds every difference between two pictures of the same size.
    static func difference(_ one: UnsafeRawBufferPointer, _ two: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int) -> CGRect? {
        var box: CGRect?
        for y in 0..<height {
            for x in 0..<width where one.loadUnaligned(fromByteOffset: y * bytesPerRow + x * 4, as: UInt32.self) != two.loadUnaligned(fromByteOffset: y * bytesPerRow + x * 4, as: UInt32.self) {
                let pixel = CGRect(x: x, y: y, width: 1, height: 1)
                box = box?.union(pixel) ?? pixel
            }
        }
        return box
    }

    /// Reads a picture of 32 bit BGRA pixels, looking at every `step`th column for the mark.
    /// - Parameter ripple: the columns from the left a ripple can reach.
    static func read(_ pixels: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int, step: Int = 8, ripple: Int = 0) -> PictureContent {
        var marked: [PixelRange] = [], start: Int?
        let seed: UInt64 = 0xcbf2_9ce4_8422_2325
        // Two parts of every row of pixels, so that no pixel is read twice.
        var under = seed, beside = seed
        let edge = min(max(0, ripple), width) / 2 * 8
        func add(_ two: UInt64, to sum: inout UInt64) {
            sum = (sum ^ two) &* 0x0000_0100_0000_01b3
            sum ^= sum >> 29
        }
        for y in 0..<height {
            let row = y * bytesPerRow
            var hits = 0
            for x in stride(from: 0, to: width, by: step) {
                let pixel = row + x * 4
                if isMarked(red: pixels[pixel + 2], green: pixels[pixel + 1], blue: pixels[pixel]) { hits += 1 }
            }
            // One pixel can be a letter's edge or a cursor. Three across are a row.
            if hits >= 3 { start = start ?? y } else if let top = start { marked.append(PixelRange(top: top, bottom: y - 1)); start = nil }
            for offset in stride(from: 0, to: min(edge, width * 4 - 7), by: 8) {
                add(pixels.loadUnaligned(fromByteOffset: row + offset, as: UInt64.self), to: &under)
            }
            for offset in stride(from: edge, to: width * 4 - 7, by: 8) {
                add(pixels.loadUnaligned(fromByteOffset: row + offset, as: UInt64.self), to: &beside)
            }
        }
        if let top = start { marked.append(PixelRange(top: top, bottom: height - 1)) }
        var whole = beside
        if edge > 0 { add(under, to: &whole) }
        return PictureContent(marked: marked, fingerprint: whole, beside: beside)
    }
}
