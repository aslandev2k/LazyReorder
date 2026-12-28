import SwiftUI

/// The buttons of the page: a soft key that gets lighter under the pointer and gives way when it is pressed.
struct FormButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Key(configuration: configuration) }

    private struct Key: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: FormSize.corner)
            configuration.label
                .font(.formText)
                .foregroundStyle(FormColor.bone.opacity(isEnabled ? 1 : 0.35))
                .padding(.horizontal, FormSpace.part)
                .frame(minWidth: FormSize.control)
                .frame(height: FormSize.control)
                .background(isEnabled && (isHovered || configuration.isPressed) ? FormColor.edge : FormColor.surface, in: shape)
                .opacity(configuration.isPressed ? 0.7 : 1)
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }
    }
}

/// A button that is only its words or its sign, until the pointer is over it.
struct FormQuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Key(configuration: configuration) }

    private struct Key: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background {
                    RoundedRectangle(cornerRadius: FormSize.smallCorner)
                        .fill(FormColor.bone.opacity(!isEnabled ? 0 : configuration.isPressed ? 0.22 : isHovered ? 0.11 : 0))
                        .padding(.horizontal, -FormSpace.line)
                }
                .opacity(isEnabled ? 1 : 0.35)
                .onHover { isHovered = $0 }
        }
    }
}

/// A text that is edited where it stands, and gets higher as one types. The field is seen when the pointer or the
/// keyboard is in it. While nothing can be edited it is a plain text of the same size.
struct FormTextField: View {
    let name: String
    @Binding var text: String
    var font = Font.formText
    var color = FormColor.bone
    let focusID: FormFocus
    var alignment = TextAlignment.leading
    @FocusState.Binding var focus: FormFocus?
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let isFocused = focus == focusID, frameAlignment: Alignment = alignment == .trailing ? .topTrailing : .topLeading
        // The text gives the height: a field that wraps asks for a line too many when its last word only just fits.
        Text(text.isEmpty ? name : text.hasSuffix("\n") ? text + " " : text)
            .foregroundStyle(text.isEmpty ? FormColor.quiet : color)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: frameAlignment)
            // The name stands in for the system's placeholder, which is too pale here.
            .opacity(isEnabled && !text.isEmpty ? 0 : 1)
            .accessibilityHidden(isEnabled)
            .overlay(alignment: frameAlignment) {
                if isEnabled {
                    TextField("", text: $text, axis: .vertical)
                        .textFieldStyle(.plain)
                        .foregroundStyle(isFocused ? FormColor.bone : color)
                        .tint(FormColor.bone)
                        .focused($focus, equals: focusID)
                        .accessibilityLabel(name)
                }
            }
            .font(font)
            .multilineTextAlignment(alignment)
            .background {
                RoundedRectangle(cornerRadius: FormSize.smallCorner)
                    .fill(FormColor.recess.opacity(isFocused ? 1 : isHovered && isEnabled ? 0.55 : 0))
                    .overlay { if isFocused { RoundedRectangle(cornerRadius: FormSize.smallCorner).strokeBorder(FormColor.bone, lineWidth: 1) } }
                    .padding(.horizontal, -FormSpace.word)
                    .padding(.vertical, -FormSpace.line)
            }
            .onHover { isHovered = $0 }
    }
}
