import LazyReorder
import SwiftUI

/// The form: one list with a group for each section, whose headings stay in view, and its map beside it.
struct FormSections: View {
    let editor: FormEditor
    let drag: FormDragState
    let refusals: RefusalReasons<FormGroupID>
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        // Worked out once for each change of the form, not in each row.
        let questionnaire = editor.questionnaire, numbers = questionnaire.questionNumbersByBlockID
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: FormSpace.part, pinnedViews: .sectionHeaders) {
                    ForEach(questionnaire.groups.filter { $0.id != .bank }) { group in
                        Section {
                            LazyReorderForEach(group.blocks, in: group.id, canDrag: { !$0.kind.isLocked }) { block in
                                FormBlockRow(
                                    block: block, groupID: group.id,
                                    note: questionnaire.note(on: block, askedQuestionNumber: block.condition.flatMap { numbers[$0.questionID] }),
                                    number: numbers[block.id], editor: editor, drag: drag, focus: $focus
                                )
                            } empty: {
                                FormEmptySpace(groupID: group.id, text: "Nothing is asked here yet", advice: "Drop a question here, there is room for six.")
                            }
                        } header: {
                            LazyReorderHeading(of: group.id) {
                                FormHeading(title: group.id.title) {
                                    FormRoomNote(section: group.id, room: questionnaire.roomSentence(for: group.id), drag: drag, refusals: refusals)
                                }
                                .padding(.bottom, FormSpace.part)
                                .background(FormColor.ground)
                                // Else a click on it would reach the block that lies hidden below.
                                .contentShape(.rect)
                                .onTapGesture {}
                                // The space of the list is there already.
                                .padding(.bottom, -FormSpace.part)
                            }
                        } footer: {
                            // With the space of the list before and after it, a section begins 24 points below the last one.
                            Color.clear.frame(height: 0)
                        }
                    }
                }
            }
            .contentMargins(.bottom, FormSpace.section, for: .scrollContent)
            .onChange(of: editor.blockToShow) { _, shown in
                // In the middle, so that the heading that stays in view does not lie over it.
                if let shown { Task { proxy.scrollTo(shown.blockID, anchor: .center) } }
            }
        }
        .overlay(alignment: .bottom) { FormListEnd(ground: FormColor.ground) }
        .overlay(alignment: .topTrailing) {
            FormMap(questionnaire: questionnaire, selectedBlockID: editor.selectedBlockID, drag: drag) { blockID in
                editor.select(blockID)
                editor.show(blockID)
                focus = .lists
            }
            // In the middle between this column and the next one, beside the first block.
            .frame(width: FormSpace.area)
            .padding(.top, FormSize.heading)
            .offset(x: FormSpace.area)
        }
    }
}
