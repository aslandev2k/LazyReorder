import LazyReorder
import SwiftUI

/// The heading of a sprint, which stays in view over its rows. It takes a held issue while the sprint is closed or empty.
struct SprintHeading: View {
    let planner: SprintPlanner
    let sprint: Sprint
    let issues: [SprintIssue]
    let pointWidth: CGFloat
    /// Where a heading that stays in view stands on the page, for the squares behind it.
    let pinnedOrigin: CGPoint
    let isOpenedByDrag: Bool

    private var groupID: SprintGroupID { .sprint(sprint.id) }
    /// What is over takes less room, and leaves more to what is planned.
    private var isCompleted: Bool { sprint.state == .completed }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                SprintOpenButton(planner: planner, groupID: groupID, title: sprint.name, titleSize: isCompleted ? 22 : 30, isOpenedByDrag: isOpenedByDrag)
                stamp
                Text(sprint.dates).font(SprintType.measure(11.5)).foregroundStyle(SprintInk.note)
                Spacer(minLength: 0)
                if isCompleted {
                    Text("\(issues.reduce(0) { $0 + ($1.points ?? 0) }) of \(sprint.capacity) pt")
                        .font(SprintType.measure(11.5)).foregroundStyle(SprintInk.note)
                }
                if sprint.state == .active, let next = planner.sprintToComplete?.next {
                    Button("Complete sprint") { planner.completeActiveSprint() }
                        .buttonStyle(SprintButtonStyle(height: 24))
                        .help("Open issues go on to \(next.name)")
                }
            }
            .frame(height: 40)
            .overlay { SprintRefusalText(planner: planner, groupID: groupID) }
            SprintHeadingCapacity(planner: planner, sprint: sprint, issues: issues, pointWidth: pointWidth)
                .padding(.leading, 20)
        }
        .padding(.trailing, 10)
        .frame(height: isCompleted ? 60 : 100, alignment: .top)
        .background { SprintGrid(origin: pinnedOrigin) }
        .overlay(alignment: .top) { Rectangle().fill(SprintInk.chalk.opacity(sprint.state == .active ? 1 : 0.55)).frame(height: sprint.state == .active ? 2 : 1) }
        .overlay { SprintGroupMarks(planner: planner, groupID: groupID) }
        .takesClicksOverRows()
    }

    private var stamp: some View {
        let isActive = sprint.state == .active
        return Text(sprint.state.rawValue.uppercased())
            .font(SprintType.measure(10, .bold))
            .kerning(1)
            .foregroundStyle(isActive ? SprintInk.ground : SprintInk.note)
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(isActive ? SprintInk.chalk : .clear)
            .overlay { Rectangle().strokeBorder(isActive ? SprintInk.chalk : SprintInk.line, lineWidth: 1) }
    }
}

extension View {
    /// A heading that stays in view lies over rows. Its empty parts would let a click through, to a row nobody sees.
    fileprivate func takesClicksOverRows() -> some View { contentShape(Rectangle()).onTapGesture {} }
}

/// The capacity line of one sprint. Of all the heading only this is evaluated while an issue is held.
private struct SprintHeadingCapacity: View {
    let planner: SprintPlanner
    let sprint: Sprint
    let issues: [SprintIssue]
    let pointWidth: CGFloat

    var body: some View {
        LazyReorderGroupReader(of: SprintGroupID.sprint(sprint.id)) { group in
            let held = planner.heldIssue
            let isFromHere = held.map { held in issues.contains { $0.id == held.id } } ?? false
            // A sprint that is complete adds nothing up: it takes no issue, whatever its points.
            let isAdding = held != nil && !isFromHere && group.isTargeted && sprint.state != .completed
            SprintCapacityLine(
                sprintName: sprint.name,
                reading: SprintCapacityReading(
                    plannedPoints: issues.reduce(0) { $0 + ($1.points ?? 0) }, addedPoints: isAdding ? held?.points : nil, capacity: sprint.capacity
                ),
                issues: issues, pointWidth: pointWidth, heldIssue: isAdding || isFromHere ? held : nil,
                selectedIssueID: planner.selectedIssueID, isRefused: isAdding && !group.acceptsHeldItem, isCompact: sprint.state == .completed
            )
        }
    }
}

