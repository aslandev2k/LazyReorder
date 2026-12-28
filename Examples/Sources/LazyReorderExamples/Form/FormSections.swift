import LazyReorder
import SwiftUI

/// The form: one list with a group for each section, whose headings stay in view.
struct FormSections: View {
    let editor: FormEditor
    let refusals: RefusalReasons<FormGroupID>
    let drag: FormDragState
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        // Worked out once for each change of the form, not in each row.
        let questionnaire = editor.questionnaire, numbers = questionnaire.questionNumbersByBlockID
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10, pinnedViews: .sectionHeaders) {
                    ForEach(questionnaire.groups.filter { $0.id != .bank }) { group in
                        Section {
                            LazyReorderForEach(group.blocks, in: group.id, canDrag: { !$0.kind.isLocked }) { block in
                                FormBlockRow(
                                    block: block, isInBank: false, number: numbers[block.id],
                                    conditionNote: note(of: block, questionnaire, numbers), isNotchedIntoBlockAbove: isBelowItsQuestion(block, questionnaire),
                                    editor: editor, focus: $focus
                                )
                            } empty: {
                                FormEmptySpace(groupID: group.id, text: "Nothing asked here yet")
                            }
                        } header: {
                            LazyReorderHeading(of: group.id) { FormSectionHeading(group: group, drag: drag) }
                        }
                    }
                }
            }
            .contentMargins(.horizontal, FormColumns.margin, for: .scrollContent)
            .contentMargins(.bottom, FormColumns.margin, for: .scrollContent)
            .onChange(of: editor.blockToShow) { _, shown in
                // In the middle, so that the heading that stays in view does not lie over it.
                if let shown { Task { proxy.scrollTo(shown.blockID, anchor: .center) } }
            }
        }
        .overlay(alignment: .bottom) {
            ZStack { ForEach(FormGroupID.sections, id: \.self) { FormRefusalSign(groupID: $0, refusals: refusals) } }
        }
    }

    private func note(of block: FormBlock, _ questionnaire: FormQuestionnaire, _ numbers: [String: Int]) -> String? {
        guard let condition = block.condition, let number = numbers[condition.questionID],
              let answer = questionnaire.block(withID: condition.questionID)?.options.first(where: { $0.id == condition.optionID })
        else { return nil }
        return "Shown if question \(number) is “\(answer.text)”"
    }

    private func isBelowItsQuestion(_ block: FormBlock, _ questionnaire: FormQuestionnaire) -> Bool {
        guard let condition = block.condition else { return false }
        return questionnaire.blockNotched(intoBlockID: condition.questionID)?.id == block.id
    }
}

/// The name of a section, and six holes with a peg for each of its questions.
private struct FormSectionHeading: View {
    let group: FormGroup
    let drag: FormDragState

    var body: some View {
        let questions = group.blocks.filter(\.kind.asksQuestion)
        HStack(spacing: 12) {
            Text(group.id.title).font(.form(22, .black)).foregroundStyle(FormColor.bone).lineLimit(1).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                ForEach(0..<FormRules.questionLimitPerSection, id: \.self) { index in
                    Circle()
                        .fill(questions.indices.contains(index) ? questions[index].kind.paint.face : FormColor.recess)
                        .frame(width: 12, height: 12)
                }
            }
            .accessibilityHidden(true)
            Text("\(questions.count) of \(FormRules.questionLimitPerSection)")
                .font(.form(13, .bold))
                .monospacedDigit()
                .foregroundStyle(FormColor.quiet)
                .help("A section takes six questions at most")
        }
        .frame(height: 48)
        .frame(maxWidth: .infinity)
        // As wide as the list: the blocks go by below it.
        .background { FormSectionMark(groupID: group.id, drag: drag).padding(.horizontal, -FormColumns.margin) }
    }
}
