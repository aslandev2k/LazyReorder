import CoreText
import SwiftUI

/// Draws the letters of one size, each in the middle of its flap.
struct SupportFlapLetters {
    private let font: CTFont
    private let capHeight: CGFloat

    init(size: CGFloat) {
        font = CTFontCreateWithName("AvenirNextCondensed-DemiBold" as CFString, size, nil)
        capHeight = CTFontGetCapHeight(font)
    }

    private func glyph(of letter: Character) -> (glyph: CGGlyph, width: CGFloat) {
        let units = Array(String(letter).precomposedStringWithCanonicalMapping.utf16.prefix(1))
        var glyph = CGGlyph(0), advance = CGSize.zero
        CTFontGetGlyphsForCharacters(font, units, &glyph, 1)
        CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &advance, 1)
        return (glyph, advance.width)
    }

    /// A letter that is wider than its flap, such as W, is set narrower.
    func draw(_ letter: Character, in box: CGRect, of context: CGContext) {
        guard letter != " " else { return }
        var (glyph, width) = glyph(of: letter)
        let share = min(1, (box.width - 0.5) / width)
        width *= share
        context.saveGState()
        context.translateBy(x: box.midX - width / 2, y: box.midY + capHeight / 2)
        context.scaleBy(x: share, y: -1)
        context.textMatrix = .identity
        var origin = CGPoint.zero
        CTFontDrawGlyphs(font, &glyph, &origin, 1, context)
        context.restoreGState()
    }
}