/// The heading of an epic of the backlog.
struct SprintEpicHeading: View {
    let planner: SprintPlanner
    let epic: SprintEpic
    let issues: [SprintIssue]
    let pinnedOrigin: CGPoint
    let isOpenedByDrag: Bool

    private var groupID: SprintGroupID { .backlog(epic) }

    var body: some View {
        HStack(spacing: 10) {
            SprintOpenButton(planner: planner, groupID: groupID, title: epic.rawValue, titleSize: 22, isOpenedByDrag: isOpenedByDrag)
            Spacer(minLength: 0)
            Text(issues.isEmpty ? "all planned" : "\(issues.count) \(issues.count == 1 ? "issue" : "issues"), \(issues.reduce(0) { $0 + ($1.points ?? 0) }) pt")
                .font(SprintType.measure(11.5)).foregroundStyle(SprintInk.note)
            SprintEpicSwatch(epic: epic).frame(width: 40, height: 16)
                .overlay { Rectangle().strokeBorder(SprintInk.pencil(for: epic), lineWidth: 1) }
        }
        .overlay { SprintRefusalText(planner: planner, groupID: groupID) }
        .padding(.trailing, 10)
        .frame(height: 40)
        .background { SprintGrid(origin: pinnedOrigin) }
        .overlay(alignment: .top) { Rectangle().fill(SprintInk.chalk.opacity(0.55)).frame(height: 1) }
        .overlay { SprintGroupMarks(planner: planner, groupID: groupID) }
        .takesClicksOverRows()
    }
}

/// The name of a group, with an arrow that opens and closes it. Held long enough over it, an issue opens it too.
private struct SprintOpenButton: View {
    let planner: SprintPlanner
    let groupID: SprintGroupID
    let title: String
    let titleSize: CGFloat
    let isOpenedByDrag: Bool
    @State private var isHovered = false

    var body: some View {
        let isOpen = planner.openGroupIDs.contains(groupID)
        Button {
            if isOpen { planner.openGroupIDs.remove(groupID) } else { planner.openGroupIDs.insert(groupID) }
        } label: {
            HStack(spacing: 0) {
                SprintArrowHead(pointsTo: .trailing)
                    .fill(isHovered ? SprintInk.chalk : SprintInk.note)
                    .frame(width: 9, height: 9)
                    .rotationEffect(.degrees(isOpen || isOpenedByDrag ? 90 : 0))
                    .frame(width: 20)
                Text(title.uppercased())
                    .font(SprintType.heading(titleSize))
                    .foregroundStyle(SprintInk.chalk)
                    .lineLimit(1)
                    .fixedSize()
                    // DIN Condensed stands high in its line.
                    .offset(y: titleSize * 0.14)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(isOpen ? "Close \(title)" : "Open \(title)")
        .accessibilityLabel(title)
        .accessibilityValue(isOpen ? "open" : "closed")
    }
}

/// Why the group under the pointer refuses the held issue, in red pencil over the first line of its heading, which is
/// in view wherever in the group the pointer is.
private struct SprintRefusalText: View {
    let planner: SprintPlanner
    let groupID: SprintGroupID

    var body: some View {
        RefusalReasonReader(of: groupID, in: planner.refusals) { reason in
            HStack(spacing: 8) {
                Text("!").font(SprintType.lettering(13)).foregroundStyle(SprintInk.ground)
                    .frame(width: 18, height: 18).background(SprintInk.redPencil)
                Text(reason).font(SprintType.lettering(15)).foregroundStyle(SprintInk.redPencil).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(.leading, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(SprintInk.ground)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(reason)
        }
    }
}

/// What the drag does with a group, drawn over its heading: crop marks where the held issue may go, a whole frame
/// where it would go now, and a revision cloud where it is refused.
private struct SprintGroupMarks: View {
    let planner: SprintPlanner
    let groupID: SprintGroupID

    var body: some View {
        LazyReorderGroupReader(of: groupID) { group in
            ZStack {
                if group.isTargeted, !group.acceptsHeldItem {
                    SprintRevisionCloud().stroke(SprintInk.redPencil, lineWidth: 1.5).padding(6)
                } else if group.isTargeted {
                    Rectangle().strokeBorder(SprintInk.chalk, lineWidth: 2)
                } else if group.acceptsHeldItem {
                    SprintCornerMarks(length: 8).stroke(SprintInk.chalk, lineWidth: 2).padding(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
