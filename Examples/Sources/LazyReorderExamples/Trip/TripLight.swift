import SwiftUI

/// A color as numbers, so that two can be mixed and their contrast be tested.
nonisolated struct TripColor: Hashable, Sendable {
    let red, green, blue: Double

    init(red: Double, green: Double, blue: Double) { (self.red, self.green, self.blue) = (red, green, blue) }

    /// As it is written in a drawing program: `0x0B2A23`.
    init(_ hex: Int) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    var color: Color { Color(red: red, green: green, blue: blue) }

    func mixed(with other: Self, share: Double) -> Self {
        Self(red: red + (other.red - red) * share, green: green + (other.green - green) * share, blue: blue + (other.blue - blue) * share)
    }

    /// As the rules for readable text count it: from 1, the same, to 21, black on white.
    func contrast(with other: Self) -> Double {
        let lights = [luminance, other.luminance].sorted()
        return (lights[1] + 0.05) / (lights[0] + 0.05)
    }

    private var luminance: Double {
        func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// The light over Lisbon in the middle of April, by the time of the day: the ground of each day is painted with it.
nonisolated enum TripLight {
    static let sunrise = TripTime(7, 2)
    static let sunset = TripTime(20, 8)

    /// Dimmed, so that white is read on each of them.
    private static let hours: [(time: TripTime, sky: TripColor)] = [
        (TripTime(5, 30), TripColor(0x231C48)),
        (TripTime(6, 30), TripColor(0x6A3A66)),
        (TripTime(7, 15), TripColor(0xA8505A)),
        (TripTime(8, 15), TripColor(0x9A584E)),
        (TripTime(9, 30), TripColor(0x446D8A)),
        (TripTime(11), TripColor(0x236E9F)),
        (TripTime(13, 30), TripColor(0x1A6CAE)),
        (TripTime(15, 30), TripColor(0x2F6D92)),
        (TripTime(17), TripColor(0x6F694A)),
        (TripTime(18, 15), TripColor(0x905F16)),
        (TripTime(19, 30), TripColor(0xA54E22)),
        (TripTime(20, 20), TripColor(0x943C56)),
        (TripTime(21, 15), TripColor(0x532E72)),
        (TripTime(22, 15), TripColor(0x2B2158)),
        (TripTime(23, 30), TripColor(0x191541)),
    ]
    private static let rain = TripColor(0x3E4C52)

    static func sky(at time: TripTime, isRaining: Bool = false) -> TripColor {
        let clear = clearSky(at: time)
        return isRaining ? clear.mixed(with: rain, share: 0.72) : clear
    }

    private static func clearSky(at time: TripTime) -> TripColor {
        guard let next = hours.firstIndex(where: { $0.time > time }) else { return hours[hours.count - 1].sky }
        guard next > 0 else { return hours[0].sky }
        let from = hours[next - 1], to = hours[next]
        return from.sky.mixed(with: to.sky, share: Double(time - from.time) / Double(to.time - from.time))
    }

    /// How high the sun stands: 0 while it is down, 1 at its highest.
    /// - Parameter minutes: since midnight, with parts of a minute, so that its line is drawn without steps.
    static func sunHeight(atMinutes minutes: Double) -> Double {
        let sinceSunrise = minutes - Double(sunrise.minutes), daylight = Double(sunset - sunrise)
        guard sinceSunrise > 0, sinceSunrise < daylight else { return 0 }
        return sin(.pi * sinceSunrise / daylight)
    }
}

/// The inks and papers of the page.
enum TripInk {
    /// The ground: bottle green.
    static let ground = TripColor(0x0D3329)
    /// Darker, for headings and the side with the ideas.
    static let deep = TripColor(0x08231C)
    static let line = TripColor(0x2F5A4C)
    /// What is written on green.
    static let paper = TripColor(0xF3EFE2)
    static let quiet = TripColor(0x9DBAAD)
    /// Tram yellow and facade pink.
    static let tram = TripColor(0xF6C83B)
    static let facade = TripColor(0xF2B2A2)
    /// The red of the roofs, kept for what is refused.
    static let roof = TripColor(0xB5301E)
    static let leaf = TripColor(0xB9D2AC)
    static let cobalt = TripColor(0x2456A0)
    static let glaze = TripColor(0xDCE6E4)

    /// The stock a ticket is printed on.
    static func stock(of entry: TripEntry) -> TripColor {
        if entry.isBooked { return deep }
        return switch entry.kind {
        case .travel, .indoors: paper
        case .sight: facade
        case .food: tram
        case .outdoors: leaf
        }
    }
}

/// Didot for what the light says: names of places and days, and times. Avenir Next for all that is read.
enum TripType {
    private static let hasDidot = NSFont(name: "Didot", size: 12) != nil
    private static let hasAvenir = NSFont(name: "AvenirNext-Medium", size: 12) != nil

    static func light(_ size: CGFloat) -> Font {
        hasDidot ? .custom("Didot", fixedSize: size) : .system(size: size, design: .serif)
    }

    static func text(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        hasAvenir ? .custom("Avenir Next", fixedSize: size).weight(weight) : .system(size: size, weight: weight)
    }
}
