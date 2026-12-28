import LazyReorder
import SwiftUI

/// A form that is put together from blocks: the box of questions, the form in its sections, the form as a tower, and
/// the form as a visitor sees it.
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
                FormHeader(editor: editor, showsHelp: $showsHelp, focus: $focus)
                HStack(spacing: 0) {
                    lists(columns)
                    FormTower(questionnaire: editor.questionnaire, selectedBlockID: editor.selectedBlockID) { blockID in
                        editor.select(blockID)
                        editor.show(blockID)
                        focus = .lists
                    }
                    .frame(width: columns.towerWidth)
                    FormVisitorView(questionnaire: editor.questionnaire, focus: $focus)
                        .frame(width: columns.visitorWidth)
                        .padding(.leading, 8)
                        .padding(.trailing, FormColumns.margin)
                }
                FormGroundSlab(editor: editor)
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
        HStack(spacing: 0) {
            FormBank(editor: editor, refusals: refusals, drag: drag, focus: $focus)
                .frame(width: columns.bankWidth)
            FormSections(editor: editor, refusals: refusals, drag: drag, focus: $focus)
                .frame(maxWidth: .infinity)
        }
        .lazyReorderContainer(
            for: FormBlock.self, in: editor.questionnaire.groups.map(\.id), isEnabled: !editor.isPreviewOnly, showsDropPulse: false
        ) { move in
            editor.keepingFocus($focus) { editor.perform(move) }
        } allowsMove: { _, move in
            refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: editor.refusalReason(for: move))
        } onDragChange: { change in
            if change.event == .began { drag.takingGroupIDs = editor.groupIDsWithRoom(forBlockID: change.itemID) }
            if !change.isInProgress {
                drag.takingGroupIDs = []
                refusals.forgetReasons()
            }
        } preview: { block, rowPicture in
            FormHeldBlock(
                block: block, rowPicture: rowPicture, isFromBank: editor.questionnaire.place(ofBlockID: block.id)?.groupID == .bank,
                blockNotchedIntoIt: editor.questionnaire.blockNotched(intoBlockID: block.id)
            )
        }
        // The marks of the sections say who takes the block, so the library's own background is off.
        .lazyReorderStyle(
            dropLineColor: FormColor.bone, dropLineThickness: 6, heldRowOpacityInList: 0.25, targetedGroupBackgroundColor: .clear
        )
        // After the container: a list under it still scrolls.
        .disabled(editor.isPreviewOnly)
        .background(alignment: .topLeading) { FormKeys(editor: editor, focus: $focus) }
    }
}

#Preview {
    FormPage().frame(width: 1_100, height: 720).preferredColorScheme(.dark)
}
