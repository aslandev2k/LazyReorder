import SwiftUI

/// The paints of the front desk: slate in the evening, and one lamp. The yellow of the lamp is kept for time that
/// is nearly up and for where a request can go.
enum SupportPaint {
    static let desk = Color(supportHex: 0x151B21)
    /// The upper part of the desk, a little nearer to the lamps.
    static let upperDesk = Color(supportHex: 0x1C242C)
    static let card = Color(supportHex: 0x222B33)
    /// A card that steps back while the held request can't go there.
    static let shadedCard = Color(supportHex: 0x1A2128)
    static let raised = Color(supportHex: 0x2F3A44)
    static let edge = Color(supportHex: 0x3A4651)

    static let text = Color(supportHex: 0xF4EFE4)
    static let quietText = Color(supportHex: 0xA8B3BB)
    static let selection = Color(supportHex: 0x9FB4C4)

    static let lamp = Color(supportHex: 0xFFCB45)
    /// What the lamp leaves on a dark ground: warmer than the lamp, or it would look green there.
    static let glow = Color(supportHex: 0xFFA94D)
    static let ink = Color(supportHex: 0x1B1E20)
    static let quietInk = Color(supportHex: 0x5A5648)
    /// The held request, close under the lamp.
    static let paper = Color(supportHex: 0xFBF3E1)

    /// The color of a person: their circle and how full their day is. None is close to the yellow of the lamp.
    static func color(of person: SupportPerson) -> Color { personColors[(person.id - 1) % personColors.count] }
    private static let personColors = [0xF0A48E, 0x8FC4EA, 0x9AD6B4, 0xC2B0EE, 0xE6AFC6].map { Color(supportHex: $0) }
}

private extension Color {
    init(supportHex hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Avenir Next, which comes with macOS: round enough to be friendly, and easy to read in small sizes. Two weights: what
/// is second has the second color. Only the title of the page is bold.
enum SupportFont {
    static let title = Font.custom("AvenirNext-Bold", fixedSize: 28)
    static let section = Font.custom("AvenirNext-DemiBold", fixedSize: 20)
    static let text = Font.custom("AvenirNext-Regular", fixedSize: 13)
    static let small = Font.custom("AvenirNext-Regular", fixedSize: 12)

    /// The one strong text of a card or a row: a name, or what a request is about.
    static func cardTitle(isNarrow: Bool = false) -> Font { .custom("AvenirNext-DemiBold", fixedSize: isNarrow ? 14 : 15) }
}

/// A button with a word on it, or with a sign that everyone knows.
struct SupportButtonStyle: ButtonStyle {
    enum Kind {
        case word
        /// A sign in place of a word.
        case sign
    }

    var kind = Kind.word

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, kind: kind) }

    private struct Face: View {
        let configuration: Configuration
        let kind: Kind
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(SupportFont.text)
                .foregroundStyle(SupportPaint.text)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, kind == .word ? SupportSpace.card : 0)
                .frame(minWidth: SupportSize.control, minHeight: SupportSize.control)
                .background(configuration.isPressed ? SupportPaint.edge : isHovered ? SupportPaint.raised : SupportPaint.card, in: .rect(cornerRadius: SupportCorner.control))
                .contentShape(.rect(cornerRadius: SupportCorner.control))
                .onHover { isHovered = $0 }
                // The lists of the page show no ring around them, but a button that Tab comes to does.
                .focusEffectDisabled(false)
        }
    }
}

/// A switch as one knows it. A click on its words turns it too.
struct SupportSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: SupportSpace.word) {
                Capsule()
                    .fill(configuration.isOn ? SupportPaint.selection : SupportPaint.desk)
                    .frame(width: 36, height: 20)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(SupportPaint.text).padding(SupportSpace.line) }
                configuration.label.font(SupportFont.text)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}
