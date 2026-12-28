import LazyReorder
import SwiftUI

/// One issue. The same view in all groups: what it is, who does it, and its piece of the bar.
struct SprintIssueCard: View {
    let planner: SprintPlanner
    let issue: SprintIssue
    let waitingText: String?
    let isLocked: Bool
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let isSelected = planner.selectedIssueID == issue.id
        let shape = RoundedRectangle(cornerRadius: SprintCorner.card)
        Group {
            if isLocked { lockedContent } else { content(isActive: isHovered || isSelected) }
        }
        .background { shape.fill(ground(isSelected: isSelected)) }
        .overlay { if isSelected { shape.strokeBorder(SprintColor.lamp, lineWidth: 2) } }
        .animation(reducesMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
        // No fainter: at 0.76 the smaller words have 4.5 to 1 on the ground, and the card can still be read and dragged.
        .opacity(planner.isFaint(issue) ? 0.76 : 1)
        .padding(.vertical, SprintSpace.halfCards)
        .overlay { SprintDropLine() }
        .overlay { SprintStepsBack(planner: planner, groupID: issue.groupID) }
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { planner.click(issue.id) }
        .pointerStyle(isLocked ? nil : .grabIdle)
        .contextMenu { if !isLocked { SprintIssueMenu(planner: planner, issue: issue) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(issue.id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// Lifted by light and not by a shadow, which the picture of the held card would cut off at its edges.
    private func ground(isSelected: Bool) -> Color {
        if isLocked { return SprintColor.card.opacity(isHovered || isSelected ? 0.6 : 0) }
        return isHovered || isSelected ? SprintColor.raisedCard : SprintColor.card
    }

    private func content(isActive: Bool) -> some View {
        VStack(alignment: .leading, spacing: SprintSpace.line) {
            HStack(alignment: .firstTextBaseline, spacing: SprintSpace.inset) {
                title.frame(maxWidth: .infinity, alignment: .leading)
                SprintPointsButton(planner: planner, issue: issue)
            }
            .sprintHangingMark(at: .top) { SprintGrip().opacity(isActive ? 0.9 : 0.35).frame(height: 20) }
            HStack(spacing: SprintSpace.cards) {
                HStack(spacing: SprintSpace.pair) {
                    SprintPersonCircle(name: issue.person, size: 20)
                    Text(issue.person).foregroundStyle(SprintColor.text)
                }
                // In the backlog its heading says it.
                if !issue.groupID.isBacklog {
                    HStack(spacing: SprintSpace.pair) {
                        SprintEpicDot(epic: issue.epic)
                        Text(issue.epic.rawValue)
                    }
                }
                if issue.kind == .bug { Text("Bug") }
                // In a sprint it is planned already: its place says how much it matters.
                if issue.priority == 1, issue.groupID.isBacklog { Text("Important") }
                Spacer(minLength: 0)
                Text(issue.id).font(SprintType.small).opacity(isActive ? 1 : 0)
                    .help("\(issue.id), \(issue.kind.rawValue), \(["high", "normal", "low"][min(max(issue.priority, 1), 3) - 1]) priority")
            }
            .lineLimit(1)
            if let waitingText { Text(waitingText).fixedSize(horizontal: false, vertical: true) }
        }
        .font(SprintType.text)
        .foregroundStyle(SprintColor.quietText)
        .sprintTextInsets()
        .padding(.vertical, SprintSpace.inset)
    }

    /// Done, or in a sprint that is over: nothing to decide any more, so it is a line and no card.
    private var lockedContent: some View {
        HStack(alignment: .firstTextBaseline, spacing: SprintSpace.inset) {
            title.frame(maxWidth: .infinity, alignment: .leading)
                .sprintHangingMark(at: .firstTextBaseline) { Image(systemName: "checkmark").font(SprintType.symbol).help("Done") }
            Text(issue.firstName)
            Text(SprintWords.points(issue.points ?? 0)).frame(width: 56, alignment: .trailing)
        }
        .font(SprintType.text)
        .foregroundStyle(SprintColor.quietText)
        .lineLimit(1)
        .sprintTextInsets()
        .padding(.vertical, SprintSpace.line)
    }

    private var title: some View {
        let isFound = planner.isMarkedAsFound(issue)
        return Text(issue.title)
            .font(isLocked ? SprintType.text : SprintType.cardTitle)
            .foregroundStyle(isLocked && !isFound ? SprintColor.quietText : SprintColor.text)
            .underline(isFound, color: SprintColor.lamp)
            .lineLimit(nil)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Six dots, as on all that can be taken and moved.
struct SprintGrip: View {
    var body: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
                GridRow { ForEach(0..<2, id: \.self) { _ in Circle().frame(width: 2.5, height: 2.5) } }
            }
        }
        .foregroundStyle(SprintColor.text)
        .accessibilityHidden(true)
    }
}

/// The estimate, quiet unless there is none yet. A click takes the next step of the scale. It is a control in the card, so a
/// press on it drags nothing.
private struct SprintPointsButton: View {
    let planner: SprintPlanner
    let issue: SprintIssue
    @State private var isHovered = false

    static let scale = [1, 2, 3, 5, 8, 13]

    var body: some View {
        let isMissing = issue.points == nil
        Button { planner.setPoints(nextPoints, of: issue.id) } label: {
            pointsText
                .font(SprintType.text)
                .foregroundStyle(isMissing ? SprintColor.attention : isHovered ? SprintColor.text : SprintColor.quietText)
                .fixedSize()
                .padding(.horizontal, SprintSpace.pair)
                .padding(.vertical, SprintSpace.line)
                .background { RoundedRectangle(cornerRadius: SprintCorner.control).fill(SprintColor.text.opacity(isHovered ? 0.14 : isMissing ? 0.07 : 0)) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sprintFocusRing()
        // Its ground hangs outside: the words stand on the edge and the line of the text.
        .padding(.horizontal, -SprintSpace.pair)
        .padding(.vertical, -SprintSpace.line)
        .pointerStyle(.link)
        .onHover { isHovered = $0 }
        .help(issue.points == nil ? "Nobody has estimated it yet. Click for \(SprintWords.points(nextPoints))" : "Click to make it \(SprintWords.points(nextPoints))")
        .accessibilityLabel("Estimate of \(issue.title)")
        .accessibilityValue(issue.points.map(SprintWords.points) ?? "none yet")
    }

    /// Without an estimate it has a ground, and needs no line under it.
    private var pointsText: Text { issue.points.map { Text(SprintWords.points($0)).sprintClickableUnderline(isHovered: isHovered) } ?? Text("Estimate") }

    private var nextPoints: Int {
        Self.scale.first { $0 > (issue.points ?? 0) } ?? Self.scale[0]
    }
}

/// The same moves as with a drag, by the same rule. Each asks when it is chosen, not while the menu is built.
private struct SprintIssueMenu: View {
    let planner: SprintPlanner
    let issue: SprintIssue

    var body: some View {
        ForEach(planner.plan.sprints.filter { $0.state != .completed && issue.groupID != .sprint($0.id) }) { sprint in
            Button("Move to \(sprint.name)") { planner.move(issue.id, to: .sprint(sprint.id), from: .bottom) }
        }
        Button("Move to the top of the backlog") { planner.moveToBacklog(issue.id) }
        Divider()
        if !issue.groupID.isBacklog {
            Button("Move to the top of this sprint") { planner.move(issue.id, to: issue.groupID, from: .top) }
        }
        Button("Move up") { planner.move(issue.id, stepsForwardInGroup: -1) }
        Button("Move down") { planner.move(issue.id, stepsForwardInGroup: 1) }
        Divider()
        Menu("Estimate") {
            ForEach(SprintPointsButton.scale, id: \.self) { points in
                Button(SprintWords.points(points)) { planner.setPoints(points, of: issue.id) }
            }
            // An issue with no estimate has no place in a sprint.
            if issue.groupID.isBacklog { Button("No estimate yet") { planner.setPoints(nil, of: issue.id) } }
        }
    }
}
