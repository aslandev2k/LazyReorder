import LazyReorder
import SwiftUI

/// The heading of a sprint, which stays in view over its cards. It takes a held issue while the sprint is closed or empty.
struct SprintHeading: View {
    let planner: SprintPlanner
    let sprint: Sprint
    let issues: [SprintIssue]
    let width: CGFloat
    let spaceAbove: CGFloat
    let isOpenedByDrag: Bool

    private var groupID: SprintGroupID { .sprint(sprint.id) }
    /// What is over takes less room, and leaves more to what is planned.
    private var isCompleted: Bool { sprint.state == .completed }

    var body: some View {
        VStack(alignment: .leading, spacing: isCompleted ? SprintSpace.line : SprintSpace.pair) {
            HStack(alignment: .firstTextBaseline, spacing: SprintSpace.cards) {
                SprintOpenButton(planner: planner, groupID: groupID, title: sprint.name, isOpenedByDrag: isOpenedByDrag) {
                    Text(sprint.name).font(SprintType.section).foregroundStyle(isCompleted ? SprintColor.quietText : SprintColor.text)
                }
                Text(SprintWords.time(of: sprint, in: planner.plan))
                    .font(SprintType.text).foregroundStyle(SprintColor.quietText).lineLimit(1)
                Spacer(minLength: 0)
                SprintHeadingEnd(planner: planner, groupID: groupID) {
                    if sprint.state == .active, let next = planner.sprintToComplete?.next {
                        Button("Finish sprint") { planner.completeActiveSprint() }
                            .buttonStyle(SprintButtonStyle())
                            .sprintFocusRing()
                            .help("Finish \(sprint.name). What is not done goes on to \(next.name)")
                    } else if isCompleted {
                        Text("\(SprintWords.points(issues.reduce(0) { $0 + ($1.points ?? 0) })) done")
                            .font(SprintType.text).foregroundStyle(SprintColor.quietText)
                            .padding(.trailing, SprintSpace.inset)
                    }
                }
            }
            .padding(.leading, SprintSpace.beforeText)
            .frame(height: SprintLayout.controlHeight)
            SprintHeadingCapacity(planner: planner, sprint: sprint, issues: issues, width: width)
        }
        .sprintHeadingGround(
            planner: planner, groupID: groupID, spaceAbove: spaceAbove,
            showsCards: isOpenedByDrag || planner.openGroupIDs.contains(groupID) && !issues.isEmpty
        )
    }
}

extension View {
    /// What all headings have behind and over them. One that stays in view lies over cards: its empty parts would let a
    /// click through, to a card nobody sees.
    ///
    /// - Parameter showsCards: whether cards stand under it, also for the time of a drag. It is the heading itself that then
    ///   has more space at its end: so the next one keeps its size, and stands right with the cards and without them.
    fileprivate func sprintHeadingGround(planner: SprintPlanner, groupID: SprintGroupID, spaceAbove: CGFloat, showsCards: Bool) -> some View {
        // With the half that the first card has above it, an inset stands under the sentence of a sprint, and a pair under
        // the line of an epic, which is as high as a control and has air of its own.
        let spaceToCards = (groupID.isBacklog ? SprintSpace.pair : SprintSpace.inset) - SprintSpace.halfCards
        // Not beyond the end of the heading: the next one would lie over it.
        let lightReach = groupID.isBacklog ? 0 : SprintSpace.halfCards
        return background { SprintPlaceLight(groupID: groupID).padding(.horizontal, -SprintSpace.pair).padding(.vertical, -lightReach) }
            .overlay { SprintStepsBack(planner: planner, groupID: groupID) }
            .padding(.top, spaceAbove)
            .padding(.bottom, showsCards ? spaceToCards : SprintSpace.halfCards)
            // As wide as the light, which reaches out of the column.
            .background { (groupID.isBacklog ? SprintColor.drawer : SprintColor.ground).padding(.horizontal, -SprintSpace.pair) }
            .contentShape(Rectangle())
            .onTapGesture {}
    }
}

/// The bar of one sprint with its sentence. Of all the heading only this is evaluated while an issue is held.
private struct SprintHeadingCapacity: View {
    let planner: SprintPlanner
    let sprint: Sprint
    let issues: [SprintIssue]
    let width: CGFloat
    @State private var hoveredIssueID: SprintIssue.ID?

