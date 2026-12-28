import LazyReorder
import SwiftUI

/// One list with headings that stay in view: the sprints, or the epics of the backlog. Both lie in one container, see
/// `SprintPage`.
struct SprintGroupList: View {
    let planner: SprintPlanner
    let isBacklog: Bool
    let size: CGSize
    /// Where the list stands on the page.
    let origin: CGPoint
    let pointWidth: CGFloat

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(planner.plan.groups.filter { $0.id.isBacklog == isBacklog }) { group in
                        Section { rows(of: group) } header: { heading(of: group) }
                    }
                }
            }
            // Not a padding: the list has to know the space as its own.
            .contentMargins(.bottom, 40, for: .scrollContent)
            .scrollIndicators(.hidden)
            .onChange(of: planner.rowToShow) { _, row in
                guard let row, row.isInBacklog == isBacklog else { return }
                // The rows are in their new order only after this update.
                Task { show(row, proxy) }
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func rows(of group: SprintPlanGroup) -> some View {
        LazyReorderForEach(
            group.issues, in: group.id, isOpen: planner.openGroupIDs.contains(group.id),
            canDrag: { SprintRule.lockReason(for: $0, in: planner.plan) == nil },
            acceptsDrop: { _ in acceptsDrop(into: group.id) }
        ) { issue in
            SprintIssueRow(
                planner: planner, issue: issue,
                issueIDsWaitedFor: planner.plan.issueIDsWaitedFor[issue.id] ?? [], leaderParts: planner.plan.leaderParts[issue.id] ?? [],
                isLocked: SprintRule.lockReason(for: issue, in: planner.plan) != nil
            )
        } empty: {
            // Seen while a held issue has opened the empty group. At rest its heading says that it is empty.
            Text("First issue of \(planner.plan.name(of: group.id))")
                .font(SprintType.lettering(15))
                .foregroundStyle(SprintInk.note)
                .padding(.leading, 20)
                .frame(maxWidth: .infinity, minHeight: SprintIssueRow.height - 10, alignment: .leading)
                .overlay { Rectangle().strokeBorder(SprintInk.line, style: StrokeStyle(lineWidth: 1, dash: [6, 4])) }
                .padding(EdgeInsets(top: 5, leading: 20, bottom: 5, trailing: 10))
        }
    }

    /// The container asks the rule for each place. Only what holds for the whole sprint is said here.
    private func acceptsDrop(into groupID: SprintGroupID) -> Bool {
        guard case .sprint(let id) = groupID, let sprint = planner.plan.sprint(id), let reason = SprintRule.closedReason(for: sprint)
        else { return true }
        return planner.refusals.allowsMove(intoGroupID: groupID, notingRefusalReason: reason)
    }

    private func heading(of group: SprintPlanGroup) -> some View {
        LazyReorderHeading(of: group.id) { heading in
            switch group.id {
            case .sprint(let id):
                if let sprint = planner.plan.sprint(id) {
                    SprintHeading(
                        planner: planner, sprint: sprint, issues: group.issues, pointWidth: pointWidth,
                        pinnedOrigin: origin, isOpenedByDrag: heading.isOpenedByDrag
                    )
                }
            case .backlog(let epic):
                SprintEpicHeading(
                    planner: planner, epic: epic, issues: group.issues, pinnedOrigin: origin, isOpenedByDrag: heading.isOpenedByDrag
                )
            }
        }
    }

    /// Two rows higher first: the list scrolls until a row is in view, also where a heading then lies over it.
    private func show(_ row: SprintRowToShow, _ proxy: ScrollViewProxy) {
        if let twoRowsAboveID = row.twoRowsAboveID {
            proxy.scrollTo(twoRowsAboveID)
            proxy.scrollTo(row.issueID)
        } else {
            proxy.scrollTo(row.issueID, anchor: .center)
        }
    }
}

/// The held issue: a part that is not mounted yet, in a dashed outline, with its points over it at the scale of the
/// capacity lines.
struct SprintHeldIssue<RowPicture: View>: View {
    let planner: SprintPlanner
    let issue: SprintIssue
    let pointWidth: CGFloat
    let rowPicture: RowPicture

    var body: some View {
        let isRefused = planner.isHeldIssueRefused
        let ink = isRefused ? SprintInk.redPencil : SprintInk.chalk
        rowPicture
            .background(SprintInk.raised)
            .overlay { Rectangle().stroke(ink, style: StrokeStyle(lineWidth: 1.5, dash: [8, 4])) }
            .overlay(alignment: .trailing) {
                if isRefused {
                    // Its points struck out: it does not go in here.
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 30))
                        path.addLine(to: CGPoint(x: 30, y: 0))
                    }
                    .stroke(ink, lineWidth: 2.5).frame(width: 30, height: 30)
                    .overlay { Rectangle().strokeBorder(ink, lineWidth: 1.5) }
                    .padding(.trailing, 10)
                }
            }
            .overlay(alignment: .topLeading) {
                if let points = issue.points { length(of: points, ink).offset(x: -0.75, y: -20) }
            }
    }

    private func length(of points: Int, _ ink: Color) -> some View {
        HStack(spacing: 6) {
            ZStack {
                Rectangle().frame(height: 1)
                HStack(spacing: 0) {
                    Rectangle().frame(width: 1, height: 14)
                    Spacer(minLength: 0)
                    Rectangle().frame(width: 1, height: 14)
                }
            }
            .frame(width: CGFloat(points) * pointWidth)
            Text("\(points) pt").font(SprintType.measure(11, .bold))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 6)
        .frame(height: 20)
        .background(SprintInk.raised)
        .overlay { Rectangle().strokeBorder(ink, lineWidth: 1.5) }
    }
}

/// Where the issue would land: a cutting line, which drawings mark at its two ends only. It lies over the held issue, and
/// a line right across would strike out its title and its points: that says "done" and "refused" on this page.
struct SprintDropLine: View {
    let length: CGFloat

    var body: some View {
        Canvas { canvas, size in
            let y = size.height / 2
            canvas.fill(Path(CGRect(x: 0, y: y - 1.5, width: 38, height: 3)), with: .color(SprintInk.chalk))
            for (x, edge) in [(0, HorizontalEdge.trailing), (size.width - 10, .leading)] {
                let head = CGRect(x: x, y: y - 6, width: 10, height: 12)
                canvas.fill(SprintArrowHead(pointsTo: edge).path(in: head), with: .color(SprintInk.chalk))
            }
        }
        .frame(width: length, height: 12)
    }
}
