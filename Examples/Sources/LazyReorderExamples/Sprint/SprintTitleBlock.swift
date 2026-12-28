import SwiftUI

/// The title block at the lower right, as drawings have it: the numbers of the page, its revisions, which are the
/// steps of the undo, and the scale.
struct SprintTitleBlock: View {
    let planner: SprintPlanner
    let pointWidth: CGFloat

    static let height: CGFloat = 150

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                figure("In sprints", "\(points(inBacklog: false))", "pt")
                rule
                figure("In backlog", "\(points(inBacklog: true))", "pt")
                rule
                figure("No estimate", "\(unestimatedCount)", unestimatedCount == 1 ? "issue" : "issues")
                rule
                figure("Revision", planner.revisions.currentLetter, "")
            }
            .frame(height: 50)
            line
            HStack(spacing: 0) {
                revisions.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                rule
                scale.frame(maxHeight: .infinity, alignment: .top)
            }
            .frame(height: 70)
            line
            HStack(spacing: 0) {
                Text("Ferry ticketing, release 5.2").foregroundStyle(SprintInk.chalk)
                Spacer(minLength: 10)
                Text("Drawn by Ines Moreau").help("Drawn by Ines Moreau")
            }
            .font(SprintType.lettering(12.5))
            .foregroundStyle(SprintInk.note)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(maxHeight: .infinity)
        }
        .frame(height: Self.height)
        .background(SprintInk.margin)
        .overlay(alignment: .top) { Rectangle().fill(SprintInk.chalk).frame(height: 2) }
    }

    private var line: some View { Rectangle().fill(SprintInk.line).frame(height: 1) }
    private var rule: some View { Rectangle().fill(SprintInk.line).frame(width: 1) }

    private func label(_ text: String) -> some View {
        Text(text).font(SprintType.measure(10)).foregroundStyle(SprintInk.note).lineLimit(1).fixedSize()
    }

    private func figure(_ title: String, _ number: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            label(title)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(number).font(SprintType.heading(28)).foregroundStyle(SprintInk.chalk)
                label(unit)
            }
            .offset(y: 3)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(number) \(unit)")
    }

    private func points(inBacklog isBacklog: Bool) -> Int {
        planner.plan.groups.filter { $0.id.isBacklog == isBacklog && !isCompleted($0.id) }.reduce(0) { $0 + $1.points }
    }

    private func isCompleted(_ groupID: SprintGroupID) -> Bool {
        if case .sprint(let id) = groupID { planner.plan.sprint(id)?.state == .completed } else { false }
    }

    private var unestimatedCount: Int { planner.plan.groups.flatMap(\.issues).count { $0.points == nil } }

    private var revisions: some View {
        VStack(alignment: .leading, spacing: 3) {
            if planner.revisions.all.isEmpty {
                label("Revisions")
                Text("None yet. Each move is one, and can be undone.").font(SprintType.lettering(12.5)).foregroundStyle(SprintInk.note)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // The last that stands, and beside it what a redo would bring back.
            ForEach(planner.revisions.all.prefix(planner.revisions.standingCount + 1).suffix(3).reversed()) { revision in
                let isUndone = revision.id >= planner.revisions.standingCount
                HStack(spacing: 8) {
                    Text(revision.letter).font(SprintType.measure(11.5, .bold)).frame(width: 16, alignment: .leading)
                    Text(revision.change).font(SprintType.lettering(12.5)).strikethrough(isUndone)
                }
                .foregroundStyle(isUndone ? SprintInk.line : SprintInk.chalk)
                .lineLimit(1)
                .help(isUndone ? "\(revision.change), undone" : revision.change)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    /// A bar as on maps. Laid beside a capacity line it measures the same.
    private var scale: some View {
        let points = pointWidth * 10 <= 90 ? 10 : 5
        return VStack(alignment: .leading, spacing: 6) {
            label("Scale")
            HStack(spacing: 0) {
                ForEach(0..<points, id: \.self) { point in
                    Rectangle().fill(point.isMultiple(of: 2) ? SprintInk.chalk : SprintInk.margin).frame(width: pointWidth)
                }
            }
            .frame(height: 6)
            .overlay { Rectangle().strokeBorder(SprintInk.chalk, lineWidth: 1) }
            label("\(points) pt")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: 110, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Scale")
    }
}
