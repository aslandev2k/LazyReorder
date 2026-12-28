import SwiftUI

/// The paints of the departures board. Each is there for views and for drawing alike.
struct SupportPaint: Equatable {
    let color: Color
    let cgColor: CGColor

    init(_ hex: UInt32, opacity: Double = 1) {
        let red = Double(hex >> 16 & 0xFF) / 255, green = Double(hex >> 8 & 0xFF) / 255, blue = Double(hex & 0xFF) / 255
        color = Color(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
        cgColor = CGColor(srgbRed: red, green: green, blue: blue, alpha: opacity)
    }

    /// The board: graphite, its flaps a little lighter, letters in warm white.
    static let graphite = Self(0x16181A)
    static let flap = Self(0x24282A)
    static let graphiteAxis = Self(0x0D0E0F, opacity: 0.55)
    static let hoveredFlap = Self(0x30363A)
    static let rail = Self(0x0D0E0F)
    static let warmWhite = Self(0xF4ECDD)
    static let dimWhite = Self(0xA9A498)
    /// Only for time that runs out.
    static let amber = Self(0xFF9E2C)

    /// The gates: the yellow of signs, with black type.
    static let signal = Self(0xFFC90E)
    static let signalFlap = Self(0xF2BC00)
    static let signalAxis = Self(0xFFC90E, opacity: 0.6)
    static let hoveredSignalFlap = Self(0xFFDB57)
    static let ink = Self(0x141414)
    /// A sign with its light off: nobody is at the gate, or it is closed for the held request.
    static let unlitSignal = Self(0x2A240C)
    static let unlitFlap = Self(0x3B3213)
    static let hoveredUnlitFlap = Self(0x4C4119)
    static let unlitDigit = Self(0x5C4C10)
    static let clear = Self(0x000000, opacity: 0)

    static let paper = Self(0xFBF5E8)
}

/// Avenir Next Condensed, drawn by Adrian Frutiger, whose letters are on the signs of airports. It comes with macOS.
enum SupportFont {
    static func bold(_ size: CGFloat) -> Font { .custom("AvenirNextCondensed-Bold", fixedSize: size) }
    static func medium(_ size: CGFloat) -> Font { .custom("AvenirNextCondensed-DemiBold", fixedSize: size) }
    static func heavy(_ size: CGFloat) -> Font { .custom("AvenirNextCondensed-Heavy", fixedSize: size) }
}

/// A key of the board: square, with a hairline, yellow under the pointer and pressed in.
struct SupportKeyStyle: ButtonStyle {
    var isFilled = false

    func makeBody(configuration: Configuration) -> some View { Key(configuration: configuration, isFilled: isFilled) }

    private struct Key: View {
        let configuration: Configuration
        let isFilled: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        private var isLit: Bool { isEnabled && (isFilled || configuration.isPressed) }

        var body: some View {
            configuration.label
                .font(SupportFont.bold(13))
                .foregroundStyle(isLit ? SupportPaint.ink.color : isHovered && isEnabled ? SupportPaint.signal.color : SupportPaint.warmWhite.color)
                .frame(minWidth: 28, minHeight: 28)
                .background(isLit ? (isHovered ? SupportPaint.hoveredSignalFlap : .signal).color : SupportPaint.flap.color)
                .border(isHovered && isEnabled ? SupportPaint.signal.color : .clear, width: 1)
                .offset(y: configuration.isPressed ? 1 : 0)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
                // The lists of the page show no ring around them, but a key that Tab comes to does.
                .focusEffectDisabled(false)
        }
    }
}
