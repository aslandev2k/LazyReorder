import SwiftUI

/// Rows of pixels, from the first to the last, counted from the top of the picture. In a picture of a horizontal list
/// they are columns, counted from its left.
nonisolated struct PixelRange: Codable, Equatable, Sendable {
    let top: Int
    let bottom: Int
    var height: Int { bottom - top + 1 }
}

/// What the recorder reads out of one picture. The picture itself is never kept.
nonisolated struct FrameContent: Equatable, Sendable {
    /// Where the marked item is. Empty: not in the picture. Two: in it twice.
    let marked: [PixelRange]
    /// Equal for two pictures that look the same.
    let fingerprint: UInt64
}

nonisolated enum MarkedPixels {
    struct RGB: Equatable, Sendable {
        let red: Double
        let green: Double
        let blue: Double
    }

    /// The color of the item that is looked for. No other row comes near either, also when a drag picture is
    /// half see-through.
    enum Mark: CaseIterable, Sendable {
        case fuchsia, green

        var rgb: RGB { self == .fuchsia ? RGB(red: 1, green: 0, blue: 1) : RGB(red: 0, green: 1, blue: 0) }
        var color: Color { Color(red: rgb.red, green: rgb.green, blue: rgb.blue) }

        /// The one that the band of a pulse in this color is not taken for: it touches the item, and pink or purple
        /// beside fuchsia would make it higher.
        static func apart(from accent: RGB) -> Mark { min(accent.red, accent.blue) - accent.green > 0.08 ? .green : .fuchsia }

        /// As the user's accent color is now.
        static var apartFromAccent: Mark {
            guard let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) else { return .fuchsia }
            return apart(from: RGB(red: accent.redComponent, green: accent.greenComponent, blue: accent.blueComponent))
        }
    }

    static func isMarked(red: UInt8, green: UInt8, blue: UInt8, as mark: Mark = .fuchsia) -> Bool {
        switch mark {
        case .fuchsia: Int(min(red, blue)) - Int(green) > 60
        case .green: Int(green) - Int(max(red, blue)) > 60
        }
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
    static func read(_ pixels: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int, step: Int = 8, mark: Mark = .fuchsia) -> FrameContent {
        var marked: [PixelRange] = [], start: Int?, sum: UInt64 = 0xcbf2_9ce4_8422_2325
        for y in 0..<height {
            let row = y * bytesPerRow
            var hits = 0
            for x in stride(from: 0, to: width, by: step) {
                let pixel = row + x * 4
                if isMarked(red: pixels[pixel + 2], green: pixels[pixel + 1], blue: pixels[pixel], as: mark) { hits += 1 }
            }
            // One pixel can be a letter's edge or a cursor. Three across are a row.
            if hits >= 3 { start = start ?? y } else if let top = start { marked.append(PixelRange(top: top, bottom: y - 1)); start = nil }
            for offset in stride(from: 0, to: width * 4 - 7, by: 8) {
                sum = (sum ^ pixels.loadUnaligned(fromByteOffset: row + offset, as: UInt64.self)) &* 0x0000_0100_0000_01b3
                sum ^= sum >> 29
            }
        }
        if let top = start { marked.append(PixelRange(top: top, bottom: height - 1)) }
        return FrameContent(marked: marked, fingerprint: sum)
    }

    /// As `read`, for a horizontal list: the picture is turned, columns in place of rows, and read as one of a vertical
    /// list. So the mark is looked for in every `step`th row, and a `PixelRange` goes from left to right.
    static func readColumns(_ pixels: UnsafeRawBufferPointer, width: Int, height: Int, bytesPerRow: Int, mark: Mark = .fuchsia) -> FrameContent {
        var turned = [UInt32](repeating: 0, count: width * height)
        for y in 0..<height {
            let row = y * bytesPerRow
            for x in 0..<width { turned[x * height + y] = pixels.loadUnaligned(fromByteOffset: row + x * 4, as: UInt32.self) }
        }
        return turned.withUnsafeBytes { read($0, width: height, height: width, bytesPerRow: height * 4, mark: mark) }
    }
}
