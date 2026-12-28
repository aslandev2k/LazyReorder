import SwiftUI

/// One issue. The same view in all groups, five squares high.
struct SprintIssueRow: View {
    let planner: SprintPlanner
    let issue: SprintIssue
    /// The open issues it waits for.
    let issueIDsWaitedFor: [SprintIssue.ID]
    let leaderParts: [SprintLeaderPart]
    let isLocked: Bool
    @State private var isHovered = false

    static let height: CGFloat = 50

    var body: some View {
        let isSelected = planner.selectedIssueID == issue.id
        let isMarkedAsFound = planner.isMarkedAsFound(issue)
        let titleInk = isMarkedAsFound ? SprintInk.ground : issue.isDone ? SprintInk.note : SprintInk.chalk
        HStack(spacing: 0) {
            SprintLeaderLines(parts: leaderParts).frame(width: 20)
            SprintEpicSwatch(epic: issue.epic).frame(width: 10)
            VStack(alignment: .leading, spacing: 4) {
                Text(issue.title)
                    .font(SprintType.lettering(15))
                    .strikethrough(issue.isDone, color: titleInk)
                    .foregroundStyle(titleInk)
                    .background { if isMarkedAsFound { SprintInk.chalk.padding(.horizontal, -5).padding(.vertical, -1) } }
                    .help(issue.title)
                HStack(spacing: 10) {
                    Text(issue.id).foregroundStyle(SprintInk.chalk)
                    Text(issue.isDone ? "done" : issue.kind.rawValue)
                    Text("P\(issue.priority)").foregroundStyle(issue.priority == 1 ? SprintInk.chalk : SprintInk.note)
                    if let waitingText { Text(waitingText).help(waitingText) }
                }
                .font(SprintType.measure(11))
                .foregroundStyle(SprintInk.note)
            }
            .lineLimit(1)
            .padding(.leading, 10)
            Spacer(minLength: 10)
            PersonPicture(name: issue.person) { initials in
                Text(initials)
                    .font(SprintType.measure(10.5, .semibold))
                    .foregroundStyle(SprintInk.note)
                    .frame(width: 26, height: 26)
                    .overlay { Circle().strokeBorder(SprintInk.line, lineWidth: 1) }
            }
            Group {
                if isLocked {
                    Text(issue.points.map(String.init) ?? "").font(SprintType.lettering(16)).foregroundStyle(SprintInk.note)
                } else {
                    SprintPointsButton(planner: planner, issue: issue)
                }
            }
            .frame(width: 30, height: 30)
            .padding(.horizontal, 10)
        }
        .frame(height: Self.height)
        .background(SprintInk.chalk.opacity(isSelected ? 0.11 : isHovered ? 0.05 : 0))
        .overlay(alignment: .bottom) { Rectangle().fill(SprintInk.line.opacity(0.35)).frame(height: 0.5).padding(.leading, 20) }
        .overlay {
            if isSelected { SprintCornerMarks().stroke(SprintInk.chalk, lineWidth: 1.5).padding(.leading, 20).padding(1).allowsHitTesting(false) }
        }
        // No fainter: at 0.65 the smaller text has 4.5 to 1 on the ground, and the row can still be read and dragged.
        .opacity(planner.isFaint(issue) ? 0.65 : 1)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { planner.click(issue.id) }
        .contextMenu { if !isLocked { SprintIssueMenu(planner: planner, issue: issue) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(issue.id)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var waitingText: String? {
        issueIDsWaitedFor.isEmpty ? nil : "after \(issueIDsWaitedFor.joined(separator: ", "))"
    }
}

/// This row's part of the thin lines from an issue down to the one that waits for it.
private struct SprintLeaderLines: View {
    let parts: [SprintLeaderPart]

    var body: some View {
        Canvas { canvas, size in
            let middle = size.height / 2
            for part in parts {
                let x: CGFloat = part.lane == 0 ? 10 : 4
                var line = Path(), solid = Path()
                switch part.kind {
                case .start:
                    solid.addEllipse(in: CGRect(x: size.width - 5, y: middle - 2.5, width: 5, height: 5))
                    line.addLines([CGPoint(x: size.width - 4, y: middle), CGPoint(x: x, y: middle), CGPoint(x: x, y: size.height)])
                case .through:
                    line.addLines([CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height)])
                case .end:
                    // A little higher than a line that starts in the same row.
                    let y = middle - 6
                    line.addLines([CGPoint(x: x, y: 0), CGPoint(x: x, y: y), CGPoint(x: size.width - 6, y: y)])
                    solid.addPath(SprintArrowHead(pointsTo: .trailing).path(in: CGRect(x: size.width - 8, y: y - 3, width: 8, height: 6)))
                }
                canvas.stroke(line, with: .color(SprintInk.note), lineWidth: 1)
                canvas.fill(solid, with: .color(SprintInk.note))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The estimate. A click takes the next step of the scale. It is a control in the row, so a press on it drags nothing.
private struct SprintPointsButton: View {
    let planner: SprintPlanner
    let issue: SprintIssue
    @State private var isHovered = false

    static let scale = [1, 2, 3, 5, 8, 13]

    var body: some View {
        Button { planner.setPoints(nextPoints, of: issue.id) } label: {
            Text(issue.points.map(String.init) ?? "?")
                .font(SprintType.lettering(16))
                .foregroundStyle(isHovered ? SprintInk.ground : SprintInk.chalk)
                .frame(width: 30, height: 30)
                .background(isHovered ? SprintInk.chalk : .clear)
                .overlay {
                    Rectangle().strokeBorder(
                        issue.points == nil ? SprintInk.chalk : SprintInk.line,
                        style: StrokeStyle(lineWidth: 1, dash: issue.points == nil ? [3, 3] : [])
                    )
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(issue.points == nil ? "Not estimated. Click for \(nextPoints) pt" : "Click for \(nextPoints) pt")
        .accessibilityLabel("Points of \(issue.id)")
        .accessibilityValue(issue.points.map(String.init) ?? "not estimated")
    }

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
        Menu("Points") {
            ForEach(SprintPointsButton.scale, id: \.self) { points in
                Button("\(points)") { planner.setPoints(points, of: issue.id) }
            }
            // An issue with no estimate has no place in a sprint.
            if issue.groupID.isBacklog { Button("Not estimated") { planner.setPoints(nil, of: issue.id) } }
        }
    }
}
