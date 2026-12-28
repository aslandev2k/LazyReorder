import SwiftUI

/// What a visitor has given as an answer, until the page is closed. It is no part of the form.
struct FormAnswers {
    var texts: [String: String] = [:]
    var optionIDs: [String: String] = [:]
    var grades: [String: Int] = [:]
    var hasConsented = false

    /// A question that depends on another one is there only once that one has the answer it waits for, and is itself there.
    func shows(_ block: FormBlock, in questionnaire: FormQuestionnaire) -> Bool {
        guard let condition = block.condition else { return true }
        guard optionIDs[condition.questionID] == condition.optionID, let asked = questionnaire.block(withID: condition.questionID) else { return false }
        return shows(asked, in: questionnaire)
    }
}

/// The form as the one who fills it in sees it, and it can be filled in. It lies outside the container, so nothing in it
/// is dragged.
struct FormVisitorView: View {
    let questionnaire: FormQuestionnaire
    @FocusState.Binding var focus: FormFocus?
    @State private var answers = FormAnswers()

    var body: some View {
        VStack(alignment: .leading, spacing: FormSpace.part) {
            FormHeading(title: "What a visitor sees", textEdge: FormSpace.inset, sentence: "Try it, no answer is kept")
            ScrollView {
                VStack(alignment: .leading, spacing: FormSpace.section) {
                    ForEach(questionnaire.formBlocks.filter { answers.shows($0, in: questionnaire) }) { block in
                        FormVisitorBlock(block: block, answers: $answers, focus: $focus)
                    }
                }
                .padding(FormSpace.inset)
            }
            .background(FormColor.recess)
            .overlay(alignment: .bottom) { FormListEnd(ground: FormColor.recess) }
            .clipShape(.rect(cornerRadius: FormSize.corner))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("visitor")
    }
}

private struct FormVisitorBlock: View {
    let block: FormBlock
    @Binding var answers: FormAnswers
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: FormSpace.part) {
            if block.kind == .picture { FormScenePicture(scene: block.scene, isQuiet: true).frame(height: 96) }
            VStack(alignment: .leading, spacing: FormSpace.line) {
                Text(block.title)
                    .font(block.kind == .welcome ? .formSection : block.kind == .picture ? .formText : .formNarrowQuestion)
                    .foregroundStyle(block.kind == .picture ? FormColor.quiet : FormColor.bone)
                if !block.helpText.isEmpty { Text(block.helpText).font(.formText).foregroundStyle(FormColor.quiet) }
            }
            answer
        }
        .formWrappedText()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var answer: some View {
        switch block.kind {
        case .shortText: textField(lineCount: 1)
        case .longText: textField(lineCount: 3)
        case .choice:
            VStack(alignment: .leading, spacing: 0) {
                ForEach(block.options) { option in choice(option) }
            }
        case .rating: rating
        case .date:
            HStack(spacing: FormSpace.word) {
                ForEach(["Day", "Month", "Year"], id: \.self) { part in textField(lineCount: 1, part: part) }
            }
        case .consent:
            if let option = block.options.first {
                Button { answers.hasConsented.toggle() } label: {
                    mark(isChosen: answers.hasConsented, shape: .rect(cornerRadius: FormSize.smallCorner), text: option.text)
                }
                .buttonStyle(FormQuietButtonStyle())
                .accessibilityAddTraits(answers.hasConsented ? .isSelected : [])
            }
        case .picture, .statement, .welcome: EmptyView()
        }
    }

    /// - Parameter part: of a date, which has a field for each. It is read while the field is empty.
    private func textField(lineCount: Int, part: String = "") -> some View {
        let answerID = part.isEmpty ? block.id : "\(block.id), \(part)"
        let text = answers.texts[answerID] ?? ""
        return TextField("", text: Binding { text } set: { answers.texts[answerID] = $0 }, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.formText)
            .foregroundStyle(FormColor.bone)
            .tint(FormColor.bone)
            .lineLimit(lineCount...6)
            .focused($focus, equals: .answer(answerID))
            .overlay(alignment: .leading) {
                if text.isEmpty { Text(part).font(.formText).foregroundStyle(FormColor.quiet).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .padding(FormSpace.word)
            .background { FormAnswerOutline(isFocused: focus == .answer(answerID)) }
            .accessibilityLabel("Answer to \(block.title)\(part.isEmpty ? "" : ", \(part)")")
    }

    private func choice(_ option: FormOption) -> some View {
        let isChosen = answers.optionIDs[block.id] == option.id
        return Button { answers.optionIDs[block.id] = isChosen ? nil : option.id } label: {
            mark(isChosen: isChosen, shape: .circle, text: option.text.isEmpty ? "Option" : option.text)
        }
        .buttonStyle(FormQuietButtonStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityLabel("Answer \(option.text)")
    }

    private func mark(isChosen: Bool, shape: some InsettableShape, text: String) -> some View {
        HStack(spacing: FormSpace.word) {
            shape
                .strokeBorder(isChosen ? FormColor.bone : FormColor.quiet, lineWidth: isChosen ? 5 : 1)
                .frame(width: 16, height: 16)
            Text(text).font(.formText).foregroundStyle(FormColor.bone)
            Spacer(minLength: 0)
        }
        .frame(minHeight: FormSize.smallButton)
        .contentShape(.rect)
    }

    private var rating: some View {
        VStack(spacing: FormSpace.word) {
            HStack(spacing: FormSpace.line) {
                ForEach(1...FormBlock.gradeCount, id: \.self) { grade in
                    let isChosen = answers.grades[block.id] == grade
                    Button { answers.grades[block.id] = isChosen ? nil : grade } label: {
                        Text("\(grade)")
                            .font(.formText)
                            .foregroundStyle(isChosen ? FormColor.ink : FormColor.bone)
                            .frame(maxWidth: .infinity)
                            .frame(height: FormSize.control)
                            .background { if isChosen { RoundedRectangle(cornerRadius: FormSize.smallCorner).fill(FormColor.bone) } else { FormAnswerOutline(isFocused: false) } }
                            .contentShape(.rect)
                    }
                    .buttonStyle(FormQuietButtonStyle())
                    .accessibilityLabel("Grade \(grade) for \(block.title)")
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            HStack(alignment: .top) {
                Text(block.lowestGradeName)
                Spacer(minLength: FormSpace.word)
                Text(block.highestGradeName).multilineTextAlignment(.trailing)
            }
            .font(.formText)
            .foregroundStyle(FormColor.quiet)
        }
    }
}

/// Around a field of the visitor. It gets clearer under the pointer, and is full with the keyboard in it.
private struct FormAnswerOutline: View {
    let isFocused: Bool
    @State private var isHovered = false

    var body: some View {
        RoundedRectangle(cornerRadius: FormSize.smallCorner)
            .strokeBorder(isFocused ? FormColor.bone : FormColor.quiet.opacity(isHovered ? 1 : 0.5), lineWidth: 1)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}
