import LazyReorder
import SwiftUI

/// Support desk: 10,000 requests on a departures board, and five people as the gates they go to.
///
/// One container goes around all six lists. What a drag changes on screen is read by small views in `background` and
/// `overlay`, never by a view that holds a list.
struct SupportPage: View {
    @State private var desk = SupportDeskModel()
    @State private var drag = SupportDragState()
    @State private var refusals = RefusalReasons<SupportListID>()
    @State private var builtRows = SupportBuiltRowCounter()
    @FocusState private var isDeskFocused: Bool
    @FocusState private var isSearching: Bool

    var body: some View {
        GeometryReader { page in
            let gatesWidth = min(max(page.size.width * 0.41, 360), 640).rounded()
            HStack(spacing: 0) {
                SupportBoard(
                    size: CGSize(width: page.size.width - gatesWidth, height: page.size.height), desk: desk, drag: drag, builtRows: builtRows, isSearching: $isSearching,
                    endSearch: { isDeskFocused = true }
                )
                gates(size: CGSize(width: gatesWidth, height: page.size.height))
            }
            .lazyReorderContainer(for: SupportRequest.self, in: desk.listIDs) { move in
                desk.drop(move)
            } allowsMove: { request, move in
                refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: desk.refusalReason(for: request, movedBy: move))
            } onDragChange: { change in
                dragChanged(change)
            } preview: { request in
                SupportBoardingPass(request: request, drag: drag)
            }
            .lazyReorderStyle(dropLineThickness: 4, heldRowOpacityInList: 0.25, targetedGroupBackgroundColor: .clear, dropPulseCornerRadius: 0)
        }
        .background(SupportPaint.rail.color)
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

    private func gates(size: CGSize) -> some View {
        let spacing: CGFloat = 3
        let height = (size.height - spacing * CGFloat(desk.people.count - 1)) / CGFloat(desk.people.count)
        return VStack(spacing: spacing) {
            ForEach(desk.people) { person in
                SupportGateSign(
                    person: person, requests: desk.shownRequests[.person(person.id)] ?? [], size: CGSize(width: size.width, height: height),
                    desk: desk, drag: drag, refusals: refusals
                )
            }
        }
    }

    private func dragChanged(_ change: LazyReorderDrag<SupportRequest.ID, SupportListID>) {
        desk.dragChanged(change)
        drag.note(change, in: desk.store)
        builtRows.noteDrag(isInProgress: change.isInProgress)
        if change.event == .began { isDeskFocused = true }
        if !change.isInProgress { refusals.forgetReasons() }
    }

    /// The keys of the lists. A key that is typed into the search field comes by here too, and is the field's.
    private func keyPressed(_ press: KeyPress) -> KeyPress.Result {
        guard !isSearching, press.modifiers.isDisjoint(with: [.command, .control]) else { return .ignored }
        switch press.key {
        case .upArrow: press.modifiers.contains(.option) ? desk.moveSelected(stepsForward: -1) : desk.selectNext(stepsForward: -1)
        case .downArrow: press.modifiers.contains(.option) ? desk.moveSelected(stepsForward: 1) : desk.selectNext(stepsForward: 1)
        case .leftArrow: desk.selectInNextList(listsForward: -1)
        case .rightArrow: desk.selectInNextList(listsForward: 1)
        default:
            guard press.phase == .down, let selectedID = desk.selectedID, let digit = Int(press.characters), 0...desk.people.count ~= digit
            else { return .ignored }
            desk.send(selectedID, to: digit == 0 ? .queue : .person(digit))
        }
        return .handled
    }
}

#Preview {
    SupportPage().frame(width: 1_050, height: 800).preferredColorScheme(.dark)
}
