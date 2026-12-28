import LazyReorder
import SwiftUI

/// Support desk: 10,000 requests that wait, and the five people who can help. Where there is room there is light, and
/// while a request is held it goes on for those who can take it.
///
/// One container goes around all six lists. What a drag changes on screen is read by small views in `background` and
/// `overlay`, never by a view that holds a list.
struct SupportPage: View {
    @State private var desk: SupportDeskModel
    @State private var drag = SupportDragState()
    @State private var refusals = RefusalReasons<SupportListID>()
    @State private var builtRows = SupportBuiltRowCounter()
    @State private var showsNotes = false
    @FocusState private var isDeskFocused: Bool
    @FocusState private var isSearching: Bool

    init(refusalShowDuration: Duration = SupportDeskModel.refusalShowDuration) {
        _desk = State(initialValue: SupportDeskModel(refusalShowDuration: refusalShowDuration))
    }

    var body: some View {
        GeometryReader { page in
            let layout = SupportPageLayout(size: page.size)
            HStack(alignment: .top, spacing: SupportSpace.card) {
                SupportQueue(
                    layout: layout, desk: desk, drag: drag, builtRows: builtRows, isSearching: $isSearching, showsNotes: $showsNotes,
                    endSearch: { isDeskFocused = true }
                )
                SupportPeople(layout: layout, desk: desk, drag: drag, refusals: refusals)
            }
            .padding(.leading, layout.leadingSpace - SupportSpace.card)
            .padding(.top, layout.margin)
            .frame(width: page.size.width, height: page.size.height, alignment: .topLeading)
            .lazyReorderContainer(for: SupportRequest.self, in: desk.listIDs) { move in
                desk.drop(move)
            } allowsMove: { request, move in
                refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: desk.refusalReason(for: request, movedBy: move))
            } onDragChange: { change in
                dragChanged(change)
            } preview: { request in
                SupportHeldRequest(request: request, isNarrow: layout.isNarrow, desk: desk, drag: drag, refusals: refusals)
            }
            .lazyReorderStyle(
                dropLineColor: SupportPaint.lamp, dropLineThickness: 2, heldRowOpacityInList: 0.25, targetedGroupBackgroundColor: .clear,
                dropPulseColor: SupportPaint.lamp, dropPulseCornerRadius: SupportCorner.control
            )
        }
        .background(LinearGradient(colors: [SupportPaint.upperDesk, SupportPaint.desk], startPoint: .top, endPoint: .center))
        .focusable()
        .focused($isDeskFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: keyPressed)
        .undoShortcuts(
            undo: desk.undoStack.canUndo ? { desk.undo() } : nil, redo: desk.undoStack.canRedo ? { desk.redo() } : nil, isEditingText: isSearching
        )
        .task {
            await desk.load()
            isDeskFocused = true
        }
    }

    private func dragChanged(_ change: LazyReorderDrag<SupportRequest.ID, SupportListID>) {
        desk.dragChanged(change)
        drag.note(change, in: desk.store)
        if change.event == .began {
            isDeskFocused = true
            // They would lie over the rows that the request can go between.
            showsNotes = false
        }
        if !change.isInProgress { refusals.forgetReasons() }
    }

    /// The keys of the lists. A key that is typed into the search field comes by here too, and is the field's.
    private func keyPressed(_ press: KeyPress) -> KeyPress.Result {
        guard !isSearching, press.modifiers.isDisjoint(with: [.command, .control]) else { return .ignored }
        /// The words of a refusal go at the key, before it does its work: that work may refuse anew.
        func handled(_ work: () -> Void) -> KeyPress.Result {
            desk.endRefusal()
            work()
            return .handled
        }
        switch press.key {
        case .upArrow: return handled { press.modifiers.contains(.option) ? desk.moveSelected(stepsForward: -1) : desk.selectNext(stepsForward: -1) }
        case .downArrow: return handled { press.modifiers.contains(.option) ? desk.moveSelected(stepsForward: 1) : desk.selectNext(stepsForward: 1) }
        case .leftArrow: return handled { desk.selectInNextList(listsForward: -1) }
        case .rightArrow: return handled { desk.selectInNextList(listsForward: 1) }
        case .escape where showsNotes: return handled { showsNotes = false }
        default:
            guard press.phase == .down, let selectedID = desk.selectedID, let digit = Int(press.characters), 0...desk.people.count ~= digit
            else { return .ignored }
            return handled { desk.send(selectedID, to: digit == 0 ? .queue : .person(digit)) }
        }
    }
}

#Preview {
    SupportPage().frame(width: 1_050, height: 800).preferredColorScheme(.dark)
}
