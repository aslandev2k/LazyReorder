import LazyReorder
import SwiftUI

/// Planning the next sprints from a backlog, drawn as a blueprint: the sprints at the left, the backlog by epic at the
/// right, and the capacity of each sprint as a dimension line, to scale.
struct SprintPage: View {
    @State private var planner = SprintPlanner()
    @State private var isShowingWhatToTry = false
    @FocusState private var isPlanFocused: Bool
    @FocusState private var isSearching: Bool

    var body: some View {
        GeometryReader { geometry in
            sheet(SprintLayout(pageSize: geometry.size))
        }
        .undoShortcuts(
            undo: planner.canUndo ? { planner.undo() } : nil, redo: planner.canRedo ? { planner.redo() } : nil, isEditingText: isSearching
        )
    }

    private func sheet(_ layout: SprintLayout) -> some View {
        ZStack(alignment: .topLeading) {
            SprintSheet(layout: layout)
            header(layout)
            captions(layout)
            plan(layout)
            noteLine(layout)
            SprintTitleBlock(planner: planner, pointWidth: pointWidth(layout))
                .frame(width: layout.titleBlock.width)
                .offset(x: layout.titleBlock.minX, y: layout.titleBlock.minY)
            if isShowingWhatToTry {
                SprintWhatToTry()
                    .frame(width: layout.backlogList.width)
                    .offset(x: layout.backlogList.minX, y: SprintLayout.headerBottom)
            }
        }
    }

    // MARK: The two lists

    /// One container around both lists, so that an issue goes from any group to any other.
    private func plan(_ layout: SprintLayout) -> some View {
        let pointWidth = self.pointWidth(layout)
        return HStack(alignment: .top, spacing: 20) {
            SprintGroupList(
                planner: planner, isBacklog: false, size: layout.sprintList.size, origin: layout.sprintList.origin, pointWidth: pointWidth
            )
            SprintGroupList(
                planner: planner, isBacklog: true, size: layout.backlogList.size, origin: layout.backlogList.origin, pointWidth: pointWidth
            )
        }
        .lazyReorderContainer(for: SprintIssue.self, in: planner.plan.groups.map(\.id)) { move in
            planner.perform(move)
        } allowsMove: { _, move in
            planner.refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: planner.refusalReason(for: move))
        } onDragChange: { drag in
            planner.follow(drag)
        } preview: { issue, rowPicture in
            SprintHeldIssue(planner: planner, issue: issue, pointWidth: pointWidth, rowPicture: rowPicture)
        } dropLine: { line in
            SprintDropLine(length: line.length)
        }
        // The headings draw by themselves what the held issue may do there, so the library's background is off.
        .lazyReorderStyle(
            heldRowOpacityInList: 0.25, targetedGroupBackgroundColor: .clear, dropPulseColor: SprintInk.chalk, dropPulseCornerRadius: 0
        )
        .lazyReorderHeadingBehavior(opensGroupAfter: .milliseconds(700))
        .focusable()
        .focused($isPlanFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow], phases: [.down, .repeat], action: press)
        .onChange(of: planner.rowClickCount) { isPlanFocused = true }
        .offset(x: layout.sprintList.minX, y: layout.sprintList.minY)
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

    private func pointWidth(_ layout: SprintLayout) -> CGFloat {
        SprintCapacityLine.pointWidth(for: planner.plan, width: layout.sprintList.width - 30)
    }

    // MARK: Around the lists

    /// The title may reach up under the title bar of the window. What can be clicked stays below it.
    private func header(_ layout: SprintLayout) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            Text("SPRINT PLAN")
                .font(SprintType.heading(64))
                .foregroundStyle(SprintInk.chalk)
                .fixedSize()
                // The type stands on the line of the buttons.
                .alignmentGuide(.bottom) { $0[.firstTextBaseline] }
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 10)
            VStack(alignment: .trailing, spacing: 8) {
                Text("Thu 5 Mar 2026").font(SprintType.measure(11.5)).foregroundStyle(SprintInk.note)
                HStack(spacing: 10) {
                    SprintSearchField(planner: planner, isSearching: $isSearching)
                    HStack(spacing: -1) {
                        Button("Undo", action: planner.undo).disabled(!planner.canUndo).help("Command-Z")
                        Button("Redo", action: planner.redo).disabled(!planner.canRedo).help("Shift-Command-Z")
                        Button("Start over", action: planner.startOver)
                    }
                    Button("What to try") { isShowingWhatToTry.toggle() }.buttonStyle(SprintButtonStyle(isOn: isShowingWhatToTry))
                }
                .buttonStyle(SprintButtonStyle())
            }
        }
        .padding(.horizontal, 30)
        .frame(width: layout.pageSize.width, height: 100, alignment: .bottom)
    }

    private func captions(_ layout: SprintLayout) -> some View {
        HStack(spacing: 20) {
            HStack(spacing: 6) {
                Text("Sprints, the earliest first")
                Spacer(minLength: 0)
                Rectangle().fill(SprintInk.note.opacity(0.62)).frame(width: 20, height: 10)
                Text("done").padding(.trailing, 8)
                SprintHatch(epic: .offline).stroke(SprintInk.note, lineWidth: 0.75).frame(width: 20, height: 10).clipped()
                    .overlay { Rectangle().strokeBorder(SprintInk.note, lineWidth: 1) }
                Text("open")
            }
            .padding(.leading, 20)
            .padding(.trailing, 10)
            .frame(width: layout.sprintList.width)
            Text("Backlog by epic").padding(.leading, 20).frame(width: layout.backlogList.width, alignment: .leading)
        }
        .font(SprintType.measure(11.5))
        .foregroundStyle(SprintInk.note)
        .frame(height: 30)
        .offset(x: layout.sprintList.minX, y: 100)
    }

    private func noteLine(_ layout: SprintLayout) -> some View {
        HStack(spacing: 8) {
            if planner.note.isRefusal {
                Text("!").foregroundStyle(SprintInk.ground).frame(width: 18, height: 18).background(SprintInk.redPencil)
            }
            LastActionText(message: planner.note.text)
        }
        .font(SprintType.lettering(14))
        .foregroundStyle(planner.note.isRefusal ? SprintInk.redPencil : SprintInk.chalk)
        .padding(.leading, 20)
        .frame(width: layout.sprintList.width, height: 40, alignment: .leading)
        .offset(x: layout.sprintList.minX, y: layout.noteLineY)
    }
}

