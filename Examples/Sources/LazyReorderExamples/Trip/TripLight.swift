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
    private struct Hour {
        let time: TripTime
        /// Deep, so that the times are read on it.
        let sky: TripColor
        /// The same hour where the light comes from.
        let glow: TripColor
    }

    private static let hours = [
        Hour(time: TripTime(5, 30), sky: TripColor(0x1D1A40), glow: TripColor(0x2E2A5E)),
        Hour(time: TripTime(6, 30), sky: TripColor(0x4A2D5E), glow: TripColor(0xA05C82)),
        Hour(time: TripTime(7, 15), sky: TripColor(0x7E3A56), glow: TripColor(0xE08A78)),
        Hour(time: TripTime(8, 15), sky: TripColor(0x84432F), glow: TripColor(0xF0A86C)),
        Hour(time: TripTime(9), sky: TripColor(0x5A4A5C), glow: TripColor(0xCDB4A8)),
        Hour(time: TripTime(9, 45), sky: TripColor(0x35566F), glow: TripColor(0x9CC4D4)),
        Hour(time: TripTime(11), sky: TripColor(0x1F5880), glow: TripColor(0x5FB0DC)),
        Hour(time: TripTime(13, 30), sky: TripColor(0x17558C), glow: TripColor(0x4FA8E6)),
        Hour(time: TripTime(15, 30), sky: TripColor(0x245A80), glow: TripColor(0x78BCD8)),
        Hour(time: TripTime(17), sky: TripColor(0x5C5540), glow: TripColor(0xD4B47A)),
        Hour(time: TripTime(18, 15), sky: TripColor(0x7A4A1C), glow: TripColor(0xECB058)),
        Hour(time: TripTime(19, 30), sky: TripColor(0x8A3C22), glow: TripColor(0xF08C4C)),
        Hour(time: TripTime(20, 20), sky: TripColor(0x7C2E4A), glow: TripColor(0xD86478)),
        Hour(time: TripTime(21, 15), sky: TripColor(0x452760), glow: TripColor(0x8A4E9C)),
        Hour(time: TripTime(22, 15), sky: TripColor(0x241D4C), glow: TripColor(0x40346E)),
        Hour(time: TripTime(23, 30), sky: TripColor(0x171438), glow: TripColor(0x241F4E)),
    ]
    private static let rainySky = TripColor(0x2E3A42)
    private static let rainyGlow = TripColor(0x5C6B74)

    static func sky(at time: TripTime, isRaining: Bool = false) -> TripColor {
        let clear = clearColor(at: time, \.sky)
        return isRaining ? clear.mixed(with: rainySky, share: 0.75) : clear
    }

    static func glow(at time: TripTime, isRaining: Bool = false) -> TripColor {
        let clear = clearColor(at: time, \.glow)
        return isRaining ? clear.mixed(with: rainyGlow, share: 0.85) : clear
    }

    /// Goes through the hours as one curve, not in straight pieces: a corner in it would be seen as an edge in the sky.
    private static func clearColor(at time: TripTime, _ color: KeyPath<Hour, TripColor>) -> TripColor {
        guard let next = hours.firstIndex(where: { $0.time > time }) else { return hours[hours.count - 1][keyPath: color] }
        guard next > 0 else { return hours[0][keyPath: color] }
        func part(_ part: KeyPath<TripColor, Double>) -> Double {
            func value(_ index: Int) -> Double { hours[index][keyPath: color][keyPath: part] }
            /// How fast it changes at an hour, by the hours around it.
            func slope(_ index: Int) -> Double {
                let from = max(index - 1, 0), to = min(index + 1, hours.count - 1)
                return (value(to) - value(from)) / Double(hours[to].time - hours[from].time)
            }
            let length = Double(hours[next].time - hours[next - 1].time), t = Double(time - hours[next - 1].time) / length
            let square = t * t, cube = square * t
            let curve = value(next - 1) * (2 * cube - 3 * square + 1) + value(next) * (3 * square - 2 * cube)
                + length * (slope(next - 1) * (cube - 2 * square + t) + slope(next) * (cube - square))
            return min(max(curve, 0), 1)
        }
        return TripColor(red: part(\.red), green: part(\.green), blue: part(\.blue))
    }
}
