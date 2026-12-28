import SwiftUI

/// What a block of the form has below its texts, by its kind.
struct FormBlockParts: View {
    let block: FormBlock
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?
    /// While nothing can be edited the buttons are gone, and leave their room.
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        switch block.kind {
        case .shortText, .statement, .welcome: EmptyView()
        case .longText: lines
        case .choice: options
        case .rating: grades
        case .date: dateBoxes
        case .picture: FormScenePicture(scene: block.scene).frame(height: 200).padding(.top, 4)
        case .consent: consentBox
        }
    }

    /// Room for some lines of writing.
    private var lines: some View {
        VStack(spacing: 18) {
            ForEach(0..<3, id: \.self) { _ in FormColor.ink.opacity(0.35).frame(height: 2) }
        }
        .padding(.top, 18)
        .accessibilityHidden(true)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(block.options) { option in FormOptionRow(option: option, block: block, editor: editor, focus: $focus) }
            Button {
                guard let optionID = editor.addOption(toBlockID: block.id) else { return }
                // Its field is there once the row is evaluated again.
                Task { focus = .option(blockID: block.id, optionID: optionID) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus").font(.form(12, .black)).frame(width: 16)
                    Text("Add an option").font(.form(14, .heavy))
                }
                .foregroundStyle(FormColor.ink)
                .frame(height: 28)
                .contentShape(.rect)
            }
            .buttonStyle(FormInkButtonStyle())
            .disabled(block.options.count >= FormBlock.optionCounts.upperBound)
            .opacity(isEnabled ? 1 : 0)
            .help(block.options.count >= FormBlock.optionCounts.upperBound ? "Nine options are the most" : "")
        }
        .padding(.top, 4)
    }

    /// The grades as the stairs they are, and a name for the lowest and for the highest.
    private var grades: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(1...FormBlock.gradeCount, id: \.self) { grade in
                    Text("\(grade)")
                        .font(.form(15, .black))
                        .foregroundStyle(FormColor.ink)
                        .padding(.top, 6)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .frame(height: 16 + 13 * CGFloat(grade), alignment: .top)
                        .background(FormColor.ink.opacity(0.18))
                }
            }
            .clipShape(.rect(cornerRadius: 5))
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 16) {
                gradeName(\.lowestGradeName, name: "Name of the lowest grade", isHighest: false)
                gradeName(\.highestGradeName, name: "Name of the highest grade", isHighest: true)
            }
        }
        .padding(.top, 6)
    }

    private func gradeName(_ keyPath: WritableKeyPath<FormBlock, String>, name: String, isHighest: Bool) -> some View {
        FormTextField(
            name: name, text: editor.text(keyPath, ofBlockID: block.id), font: .form(13, .bold), color: FormColor.ink,
            focusID: .gradeName(blockID: block.id, isHighest: isHighest), alignment: isHighest ? .trailing : .leading, focus: $focus
        )
    }

    private var dateBoxes: some View {
        HStack(spacing: 6) {
            ForEach(["Day", "Month", "Year"], id: \.self) { part in
                Text(part)
                    .font(.form(13, .bold))
                    .foregroundStyle(FormColor.ink)
                    .frame(maxWidth: 88)
                    .frame(height: 34)
                    .background(FormColor.ink.opacity(0.16), in: .rect(cornerRadius: 5))
            }
        }
        .padding(.top, 6)
        .accessibilityHidden(true)
    }

    private var consentBox: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            RoundedRectangle(cornerRadius: 4).strokeBorder(FormColor.ink, lineWidth: 2.5).frame(width: 18, height: 18).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                .accessibilityHidden(true)
            ForEach(block.options) { option in
                FormTextField(
                    name: "Text of the box", text: editor.text(ofOptionID: option.id, ofBlockID: block.id), font: .form(15, .heavy), color: FormColor.ink,
                    focusID: .option(blockID: block.id, optionID: option.id), focus: $focus
                )
            }
        }
        .padding(.top, 6)
    }
}

private struct FormOptionRow: View {
    let option: FormOption
    let block: FormBlock
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let refusal = FormRules.refusalReason(forRemovingOptionID: option.id, ofBlockID: block.id, in: editor.questionnaire)
        HStack(spacing: 10) {
            Circle().strokeBorder(FormColor.ink, lineWidth: 2.5).frame(width: 16, height: 16).accessibilityHidden(true)
            FormTextField(
                name: "Option", text: editor.text(ofOptionID: option.id, ofBlockID: block.id), font: .form(15, .bold), color: FormColor.ink,
                focusID: .option(blockID: block.id, optionID: option.id), focus: $focus
            )
            Button { editor.removeOption(withID: option.id, fromBlockID: block.id) } label: {
                Image(systemName: "xmark").font(.form(10, .black)).foregroundStyle(FormColor.ink).frame(width: 24, height: 24).contentShape(.rect)
            }
            .buttonStyle(FormInkButtonStyle())
            .disabled(refusal != nil)
            .opacity(isEnabled ? 1 : 0)
            .help(refusal ?? "Remove this option")
            .accessibilityLabel("Remove \(option.text)")
        }
        .frame(minHeight: 28)
    }
}

/// A button on a painted block: ink that gets a ground under the pointer.
struct FormInkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Key(configuration: configuration) }

    private struct Key: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .background {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(FormColor.ink.opacity(!isEnabled ? 0 : configuration.isPressed ? 0.3 : isHovered ? 0.16 : 0))
                        .padding(.horizontal, -4)
                }
                .opacity(isEnabled ? 1 : 0.3)
                .onHover { isHovered = $0 }
        }
    }
}

/// A text that is edited where it stands, and gets higher as one types. The field is seen when the pointer or the
/// keyboard is in it. While nothing can be edited it is a plain text of the same size.
struct FormTextField: View {
    let name: String
    @Binding var text: String
    let font: Font
    let color: Color
    let focusID: FormFocus
    var alignment = TextAlignment.leading
    @FocusState.Binding var focus: FormFocus?
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let isFocused = focus == focusID, frameAlignment: Alignment = alignment == .trailing ? .topTrailing : .topLeading
        // The text gives the height: a field that wraps asks for a line too many when its last word only just fits.
        Text(text.isEmpty ? name : text.hasSuffix("\n") ? text + " " : text)
            .foregroundStyle((isFocused ? FormColor.ink : color).opacity(text.isEmpty ? 0.85 : 1))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: frameAlignment)
            // The name stands in for the system's placeholder, which is pale on a bright block.
            .opacity(isEnabled && !text.isEmpty ? 0 : 1)
            .accessibilityHidden(isEnabled)
            .overlay(alignment: frameAlignment) {
                if isEnabled {
                    TextField("", text: $text, axis: .vertical)
                        .textFieldStyle(.plain)
                        .foregroundStyle(isFocused ? FormColor.ink : color)
                        .tint(FormColor.ink)
                        .focused($focus, equals: focusID)
                        .accessibilityLabel(name)
                }
            }
            .font(font)
            .multilineTextAlignment(alignment)
            .background {
                RoundedRectangle(cornerRadius: 5)
                    .fill(FormColor.bone.opacity(isFocused ? 1 : isHovered && isEnabled ? 0.3 : 0))
                    .overlay { if isFocused { RoundedRectangle(cornerRadius: 5).strokeBorder(FormColor.ink, lineWidth: 2) } }
                    .padding(EdgeInsets(top: -4, leading: -7, bottom: -4, trailing: -7))
            }
            .onHover { isHovered = $0 }
    }
}
