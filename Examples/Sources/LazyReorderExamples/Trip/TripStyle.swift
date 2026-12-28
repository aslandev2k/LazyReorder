import SwiftUI

/// Every distance of the page. What belongs together is nearer than what does not, by at least double.
nonisolated enum TripSpace {
    /// Between a title and the line below it.
    static let line: CGFloat = 4
    /// Between controls that stand side by side, and in them.
    static let control: CGFloat = 8
    /// Between two cards, and between the parts of one.
    static let part: CGFloat = 12
    /// In a card, on all four sides.
    static let inset: CGFloat = 16
    /// Between a group and what stands before it. The margin of a narrow page.
    static let group: CGFloat = 24
    /// Between two areas of the page, and its margin.
    static let area: CGFloat = 32
}

/// Every size of type: Baskerville for the names of the trip and its parts, Avenir Next for all that is read. Its lines
/// are 1.37 of its size apart, so text that wraps needs no more, and its figures are all of one width.
enum TripType {
    static let pageTitle = name(32, .bold)
    static let section = name(20, .semibold)
    /// The one time that counts now: where the held entry would start.
    static let time = text(20, .semibold)
    static let cardTitle = text(15, .semibold)
    static let cardTime = text(15)
    static let body = text(13)
    static let mark = text(12, .semibold)

    /// How high a line of a size is. The sky behind a day has to know the height of each card.
    nonisolated static let cardTitleHeight: CGFloat = 21
    nonisolated static let bodyHeight: CGFloat = 18

    private static func name(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        NSFont(name: "Baskerville", size: size) == nil ? .system(size: size, weight: weight, design: .serif) : .custom("Baskerville", fixedSize: size).weight(weight)
    }

    private static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        NSFont(name: "Avenir Next", size: size) == nil ? .system(size: size, weight: weight) : .custom("Avenir Next", fixedSize: size).weight(weight)
    }
}

nonisolated enum TripCorner {
    static let card: CGFloat = 12
    static let control: CGFloat = 8
}

nonisolated enum TripControl {
    static let height: CGFloat = 32
}

/// The colors of the page beside the sky. Light means yes on it: what is held is lit where it may land, the place it would
/// land at is a ray of light, and a day that can't take it lies in the dark.
nonisolated enum TripInk {
    /// Bottle green, as a garden at night.
    static let ground = TripColor(0x10211F)
    static let panel = TripColor(0x162B28)
    static let card = TripColor(0x23403B)
    static let cardUnderPointer = TripColor(0x2E5049)
    /// The first and the second color of text.
    static let text = TripColor(0xF5EEE1)
    static let quietText = TripColor(0xD6CEC4)
    /// Text that needs the person now: a refusal, a visit in the rain.
    static let attention = TripColor(0xFFB4A0)
    /// The light of a lamp: where the held entry lands, and what is selected.
    static let lamp = TripColor(0xFFC978)
    /// The held card, and what is written on it and on the lamp's light.
    static let litCard = TripColor(0xFBEFD9)
    static let textOnLight = TripColor(0x1B2A28)
    static let quietTextOnLight = TripColor(0x55615C)
    /// Lies over the sky under each card, and over a day that can't take the held entry.
    static let night = TripColor(0x0C1626)
    static let nightOverSky = 0.6
    static let nightOverSkyUnderPointer = 0.45
    static let glaze = TripColor(0xA9C8E4)
}

extension EnvironmentValues {
    /// Left and right of all that is read: less on a narrow page.
    @Entry var tripMargin = TripSpace.area
}