/// Return selects the next issue that is found. The others grow faint and stay where they are: the order is the plan.
private struct SprintSearchField: View {
    @Bindable var planner: SprintPlanner
    let isSearching: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 6) {
            TextField("Find an issue", text: $planner.searchText)
                .textFieldStyle(.plain)
                .font(SprintType.lettering(13))
                .foregroundStyle(SprintInk.chalk)
                .focused(isSearching)
                .onSubmit { planner.selectNextFound() }
            if !planner.searchText.isEmpty {
                Text("\(planner.foundIssueIDs.count)").font(SprintType.measure(11.5, .bold)).foregroundStyle(SprintInk.note)
                    .help("Return goes to the next one")
            }
        }
        .padding(.horizontal, 10)
        .frame(width: 160, height: 30)
        .background(SprintInk.margin)
        .overlay { Rectangle().strokeBorder(isSearching.wrappedValue ? SprintInk.chalk : SprintInk.line, lineWidth: 1) }
    }
}

private struct SprintWhatToTry: View {
    private static let steps = [
        "Open Sprint 25. It is 3 points over: drag FT-232 to the heading of Sprint 26.",
        "Hold another issue on that heading for a moment: the sprint opens.",
        "Drag FT-226 above FT-224, which has to be finished first.",
        "Drag FT-251 to a sprint. It needs an estimate first: click its box.",
        "Select an issue. Option and the arrows move it, a right click has a menu.",
        "Complete Sprint 24, then take it back with Command-Z.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("WHAT TO TRY").font(SprintType.heading(22))
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(index + 1)").font(SprintType.measure(11.5, .bold)).frame(width: 20, alignment: .leading)
                    Text(step).font(SprintType.lettering(14)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .foregroundStyle(SprintInk.ground)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SprintInk.chalk)
    }
}

#Preview {
    SprintPage().frame(width: 1_050, height: 800)
}