    var body: some View {
        LazyReorderGroupReader(of: SprintGroupID.sprint(sprint.id)) { group in
            let held = planner.heldIssue
            let isFromHere = held.map { held in issues.contains { $0.id == held.id } } ?? false
            // A sprint that is finished adds nothing up: it takes no issue, whatever its points.
            let isAdding = held != nil && !isFromHere && group.isTargeted && sprint.state != .completed
            let reading = SprintCapacityReading(
                sprintName: sprint.name, plannedPoints: issues.reduce(0) { $0 + ($1.points ?? 0) }, addedPoints: isAdding ? held?.points : nil, capacity: sprint.capacity
            )
            VStack(alignment: .leading, spacing: SprintSpace.pair) {
                SprintCapacityBar(
                    planner: planner, issues: issues, capacity: sprint.capacity, width: width, height: sprint.state == .completed ? 4 : 24,
                    addedIssue: isAdding && held?.points != nil ? held : nil, takenIssueID: isFromHere ? held?.id : nil,
                    isRefused: !group.acceptsHeldItem, hoveredIssueID: $hoveredIssueID
                )
                if sprint.state != .completed { sentence(reading).sprintTextInsets() }
            }
            .accessibilityElement(children: .ignore)
            // All in the label: macOS tells no value of an element that is no control.
            .accessibilityLabel(sprint.state == .completed ? "\(sprint.name): \(reading.amountText)" : reading.spokenText)
        }
    }

    /// How much room is left. While the pointer is on a piece of the bar, what that piece is.
    @ViewBuilder private func sentence(_ reading: SprintCapacityReading) -> some View {
        if planner.heldIssue == nil, let issue = issues.first(where: { $0.id == hoveredIssueID }) {
            Text("\(issue.firstName): \(issue.title), \(SprintWords.points(issue.points ?? 0))\(issue.isDone ? ", done" : "")")
                .font(SprintType.text).foregroundStyle(SprintColor.text).lineLimit(1)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: SprintSpace.inset) {
                Text(reading.roomText).foregroundStyle(reading.overrunPoints > 0 ? SprintColor.attention : SprintColor.text)
                Spacer(minLength: 0)
                Text(reading.amountText).foregroundStyle(SprintColor.quietText)
            }
            .font(SprintType.text)
            .lineLimit(1)
        }
    }
}

/// The heading of an epic of the backlog.
struct SprintEpicHeading: View {
    let planner: SprintPlanner
    let epic: SprintEpic
    let issues: [SprintIssue]
    let spaceAbove: CGFloat
    let isOpenedByDrag: Bool

    private var groupID: SprintGroupID { .backlog(epic) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SprintSpace.inset) {
            SprintOpenButton(planner: planner, groupID: groupID, title: epic.rawValue, isOpenedByDrag: isOpenedByDrag) {
                Text(epic.rawValue).font(SprintType.cardTitle).foregroundStyle(SprintColor.text)
                    .sprintHangingMark { SprintEpicDot(epic: epic) }
            }
            Spacer(minLength: 0)
            SprintHeadingEnd(planner: planner, groupID: groupID) {
                Text(issues.isEmpty ? "All planned" : "\(SprintWords.issues(issues.count)), \(SprintWords.points(issues.reduce(0) { $0 + ($1.points ?? 0) }))")
                    .font(SprintType.text).foregroundStyle(SprintColor.quietText)
                    .padding(.trailing, SprintSpace.inset)
            }
        }
        .padding(.leading, SprintSpace.beforeText)
        .frame(height: SprintLayout.controlHeight)
        .sprintHeadingGround(
            planner: planner, groupID: groupID, spaceAbove: spaceAbove,
            showsCards: isOpenedByDrag || planner.openGroupIDs.contains(groupID) && !issues.isEmpty
        )
    }
}

/// The color of an epic, the same dot wherever its name stands.
struct SprintEpicDot: View {
    let epic: SprintEpic

    var body: some View { Circle().fill(SprintColor.epic(epic)).frame(width: 8, height: 8) }
}

/// The name of a group, with an arrow after it that opens and closes it. Held long enough over it, an issue opens it too.
private struct SprintOpenButton<Label: View>: View {
    let planner: SprintPlanner
    let groupID: SprintGroupID
    let title: String
    let isOpenedByDrag: Bool
    @ViewBuilder let label: Label
    @State private var isHovered = false

