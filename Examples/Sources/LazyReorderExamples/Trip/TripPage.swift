import LazyReorder
import SwiftUI

/// Four days in Lisbon, planned the evening before. The times of a day follow the order of its entries, what may go where
/// follows the times, and the ground of each day is the light at the hours that are planned.
struct TripPage: View {
    @State private var planner = TripPlanner()
    @State private var notes = TripDragNotes()
    @State private var reasons = RefusalReasons<TripGroup.ID>()
    @FocusState private var focus: TripFocus?

    var body: some View {
        GeometryReader { area in
            let ideasWidth = Self.ideasWidth(inPageOfWidth: area.size.width)
            VStack(spacing: 0) {
                TripHeader(planner: planner, ideasWidth: ideasWidth, focus: $focus)
                lists(planWidth: area.size.width - ideasWidth, ideasWidth: ideasWidth)
                TripFooter(planner: planner, notes: notes, reasons: reasons)
            }
        }
        .background(TripInk.ground.color)
        .undoShortcuts(
            undo: planner.undoStack.canUndo ? { planner.undo() } : nil, redo: planner.undoStack.canRedo ? { planner.redo() } : nil,
            isEditingText: focus == .search
        )
    }

    private static func ideasWidth(inPageOfWidth width: CGFloat) -> CGFloat { min(max(width * 0.32, 288), 420) }

    /// One container around both lists, so that an entry goes from any group to any other.
    private func lists(planWidth: CGFloat, ideasWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            TripPlanList(planner: planner, notes: notes, reasons: reasons, showsTips: planWidth > 980, select: select)
                .frame(width: planWidth)
            TripIdeasList(planner: planner, notes: notes, select: select)
                .frame(width: ideasWidth)
        }
        .lazyReorderContainer(for: TripEntry.self, in: planner.groups.map(\.id)) { move in
            planner.drop(move)
        } allowsMove: { entry, move in
            reasons.allowsMove(
                intoGroupID: move.destination.groupID, notingRefusalReason: TripRules.refusalReason(for: entry, move, in: planner.groups)
            )
        } onDragChange: { drag in
            planner.isEntryHeld = drag.isInProgress
            notes.follow(drag, in: planner.groups)
            if !drag.isInProgress { reasons.forgetReasons() }
        } preview: { entry, rowPicture in
            TripHeldTicket(entry: entry, rowPicture: rowPicture, layout: planner.rowLayout(of: entry.id), notes: notes)
        } dropLine: { line in
            TripDropThread(length: line.length, isInDay: planner.days.contains { $0.id == line.groupID }, notes: notes)
        }
        // The page shows with its own headings and words which group takes the entry.
        .lazyReorderStyle(
            dropLineThickness: 3, heldRowOpacityInList: 0.22, targetedGroupBackgroundColor: .clear,
            dropPulseColor: TripInk.paper.color, dropPulseCornerRadius: 0
        )
        .focusable()
        .focused($focus, equals: .lists)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: press)
    }

    private func select(_ entryID: TripEntry.ID) {
        planner.selectedEntryID = entryID
        focus = .lists
    }

    /// All that a drag does, for the selected entry.
    private func press(_ key: KeyPress) -> KeyPress.Result {
        let isOption = key.modifiers.contains(.option)
        switch key.key {
        case .upArrow, .downArrow:
            let steps = key.key == .upArrow ? -1 : 1
            if !isOption { planner.select(stepsDown: steps) } else if let id = planner.selectedEntryID { planner.step(id, by: steps) }
        case .leftArrow: planner.selectInOtherList(isPlan: true)
        case .rightArrow: planner.selectInOtherList(isPlan: false)
        case .delete, "0":
            guard let id = planner.selectedEntryID else { return .ignored }
            planner.sendBackToIdeas(id)
        default:
            guard let id = planner.selectedEntryID, key.modifiers.isEmpty,
                  let day = planner.days.first(where: { String($0.day?.number ?? 0) == key.characters })
            else { return .ignored }
            planner.send(id, toGroupID: day.id)
        }
        return .handled
    }
}

/// What has the keyboard.
enum TripFocus: Hashable { case lists, search }

#Preview {
    TripPage().frame(width: 1_050, height: 800).preferredColorScheme(.dark)
}
