import AppKit
import LazyReorder
import SwiftUI

/// Planning the next sprints, at a planner's desk in the evening: the sprints at the left as chapters, each with a bar
/// that its issues fill, and at the right the drawer with all that is not planned yet.
struct SprintPage: View {
    @State private var planner = SprintPlanner()
    @State private var isShowingWhatToTry = false
    @FocusState private var isPlanFocused: Bool
    @FocusState private var isSearching: Bool

    var body: some View {
        GeometryReader { geometry in
            desk(SprintLayout(pageSize: geometry.size))
        }
        .undoShortcuts(
            undo: planner.canUndo ? { planner.undo() } : nil, redo: planner.canRedo ? { planner.redo() } : nil, isEditingText: isSearching
        )
    }

    private func desk(_ layout: SprintLayout) -> some View {
        ZStack(alignment: .topLeading) {
            SprintDesk(layout: layout)
            // The title may reach up under the title bar of the window. What can be clicked stays below it.
            SprintHeader(planner: planner, isSearching: $isSearching)
                .padding(.horizontal, layout.margin)
            SprintBacklogTitle(planner: planner)
                .frame(width: layout.backlogList.width, height: SprintLayout.controlHeight)
                .offset(x: layout.backlogList.minX, y: layout.drawer.minY + SprintSpace.inset)
            plan(layout)
            if isShowingWhatToTry {
                SprintWhatToTry { isShowingWhatToTry = false }
                    .padding(.trailing, layout.margin)
                    .frame(width: layout.pageSize.width, height: layout.drawer.maxY, alignment: .bottomTrailing)
            }
            SprintNoteBar(planner: planner, isShowingWhatToTry: $isShowingWhatToTry)
                .padding(.horizontal, layout.margin)
                .offset(y: layout.drawer.maxY)
        }
    }

    /// One container around both lists, so that an issue goes from any group to any other.
    private func plan(_ layout: SprintLayout) -> some View {
        HStack(alignment: .top, spacing: layout.backlogList.minX - layout.sprintList.maxX - 2 * SprintSpace.pair) {
            SprintGroupList(planner: planner, isBacklog: false, size: layout.sprintList.size)
            SprintGroupList(planner: planner, isBacklog: true, size: layout.backlogList.size)
                .padding(.top, layout.backlogList.minY - layout.sprintList.minY)
        }
        .lazyReorderContainer(for: SprintIssue.self, in: planner.plan.groups.map(\.id)) { move in
            planner.perform(move)
        } allowsMove: { _, move in
            planner.refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: planner.refusalReason(for: move))
        } onDragChange: { drag in
            planner.follow(drag)
        } preview: { _, rowPicture in
            SprintHeldIssue(planner: planner, rowPicture: rowPicture)
        } dropLine: { _ in
            SprintDropLineStart()
        }
        // The headings show by themselves what the held issue may do there, so the library's background is off.
        .lazyReorderStyle(
            heldRowOpacityInList: 0.3, targetedGroupBackgroundColor: .clear, dropPulseColor: SprintColor.lamp,
            dropPulseCornerRadius: SprintCorner.card
        )
        .lazyReorderHeadingBehavior(opensGroupAfter: .milliseconds(700))
        .focusable()
        .focused($isPlanFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow], phases: [.down, .repeat], action: press)
        // Reached with a key it shows where one is: at the first issue, when none is selected yet.
        .onChange(of: isPlanFocused) {
            if isPlanFocused, planner.selectedIssueID == nil, NSApp.currentEvent?.type == .keyDown { planner.selectNext(isLater: true) }
        }
        .onChange(of: planner.rowClickCount) { isPlanFocused = true }
        .offset(x: layout.sprintList.minX - SprintSpace.pair, y: layout.sprintList.minY)
    }

    /// Arrows select. With Option they move the selected issue: up and down in its group, left and right to the sprint
    /// before or after, and after the last sprint comes the backlog.
    private func press(_ press: KeyPress) -> KeyPress.Result {
        guard planner.heldIssue == nil else { return .ignored }
        let isLater = press.key == .downArrow || press.key == .rightArrow
        let isVertical = press.key == .downArrow || press.key == .upArrow
        if press.modifiers.contains(.option) {
            guard let issueID = planner.selectedIssueID else { return .ignored }
            if isVertical { planner.move(issueID, stepsForwardInGroup: isLater ? 1 : -1) } else { planner.moveToNextGroup(issueID, isLater: isLater) }
        } else if isVertical {
            planner.selectNext(isLater: isLater)
        } else {
            planner.selectInOtherList(isBacklog: isLater)
        }
        return .handled
    }
}

/// The front of the drawer.
private struct SprintBacklogTitle: View {
    let planner: SprintPlanner

    var body: some View {
        let count = planner.plan.groups.filter(\.id.isBacklog).reduce(0) { $0 + $1.issues.count }
        HStack(alignment: .firstTextBaseline, spacing: SprintSpace.cards) {
            Text("Backlog").font(SprintType.section).foregroundStyle(SprintColor.text).accessibilityAddTraits(.isHeader)
            Text(count == 0 ? "Everything is planned" : "\(SprintWords.issues(count)) not planned yet")
                .font(SprintType.text).foregroundStyle(SprintColor.quietText)
            Spacer(minLength: 0)
        }
        .sprintTextInsets()
    }
}

#Preview {
    SprintPage().frame(width: 1_050, height: 800)
}
