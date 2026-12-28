import SwiftUI

/// A word or a sign that is clicked, with no ground until the pointer is there.
struct KanbanQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        KanbanButtonFace(configuration: configuration, restingGround: .clear)
    }
}

/// A button with words on it, seen as one at rest.
struct KanbanWordButtonStyle: ButtonStyle {
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        KanbanButtonFace(configuration: configuration, restingGround: KanbanColor.control, isOn: isOn, hasWords: true)
    }
}

/// Words that are clicked now and then, and stay in the background until then.
struct KanbanPlainWordButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        KanbanButtonFace(configuration: configuration, restingGround: .clear, hasWords: true, isQuiet: true)
    }
}

/// A folded column, which is one button from its top to its foot.
struct KanbanStripButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background(KanbanColor.bone.opacity(configuration.isPressed ? 0.12 : isHovered ? 0.06 : 0))
                .contentShape(.rect)
                .onHover { isHovered = $0 }
        }
    }
}

private struct KanbanButtonFace: View {
    let configuration: ButtonStyleConfiguration
    let restingGround: Color
    var isOn = false
    var hasWords = false
    var isQuiet = false
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KanbanGrid.cornerRadius, style: .continuous)
        configuration.label
            .font(.kanbanText)
            .foregroundStyle(isEnabled ? (isQuiet && !isHovered ? KanbanColor.ash : KanbanColor.bone) : KanbanColor.ash.opacity(0.5))
            .padding(.horizontal, hasWords ? KanbanSpace.part : 0)
            .frame(height: hasWords ? KanbanGrid.controlHeight : nil)
            .background(restingGround, in: shape)
            .background(KanbanColor.bone.opacity(!isEnabled ? 0 : configuration.isPressed ? 0.24 : isHovered ? 0.13 : 0), in: shape)
            .background(KanbanColor.lamp.opacity(isOn ? 0.24 : 0), in: shape)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}

/// For a button inside of the board or of the sheet, where the ring of the system is off: it would run around all of them.
struct KanbanFocusRing: ViewModifier {
    var cornerRadius = KanbanGrid.cornerRadius
    /// Not `isFocused` of the environment: that one is also `true` while only the view around the button has the keyboard.
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .overlay {
                if isFocused {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(KanbanColor.lamp, lineWidth: 1.5).allowsHitTesting(false)
                }
            }
    }
}
