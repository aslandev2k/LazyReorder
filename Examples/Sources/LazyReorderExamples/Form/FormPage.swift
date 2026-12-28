import LazyReorder
import SwiftUI

/// A form that is put together from questions: the library of questions, the form in its sections, and the form as a
/// visitor sees it.
struct FormPage: View {
    @State private var editor = FormEditor()
    @State private var refusals = RefusalReasons<FormGroupID>()
    @State private var drag = FormDragState()
    @State private var showsHelp = false
    @FocusState private var focus: FormFocus?

    var body: some View {
        GeometryReader { geometry in
            let columns = FormColumns(pageWidth: geometry.size.width)
            VStack(spacing: 0) {
                FormHeader(editor: editor, margin: columns.margin, showsHelp: $showsHelp, focus: $focus)
                HStack(alignment: .top, spacing: FormSpace.area) {
                    lists(columns)
                    FormVisitorView(questionnaire: editor.questionnaire, focus: $focus)
                        .frame(width: columns.visitorWidth)
                        // It ends where the lists end.
                        .padding(.bottom, FormSize.message)
                }
                .padding(.horizontal, columns.margin)
            }
        }
        .background(FormColor.ground)
        .overlay { if showsHelp { FormHelp { showsHelp = false } } }
        .undoShortcuts(
            undo: editor.canUndo && !showsHelp ? { editor.keepingFocus($focus) { editor.undo() } } : nil,
            redo: editor.canRedo && !showsHelp ? { editor.keepingFocus($focus) { editor.redo() } } : nil,
            isEditingText: focus?.isTextField ?? false
        )
    }

    /// Both lists in one container. What the drag does with a group or a row is read by the small views of
    /// `FormDragMarks`, so that this one stays as it is while a block is held.
    private func lists(_ columns: FormColumns) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: FormSpace.area) {
                FormBank(editor: editor, drag: drag, refusals: refusals, focus: $focus).frame(width: columns.bankWidth)
                FormSections(editor: editor, drag: drag, refusals: refusals, focus: $focus).frame(width: columns.formWidth)
            }
            FormMessage(editor: editor, drag: drag, focus: $focus)
        }
        .lazyReorderContainer(
            for: FormBlock.self, in: editor.questionnaire.groups.map(\.id), isEnabled: !editor.isFormLocked, showsDropPulse: false
        ) { move in
            editor.keepingFocus($focus) { editor.perform(move) }
        } allowsMove: { _, move in
            refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: editor.refusalReason(for: move))
        } onDragChange: { change in
            if change.event == .began { drag.takingGroupIDs = editor.groupIDsWithRoom(forBlockID: change.itemID) }
            if !change.isInProgress {
                drag.takingGroupIDs = nil
                refusals.forgetReasons()
            }
        } preview: { block, rowPicture in
            FormHeldBlock(
                block: block, rowPicture: rowPicture, isFromBank: editor.questionnaire.place(ofBlockID: block.id)?.groupID == .bank,
                isSelected: editor.selectedBlockID == block.id, drag: drag
            )
        } dropLine: { line in
            FormDropLine(length: line.length, isInBank: line.groupID == .bank)
        }
        // The marks of the groups say who takes the block, so LazyReorder's own background is off.
        .lazyReorderStyle(heldRowOpacityInList: 0.3, targetedGroupBackgroundColor: .clear)
        // After the container: a list under it still scrolls.
        .disabled(editor.isFormLocked)
        .onPreferenceChange(FormShownRefusal.self) { drag.refusalReason = $0 }
        .background(alignment: .topLeading) { FormKeys(editor: editor, focus: $focus) }
    }
}

#Preview {
    FormPage().frame(width: 1_100, height: 720).preferredColorScheme(.dark)
}
