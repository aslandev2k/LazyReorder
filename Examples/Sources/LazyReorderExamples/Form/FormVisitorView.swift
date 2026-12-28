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

/// The form as the one who fills it in sees it, and it can be filled in. It is calm: the toy is the tool, not the form.
/// It lies outside the container, so nothing in it is dragged.
struct FormVisitorView: View {
    let questionnaire: FormQuestionnaire
    @FocusState.Binding var focus: FormFocus?
    @State private var answers = FormAnswers()

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("What a visitor sees")
                    .font(.form(12, .bold))
                    .foregroundStyle(FormColor.quiet)
                    .padding(.horizontal, 20)
                    .frame(height: 36)
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        ForEach(questionnaire.formBlocks.filter { answers.shows($0, in: questionnaire) }) { block in
                            FormVisitorBlock(block: block, answers: $answers, focus: $focus)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
            }
            .background(Self.screenColor)
            .clipShape(.rect(cornerRadius: 14))
            .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(FormColor.edge, lineWidth: 3) }
            // The foot it stands on.
            FormPieceShape(kind: .consent, isCutOnBothSides: true, cornerRadius: 0).fill(FormColor.edge).frame(width: 96, height: 14)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("visitor")
    }

    static let screenColor = Color(red: 0.208, green: 0.094, blue: 0.235)
}

private struct FormVisitorBlock: View {
    let block: FormBlock
    @Binding var answers: FormAnswers
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if block.kind == .picture { FormScenePicture(scene: block.scene, isQuiet: true).frame(height: 104).padding(.bottom, 4) }
            Text(block.title)
                .font(.form(block.kind == .welcome ? 24 : block.kind == .picture ? 12 : 15, block.kind == .picture ? .medium : .bold))
                .foregroundStyle(block.kind == .picture ? FormColor.quiet : FormColor.bone)
            if !block.helpText.isEmpty { Text(block.helpText).font(.form(12.5, .medium)).foregroundStyle(FormColor.quiet) }
            answer
        }
        .fixedSize(horizontal: false, vertical: true)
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
            .padding(.top, 4)
        case .rating: rating
        case .date:
            HStack(spacing: 6) {
                ForEach(["Day", "Month", "Year"], id: \.self) { part in textField(lineCount: 1, part: part) }
            }
        case .consent:
            if let option = block.options.first {
                Button { answers.hasConsented.toggle() } label: {
                    mark(isChosen: answers.hasConsented, shape: .rect(cornerRadius: 4), text: option.text)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(answers.hasConsented ? .isSelected : [])
                .padding(.top, 4)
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
            .font(.form(14, .medium))
            .foregroundStyle(FormColor.bone)
            .tint(FormColor.bone)
            .lineLimit(lineCount...6)
            .focused($focus, equals: .answer(answerID))
            .overlay(alignment: .leading) {
                if text.isEmpty { Text(part).font(.form(14, .medium)).foregroundStyle(FormColor.quiet).allowsHitTesting(false).accessibilityHidden(true) }
            }
            .padding(8)
            .background { outline(isStrong: focus == .answer(answerID)) }
            .padding(.top, 6)
            .accessibilityLabel("Answer to \(block.title)\(part.isEmpty ? "" : ", \(part)")")
    }

    private func outline(isStrong: Bool) -> some View {
        RoundedRectangle(cornerRadius: 6).strokeBorder(isStrong ? FormColor.bone : FormColor.quiet.opacity(0.6), lineWidth: isStrong ? 2 : 1)
    }

    private func choice(_ option: FormOption) -> some View {
        let isChosen = answers.optionIDs[block.id] == option.id
        return Button { answers.optionIDs[block.id] = isChosen ? nil : option.id } label: {
            mark(isChosen: isChosen, shape: .circle, text: option.text.isEmpty ? "Option" : option.text)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityLabel("Answer \(option.text)")
    }

    private func mark(isChosen: Bool, shape: some InsettableShape, text: String) -> some View {
        HStack(spacing: 8) {
            shape
                .strokeBorder(isChosen ? FormColor.bone : FormColor.quiet, lineWidth: isChosen ? 5 : 1.5)
                .frame(width: 16, height: 16)
            Text(text).font(.form(14, isChosen ? .bold : .medium)).foregroundStyle(FormColor.bone)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
        .contentShape(.rect)
    }

    private var rating: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(1...FormBlock.gradeCount, id: \.self) { grade in
                    let isChosen = answers.grades[block.id] == grade
                    Button { answers.grades[block.id] = isChosen ? nil : grade } label: {
                        Text("\(grade)")
                            .font(.form(14, .bold))
                            .foregroundStyle(isChosen ? FormColor.ink : FormColor.bone)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background { if isChosen { RoundedRectangle(cornerRadius: 6).fill(FormColor.bone) } else { outline(isStrong: false) } }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Grade \(grade) for \(block.title)")
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
            HStack(alignment: .top) {
                Text(block.lowestGradeName)
                Spacer(minLength: 8)
                Text(block.highestGradeName).multilineTextAlignment(.trailing)
            }
            .font(.form(12, .medium))
            .foregroundStyle(FormColor.quiet)
        }
        .padding(.top, 6)
    }
}
