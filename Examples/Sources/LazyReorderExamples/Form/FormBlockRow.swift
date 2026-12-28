import SwiftUI

/// The row of both lists: a question of the library, or a block of the form. It is one type of view for all, as
/// LazyReorder asks.
///
/// At rest a block is what a visitor reads. What edits it shows in the block one works in: under the pointer, selected,
/// or with the keyboard in one of its fields. It takes no room then that it did not have before.
struct FormBlockRow: View {
    let block: FormBlock
    let groupID: FormGroupID
    /// What one has to know of its place in the form.
    var note: String?
    var number: Int?
    let editor: FormEditor
    let drag: FormDragState
    @FocusState.Binding var focus: FormFocus?
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    private var isInBank: Bool { groupID == .bank }
    private var isSelected: Bool { editor.selectedBlockID == block.id }
    private var isWorkedIn: Bool { isEnabled && (isHovered || isSelected || focus?.editedBlockID == block.id) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            FormBlockSide(block: block, number: number, isWorkedIn: isWorkedIn, editor: editor, focus: $focus)
            VStack(alignment: .leading, spacing: FormSpace.part) {
                texts
                if !isInBank, block.kind.hasAnswer { FormBlockParts(block: block, isWorkedIn: isWorkedIn, editor: editor, focus: $focus) }
            }
            .padding(FormSpace.inset)
            .overlay(alignment: .topTrailing) { if !isInBank { buttons } }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background { FormBlockSurface(block: block, isInBank: isInBank, isLit: isWorkedIn) }
        .overlay { FormRefusedPlaceVeil(block: block, isInBank: isInBank) }
        .overlay { FormLandingLight(block: block, isInBank: isInBank, editor: editor) }
        .overlay {
            if isSelected {
                let shape = FormBlockShape(block, isInBank: isInBank)
                // Full while the arrow keys work on it. Inside the edge: the list would cut what is outside at the sides.
                shape.stroke(FormColor.bone.opacity(focus == .lists ? 1 : 0.45), lineWidth: 2 * FormSize.outline).clipShape(shape).allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onTapGesture {
            editor.select(block.id)
            focus = .lists
        }
        .contextMenu { FormBlockMenu(block: block, isInBank: isInBank, editor: editor, focus: $focus) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(block.id)
        .modifier(FormStepBack(groupID: groupID, drag: drag))
    }

    /// The title, and two more lines at most.
    private var texts: some View {
        VStack(alignment: .leading, spacing: FormSpace.line) {
            field(
                \.title, name: block.kind == .picture ? "Caption" : "Question", font: isInBank ? .formNarrowQuestion : .formQuestion,
                focusID: .title(blockID: block.id)
            )
            .padding(.trailing, isInBank ? 0 : block.kind == .choice ? FormSize.roomForTwoButtons : FormSize.roomForOneButton)
            if isInBank {
                line(editor.questionnaire.answerSentence(for: block))
            } else {
                if block.kind != .picture {
                    field(\.helpText, name: "Help text", font: .formText, color: FormColor.quiet, focusID: .helpText(blockID: block.id))
                }
                if let note { line(note) }
            }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(.formText)
            .foregroundStyle(FormColor.quiet)
            .formWrappedText()
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Clear at rest and not hidden, so that VoiceOver has them in each block.
    private var buttons: some View {
        HStack(spacing: FormSpace.line) {
            if block.kind == .choice {
                Button { editor.addOption(toBlockID: block.id, focusing: $focus) } label: { buttonSign("plus") }
                    .disabled(block.options.count >= FormBlock.optionCounts.upperBound)
                    .help(block.options.count >= FormBlock.optionCounts.upperBound ? "Nine options are the most" : "Add an option")
                    .accessibilityLabel("Add an option")
            }
            Menu {
                FormBlockMenu(block: block, isInBank: isInBank, editor: editor, focus: $focus)
            } label: {
                buttonSign("ellipsis")
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .help("Move, duplicate or delete")
            .accessibilityLabel("Menu of the block")
        }
        .buttonStyle(FormQuietButtonStyle())
        .fixedSize()
        .padding(FormSpace.part)
        .opacity(isEnabled ? 1 : 0)
    }

    private func buttonSign(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.formText)
            .foregroundStyle(isWorkedIn ? FormColor.bone : .clear)
            .frame(width: FormSize.smallButton, height: FormSize.smallButton)
            .contentShape(.rect)
    }

    private func field(
        _ keyPath: WritableKeyPath<FormBlock, String>, name: String, font: Font, color: Color = FormColor.bone, focusID: FormFocus
    ) -> some View {
        FormTextField(name: name, text: editor.text(keyPath, ofBlockID: block.id), font: font, color: color, focusID: focusID, focus: $focus)
    }
}

/// The colored side of a block with the sign of its kind, its number and the grip: by it a block is dragged. A view, not
/// a `Button`, which would keep the drag to itself.
private struct FormBlockSide: View {
    let block: FormBlock
    let number: Int?
    let isWorkedIn: Bool
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let canDrag = isEnabled && !block.kind.isLocked
        VStack(spacing: FormSpace.word) {
            FormKindSign(kind: block.kind)
            if let number { Text("\(number)").font(.formText).monospacedDigit().foregroundStyle(FormColor.bone) }
            if canDrag { FormGrip().foregroundStyle(FormColor.bone.opacity(isHovered || isWorkedIn ? 1 : 0.45)) }
        }
        .padding(.top, FormSpace.inset)
        // The texts give a block its height, not its grip.
        .padding(.bottom, FormSpace.word)
        .frame(width: FormSize.blockSide)
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .pointerStyle(canDrag ? .grabIdle : nil)
        .lazyReorderHandle()
        .help(block.kind.isLocked ? "The \(block.kind.name.lowercased()) stays where it is" : canDrag ? "Drag to move" : "")
        .accessibilityElement()
        .accessibilityIdentifier("grip of \(block.id)")
        .accessibilityLabel([number.map { "Question \($0)" }, block.kind.name].compactMap(\.self).joined(separator: ", "))
        .accessibilityActions {
            if canDrag {
                Button("Move up") { move(-1) }
                Button("Move down") { move(1) }
            }
        }
    }

    private func move(_ steps: Int) {
        editor.keepingFocus($focus) { editor.performIfAllowed(editor.move(ofBlockID: block.id, stepsForward: steps)) }
    }
}

/// Two rows of dots, as on whatever else can be dragged.
private struct FormGrip: View {
    var body: some View {
        Grid(horizontalSpacing: FormSpace.line, verticalSpacing: FormSpace.line) {
            ForEach(0..<3, id: \.self) { _ in
                GridRow {
                    Circle().frame(width: 3, height: 3)
                    Circle().frame(width: 3, height: 3)
                }
            }
        }
    }
}

/// The same for a right click and for the button on the block. What the rules refuse can't be chosen.
struct FormBlockMenu: View {
    let block: FormBlock
    let isInBank: Bool
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        entry("Move up", editor.move(ofBlockID: block.id, stepsForward: -1))
        entry("Move down", editor.move(ofBlockID: block.id, stepsForward: 1))
        Divider()
        ForEach(FormGroupID.sections, id: \.self) { section in
            entry("Move to “\(section.title)”", editor.move(ofBlockID: block.id, toEndOfGroupID: section))
        }
        if !isInBank { entry("Put back into the library", editor.move(ofBlockID: block.id, toEndOfGroupID: .bank)) }
        Divider()
        if block.kind == .choice, !isInBank {
            Button("Add an option to it") { editor.addOption(toBlockID: block.id, focusing: $focus) }.disabled(block.options.count >= FormBlock.optionCounts.upperBound)
        }
        Button("Duplicate") { editor.duplicate(block.id) }.disabled(block.kind.isLocked)
        Button("Delete") { editor.delete(block.id) }.disabled(block.kind.isLocked)
    }

    private func entry(_ title: String, _ move: FormMove?) -> some View {
        Button(title) { editor.keepingFocus($focus) { editor.performIfAllowed(move) } }
            .disabled(move.map { editor.refusalReason(for: $0) != nil } ?? true)
    }
}
