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
}

nonisolated enum MarkedPixels {
    /// No other row comes near this color, also when a drag picture is half see-through.
    static let color = Color(red: 1, green: 0, blue: 1)

    static func isMarked(red: UInt8, green: UInt8, blue: UInt8) -> Bool {
        Int(min(red, blue)) - Int(green) > 60
    }

    /// Reads a picture of 32 bit BGRA pixels, looking at every `step`th column for the mark.
    static func read(_ pixels: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int, step: Int = 8) -> PictureContent {
        var marked: [PixelRange] = [], start: Int?
        var fingerprint: UInt64 = 0xcbf2_9ce4_8422_2325
        for y in 0..<height {
            let row = y * bytesPerRow
            var hits = 0
            for x in stride(from: 0, to: width, by: step) {
                let pixel = row + x * 4
                if isMarked(red: pixels[pixel + 2], green: pixels[pixel + 1], blue: pixels[pixel]) { hits += 1 }
            }
            // One pixel can be a letter's edge or a cursor. Three across are a row.
            if hits >= 3 { start = start ?? y } else if let top = start { marked.append(PixelRange(top: top, bottom: y - 1)); start = nil }
            for offset in stride(from: 0, to: width * 4 - 7, by: 8) {
                let two = pixels.loadUnaligned(fromByteOffset: row + offset, as: UInt64.self)
                fingerprint = (fingerprint ^ two) &* 0x0000_0100_0000_01b3
                fingerprint ^= fingerprint >> 29
            }
        }
        if let top = start { marked.append(PixelRange(top: top, bottom: height - 1)) }
        return PictureContent(marked: marked, fingerprint: fingerprint)
    }
}
