import SwiftUI

/// The floor of a playroom, and what lies on it. The five strong colors belong to the kinds of questions alone; what the
/// tool itself says, such as the place of a drop or a selection, is bone.
enum FormColor {
    static let ground = Color(red: 0.169, green: 0.063, blue: 0.188)
    static let recess = Color(red: 0.110, green: 0.034, blue: 0.126)
    static let raised = Color(red: 0.259, green: 0.125, blue: 0.294)
    static let edge = Color(red: 0.353, green: 0.196, blue: 0.392)
    static let bone = Color(red: 1, green: 0.945, blue: 0.863)
    static let quiet = Color(red: 0.812, green: 0.694, blue: 0.812)
    static let ink = Color(red: 0.165, green: 0.055, blue: 0.184)
}

/// The two sides of a block that are seen: its face, and below it the side that is in the shade.
struct FormPaint {
    let face: Color
    let shade: Color
}

extension FormBlockKind {
    /// What asks is painted. What only tells something is bare wood.
    var paint: FormPaint {
        switch self {
        case .shortText: FormPaint(face: Color(red: 1, green: 0.384, blue: 0.259), shade: Color(red: 0.784, green: 0.212, blue: 0.129))
        case .choice: FormPaint(face: Color(red: 1, green: 0.718, blue: 0.141), shade: Color(red: 0.800, green: 0.506, blue: 0))
        case .date: FormPaint(face: Color(red: 0.235, green: 0.773, blue: 0.482), shade: Color(red: 0.102, green: 0.541, blue: 0.314))
        case .longText: FormPaint(face: Color(red: 0.302, green: 0.714, blue: 1), shade: Color(red: 0.114, green: 0.478, blue: 0.784))
        case .rating: FormPaint(face: Color(red: 1, green: 0.549, blue: 0.757), shade: Color(red: 0.816, green: 0.314, blue: 0.561))
        case .picture, .statement, .welcome, .consent:
            FormPaint(face: Color(red: 0.922, green: 0.812, blue: 0.635), shade: Color(red: 0.725, green: 0.592, blue: 0.400))
        }
    }
}

extension Font {
    /// One face for the whole page, round and heavy as the blocks are.
    static func form(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

/// The columns of the page by its width, on a grid of 8 points.
struct FormColumns {
    let bankWidth: CGFloat
    let towerWidth: CGFloat
    let visitorWidth: CGFloat

    static let margin: CGFloat = 24
    static let groundHeight: CGFloat = 40

    init(pageWidth: CGFloat) {
        bankWidth = (min(max(pageWidth * 0.23, 208), 336) / 8).rounded() * 8
        towerWidth = (min(max(pageWidth * 0.085, 72), 136) / 8).rounded() * 8
        visitorWidth = (min(max(pageWidth * 0.25, 216), 392) / 8).rounded() * 8
    }
}

/// A key of wood: it goes down when it is pressed.
struct FormButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Key(configuration: configuration) }

    private struct Key: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let isDown = configuration.isPressed
            configuration.label
                .font(.form(13, .bold))
                .foregroundStyle(FormColor.bone.opacity(isEnabled ? 1 : 0.35))
                .padding(.horizontal, 10)
                .frame(minWidth: 32, minHeight: 28, maxHeight: 28)
                .background(isHovered && isEnabled ? FormColor.edge : FormColor.raised, in: .rect(cornerRadius: 8))
                .offset(y: isDown ? 3 : 0)
                .background(FormColor.recess, in: .rect(cornerRadius: 8).offset(y: 4))
                .padding(.bottom, 4)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

/// A square peg in a slot, at the left or at the right end.
struct FormSwitchStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(reducesMotion ? nil : .snappy(duration: 0.18)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 8) {
                configuration.label.font(.form(13, .bold)).foregroundStyle(FormColor.bone)
                RoundedRectangle(cornerRadius: 8)
                    .fill(FormColor.recess)
                    .frame(width: 46, height: 28)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        RoundedRectangle(cornerRadius: 5)
                            .fill(configuration.isOn ? FormColor.bone : FormColor.quiet)
                            .frame(width: 20, height: 20)
                            .padding(4)
                    }
            }
            .padding(.bottom, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}
