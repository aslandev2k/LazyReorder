import LazyReorder
import SwiftUI

/// One list with headings that stay in view: the sprints, or the epics of the backlog. Both lie in one container, see
/// `SprintPage`.
struct SprintGroupList: View {
    let planner: SprintPlanner
    let isBacklog: Bool
    let size: CGSize

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(planner.plan.groups.filter { $0.id.isBacklog == isBacklog }) { group in
                        Section { cards(of: group) } header: { heading(of: group) }
                    }
                }
                // Room for the light behind a heading, which reaches out of the column.
                .padding(.horizontal, SprintSpace.pair)
            }
            // Not a padding: the list has to know the space as its own. And no more than the fade: what is seen in that space
            // takes no click.
            .contentMargins(.bottom, SprintSpace.cards, for: .scrollContent)
            .scrollIndicators(.hidden)
            .onChange(of: planner.rowToShow) { _, row in
                guard let row, row.isInBacklog == isBacklog else { return }
                // The cards are in their new order only after this update.
                Task { show(row, proxy) }
            }
        }
        .frame(width: size.width + 2 * SprintSpace.pair, height: size.height)
        .overlay(alignment: .bottom) {
            // The list goes on below: its last card fades out.
            let ground = isBacklog ? SprintColor.drawer : SprintColor.ground
            LinearGradient(colors: [ground.opacity(0), ground], startPoint: .top, endPoint: .bottom).frame(height: SprintSpace.cards)
                .padding(.horizontal, SprintSpace.pair).allowsHitTesting(false)
        }
    }

    private func cards(of group: SprintPlanGroup) -> some View {
        LazyReorderForEach(
            group.issues, in: group.id, isOpen: planner.openGroupIDs.contains(group.id),
            canDrag: { SprintRule.lockReason(for: $0, in: planner.plan) == nil },
            acceptsDrop: { _ in acceptsDrop(into: group.id) }
        ) { issue in
            SprintIssueCard(
                planner: planner, issue: issue, waitingText: SprintWords.waitingText(for: issue.id, in: planner.plan),
                isLocked: SprintRule.lockReason(for: issue, in: planner.plan) != nil
            )
        } empty: {
            // Seen while a held issue has opened the empty group. At rest its heading says that it is empty.
            Text("Drop it here, as the first one of \(planner.plan.name(of: group.id))")
                .font(SprintType.text)
                .foregroundStyle(SprintColor.text)
                .sprintTextInsets()
                .padding(.vertical, SprintSpace.inset)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(SprintColor.card.opacity(0.6), in: RoundedRectangle(cornerRadius: SprintCorner.card))
                .padding(.vertical, SprintSpace.halfCards)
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
                        planner: planner, sprint: sprint, issues: group.issues, width: size.width,
                        spaceAbove: spaceAbove(group.id, SprintSpace.area), isOpenedByDrag: heading.isOpenedByDrag
                    )
                }
            case .backlog(let epic):
                SprintEpicHeading(
                    planner: planner, epic: epic, issues: group.issues,
                    spaceAbove: spaceAbove(group.id, SprintSpace.section), isOpenedByDrag: heading.isOpenedByDrag
                )
            }
        }
    }

    /// What a heading has to add, so that `space` is seen between it and what stands before it. That is a card or a heading
    /// with no cards under it, and both have half of the space between two cards at their end.
    private func spaceAbove(_ groupID: SprintGroupID, _ space: CGFloat) -> CGFloat {
        let isFirst = planner.plan.groups.first { $0.id.isBacklog == isBacklog }?.id == groupID
        return isFirst ? space : space - SprintSpace.halfCards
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

/// The held issue: its own card, lifted off the page. Where it is refused it says above itself why, and what would work.
struct SprintHeldIssue<RowPicture: View>: View {
    let planner: SprintPlanner
    let rowPicture: RowPicture

    var body: some View {
        rowPicture
            // The card alone: the space above and below it belongs to the row, and is in its picture.
            .mask { RoundedRectangle(cornerRadius: SprintCorner.card).padding(.vertical, SprintSpace.halfCards) }
            .background(alignment: .top) {
                // A line of no height, as far down in the card as its corners are round: the reason stands on it, however many
                // lines it has, and nothing is seen between the two.
                Color.clear.frame(height: 0)
                    .overlay(alignment: .bottom) { if let reason = planner.heldIssueRefusalReason { reasonAbove(reason) } }
                    .offset(y: SprintSpace.halfCards + SprintCorner.card)
            }
            .shadow(color: .black.opacity(0.6), radius: 16, y: 8)
    }

    private func reasonAbove(_ reason: String) -> some View {
        Text(reason).font(SprintType.text).foregroundStyle(SprintColor.ink)
            .fixedSize(horizontal: false, vertical: true)
            .sprintTextInsets()
            .padding(.vertical, SprintSpace.pair)
            // Under the card.
            .padding(.bottom, SprintCorner.card)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SprintColor.attention, in: RoundedRectangle(cornerRadius: SprintCorner.card))
    }
}

/// Where the issue would land: a line of light between two cards, as each card draws it at its own edge. So it lies
/// under the held card, whose title it would strike out else.
struct SprintDropLine: View {
    var body: some View {
        LazyReorderRowReader { row in
            if let edge = row.dropLineEdge {
                Capsule().fill(SprintColor.lamp).frame(height: 4)
                    .shadow(color: SprintColor.lamp.opacity(0.7), radius: 5)
                    .offset(y: edge == .top ? -SprintSpace.line / 2 : SprintSpace.line / 2)
                    .frame(maxHeight: .infinity, alignment: edge == .top ? .top : .bottom)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The start of that line, over the held card, so that it is seen also where the card lies over all of the line.
struct SprintDropLineStart: View {
    var body: some View {
        Capsule().fill(SprintColor.lamp).frame(width: 20, height: 4)
            .overlay(alignment: .leading) { Circle().fill(SprintColor.lamp).frame(width: 10, height: 10).offset(x: -SprintSpace.line) }
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
