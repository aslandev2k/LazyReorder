import AppKit
import SwiftUI

/// Large letters as a shape, so that they can be filled in part, drawn as a contour and struck through. They start at
/// the very edge of their first stroke, which `Text` does not, and so stand flush with the small type below them.
nonisolated struct KanbanLettering: Shape {
    private static let fontName = "HelveticaNeue-Bold"
    /// Letters this large look loose with their own spacing.
    private static let tracking: CGFloat = -0.045

    private let outline: Path
    let size: CGSize

    /// - Parameter fontSize: as of a font. The shape is as high as a capital letter.
    init(_ text: String, fontSize: CGFloat) {
        let font = CTFontCreateWithName(Self.fontName as CFString, fontSize, nil)
        let characters = Array(text.utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        CTFontGetGlyphsForCharacters(font, characters, &glyphs, characters.count)
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)

        let height = CTFontGetCapHeight(font)
        let letters = CGMutablePath()
        var x: CGFloat = 0
        for (glyph, advance) in zip(glyphs, advances) {
            // A font counts upwards from its baseline, a view downwards from its top.
            var place = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x, ty: height)
            if let letter = CTFontCreatePathForGlyph(font, glyph, &place) { letters.addPath(letter) }
            x += advance.width + fontSize * Self.tracking
        }
        let bounds = letters.boundingBoxOfPath
        outline = Path(letters).offsetBy(dx: bounds.isNull ? 0 : -bounds.minX, dy: 0)
        size = CGSize(width: bounds.isNull ? 0 : bounds.width, height: height)
    }

    static func capHeight(ofSize fontSize: CGFloat) -> CGFloat {
        CTFontGetCapHeight(CTFontCreateWithName(fontName as CFString, fontSize, nil))
    }

    func path(in rect: CGRect) -> Path { outline.offsetBy(dx: rect.minX, dy: rect.minY) }
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { size }
}
