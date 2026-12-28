import SwiftUI

/// What a block of the form has below its texts, by its kind.
struct FormBlockParts: View {
    let block: FormBlock
    let isWorkedIn: Bool
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        switch block.kind {
        case .statement, .welcome: EmptyView()
        case .shortText: box.frame(height: FormSize.control)
        case .longText: box.frame(height: 2 * FormSize.control)
        case .choice: options
        case .rating: grades
        case .date: dateBoxes
        case .picture: FormScenePicture(scene: block.scene).frame(height: 200)
        case .consent: consentBox
        }
    }

    /// Where a visitor will write. Nothing is typed into it here, so it is drawn paler than a field.
    private var box: some View {
        RoundedRectangle(cornerRadius: FormSize.smallCorner).strokeBorder(FormColor.quiet.opacity(0.3)).accessibilityHidden(true)
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(block.options) { option in FormOptionRow(option: option, block: block, isWorkedIn: isWorkedIn, editor: editor, focus: $focus) }
        }
    }

    /// The grades as the stairs they are, and a name for the lowest and for the highest.
    private var grades: some View {
        VStack(spacing: FormSpace.word) {
            HStack(alignment: .bottom, spacing: FormSpace.line) {
                ForEach(1...FormBlock.gradeCount, id: \.self) { grade in
                    Text("\(grade)")
                        .font(.formText)
                        .foregroundStyle(FormColor.bone)
                        .padding(.vertical, FormSpace.line)
                        .frame(maxWidth: .infinity)
                        .frame(height: FormSize.smallButton + 4 * CGFloat(grade - 1), alignment: .top)
                        .background(block.kind.tint, in: .rect(cornerRadius: FormSize.smallCorner))
                }
            }
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: FormSpace.inset) {
                gradeName(\.lowestGradeName, name: "Name of the lowest grade", isHighest: false)
                gradeName(\.highestGradeName, name: "Name of the highest grade", isHighest: true)
            }
        }
    }

    private func gradeName(_ keyPath: WritableKeyPath<FormBlock, String>, name: String, isHighest: Bool) -> some View {
        FormTextField(
            name: name, text: editor.text(keyPath, ofBlockID: block.id), color: FormColor.quiet,
            focusID: .gradeName(blockID: block.id, isHighest: isHighest), alignment: isHighest ? .trailing : .leading, focus: $focus
        )
    }

    private var dateBoxes: some View {
        HStack(spacing: FormSpace.word) {
            ForEach(["Day", "Month", "Year"], id: \.self) { part in
                Text(part)
                    .font(.formText)
                    .foregroundStyle(FormColor.quiet)
                    .padding(.leading, FormSpace.word)
                    .frame(maxWidth: 88, alignment: .leading)
                    .frame(height: FormSize.control)
                    .background { box }
            }
        }
        .accessibilityHidden(true)
    }

    private var consentBox: some View {
        HStack(spacing: FormSpace.word) {
            RoundedRectangle(cornerRadius: FormSize.smallCorner).strokeBorder(FormColor.quiet).frame(width: 16, height: 16).accessibilityHidden(true)
            ForEach(block.options) { option in
                FormTextField(
                    name: "Text of the box", text: editor.text(ofOptionID: option.id, ofBlockID: block.id),
                    focusID: .option(blockID: block.id, optionID: option.id), focus: $focus
                )
            }
        }
    }
}

private struct FormOptionRow: View {
    let option: FormOption
    let block: FormBlock
    let isWorkedIn: Bool
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?
    /// While nothing can be edited the button is gone, and leaves its room.
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let refusal = FormRules.refusalReason(forRemovingOptionID: option.id, ofBlockID: block.id, in: editor.questionnaire)
        HStack(spacing: FormSpace.word) {
            Circle().strokeBorder(FormColor.quiet).frame(width: 16, height: 16).accessibilityHidden(true)
            FormTextField(
                name: "Option", text: editor.text(ofOptionID: option.id, ofBlockID: block.id),
                focusID: .option(blockID: block.id, optionID: option.id), focus: $focus
            )
            Button { editor.removeOption(withID: option.id, fromBlockID: block.id) } label: {
                Image(systemName: "xmark")
                    .font(.formText)
                    // Clear and not hidden, so that VoiceOver has it in each block.
                    .foregroundStyle(isWorkedIn ? FormColor.quiet : .clear)
                    .frame(width: FormSize.smallButton, height: FormSize.smallButton)
                    .contentShape(.rect)
            }
            .buttonStyle(FormQuietButtonStyle())
            .disabled(refusal != nil)
            .opacity(isEnabled ? 1 : 0)
            .help(refusal ?? "Remove this option")
            .accessibilityLabel("Remove \(option.text)")
        }
        .frame(minHeight: FormSize.smallButton)
        // Its button stands below those of the block.
        .padding(.trailing, -FormSpace.line)
    }
}