    var body: some View {
        let isOpen = planner.openGroupIDs.contains(groupID)
        Button {
            if isOpen { planner.openGroupIDs.remove(groupID) } else { planner.openGroupIDs.insert(groupID) }
        } label: {
            // On the baseline of the name, so that what stands beside the button finds it.
            HStack(alignment: .firstTextBaseline, spacing: SprintSpace.pair) {
                label.lineLimit(1).fixedSize()
                Image(systemName: "chevron.right")
                    .font(SprintType.symbol)
                    .foregroundStyle(isHovered ? SprintColor.lamp : SprintColor.quietText)
                    .rotationEffect(.degrees(isOpen || isOpenedByDrag ? 90 : 0))
                    .frame(width: SprintSpace.cards)
            }
            // Its ground reaches out of the edges of the text, under the dot too.
            .padding(.leading, SprintSpace.beforeText)
            .padding(.trailing, SprintSpace.pair)
            .frame(height: SprintLayout.controlHeight)
            .background(SprintColor.raisedCard.opacity(isHovered ? 0.6 : 0), in: RoundedRectangle(cornerRadius: SprintCorner.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sprintFocusRing()
        .padding(.leading, -SprintSpace.beforeText)
        .padding(.trailing, -SprintSpace.pair)
        .onHover { isHovered = $0 }
        .help(isOpen ? "Close \(title)" : "Open \(title)")
        .accessibilityLabel(title)
        .accessibilityValue(isOpen ? "open" : "closed")
    }
}

// MARK: What a held issue may do here

/// The end of the first line of a heading, which is in view wherever in the group the pointer is. At rest it has a button
/// or a count. While an issue is held it says whether that may go here. Why it may not stands on the held card, which
/// could lie over any other place.
private struct SprintHeadingEnd<AtRest: View>: View {
    let planner: SprintPlanner
    let groupID: SprintGroupID
    @ViewBuilder let atRest: AtRest

    var body: some View {
        ZStack(alignment: Alignment(horizontal: .trailing, vertical: .firstTextBaseline)) {
            LazyReorderGroupReader(of: groupID) { group in
                atRest.opacity(group.acceptsHeldItem || group.isTargeted ? 0 : 1)
            }
            LazyReorderGroupReader(of: groupID) { group in
                if group.acceptsHeldItem {
                    words(group.isTargeted ? "Drop it here" : "Can go here")
                        .foregroundStyle(group.isTargeted ? SprintColor.ink : SprintColor.text)
                        .background(group.isTargeted ? SprintColor.lamp : .clear, in: RoundedRectangle(cornerRadius: SprintCorner.control))
                }
            }
            .allowsHitTesting(false)
            RefusalReasonReader(of: groupID, in: planner.refusals) { reason in
                words("Not here").foregroundStyle(SprintColor.attention).accessibilityLabel(reason)
            }
        }
        // Less than the name beside it: that keeps its place, whatever stands here.
        .frame(height: SprintSpace.inset)
    }

    private func words(_ text: String) -> some View {
        Text(text).font(SprintType.text).padding(.horizontal, SprintSpace.inset).frame(height: SprintLayout.controlHeight)
    }
}

extension SprintColor {
    /// Behind the heading of a group that would take the held issue.
    static func placeGround(isBacklog: Bool) -> Color {
        isBacklog ? Color(red: 0.090, green: 0.133, blue: 0.239) : Color(red: 0.118, green: 0.169, blue: 0.290)
    }
}

/// The light behind a heading while an issue is held: soft where it may go, bright where it would go now, coral where
/// it is refused.
private struct SprintPlaceLight: View {
    let groupID: SprintGroupID

    var body: some View {
        LazyReorderGroupReader(of: groupID) { group in
            let shape = RoundedRectangle(cornerRadius: SprintCorner.panel)
            if group.isTargeted {
                shape.fill(group.acceptsHeldItem ? SprintColor.card : SprintColor.attentionGround)
                    .overlay { shape.strokeBorder(group.acceptsHeldItem ? SprintColor.lamp : SprintColor.attention, lineWidth: 2) }
            } else if group.acceptsHeldItem {
                shape.fill(SprintColor.placeGround(isBacklog: groupID.isBacklog))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Over a heading and over each card: a group that can't take the held issue steps back into the dark, so that those
/// that can are what one sees.
struct SprintStepsBack: View {
    let planner: SprintPlanner
    let groupID: SprintGroupID
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        LazyReorderGroupReader(of: groupID) { group in
            let isBack = planner.heldIssue.map { $0.groupID != groupID } == true && !group.acceptsHeldItem && !group.isTargeted
            (groupID.isBacklog ? SprintColor.drawer : SprintColor.ground)
                .opacity(isBack ? 0.55 : 0)
                .animation(reducesMotion ? nil : .easeOut(duration: 0.18), value: isBack)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
