import LazyReorder
import SwiftUI

/// The plan: a group for each day, with a heading that stays in view.
struct TripPlanList: View {
    let planner: TripPlanner
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>
    let showsTips: Bool
    let select: (TripEntry.ID) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(planner.days) { group in
                        if let day = group.day { section(group, day) }
                    }
                }
            }
            .scrollIndicators(.never)
            .modifier(TripScrollToReveal(planner: planner, proxy: proxy))
        }
    }

    private func section(_ group: TripGroup, _ day: TripDay) -> some View {
        // Once for the day and not in each row.
        let schedule = TripSchedule(entries: group.entries, day: day)
        let layouts = Dictionary(uniqueKeysWithValues: schedule.visits.indices.map { (schedule.visits[$0].entryID, TripRowLayout(schedule.visits, at: $0)) })
        return Section {
            LazyReorderForEach(group.entries, in: group.id, isOpen: group.isOpenForLibrary(hasRows: !group.entries.isEmpty), canDrag: { !$0.isBooked }) { entry in
                TripRow(
                    entry: entry, layout: layouts[entry.id], tiles: .star, isSelected: planner.selectedEntryID == entry.id,
                    isRaining: planner.isRaining, showsTip: showsTips
                )
                .modifier(TripRowBehavior(entry: entry, planner: planner, notes: notes, select: select))
            } empty: {
                TripEmptyDay(day: day, isRaining: planner.isRaining).overlay {
                    LazyReorderGroupReader(of: group.id) { state in TripEmptyDayMark(isTargeted: state.isTargeted && state.acceptsHeldItem, landing: notes.firstLanding(inDay: group.id)) }
                        .allowsHitTesting(false)
                }
            }
        } header: {
            LazyReorderHeading(of: group.id) { heading in
                TripDayHeading(
                    group: group, day: day, schedule: schedule, isRaining: planner.isRaining, notes: notes, reasons: reasons, heading: heading,
                    showsTips: showsTips, toggle: { planner.toggle(group.id) }
                )
            }
        }
    }
}

/// What is not planned yet, in groups, with the tiles of each group down its side.
struct TripIdeasList: View {
    let planner: TripPlanner
    let notes: TripDragNotes
    let select: (TripEntry.ID) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    ForEach(Array(planner.ideas.enumerated()), id: \.element.id) { index, group in
                        section(group, tiles: TripTilePattern(groupIndex: index))
                    }
                }
            }
            .scrollIndicators(.never)
            .modifier(TripScrollToReveal(planner: planner, proxy: proxy))
        }
        .background(TripInk.deep.color)
    }

    private func section(_ group: TripGroup, tiles: TripTilePattern) -> some View {
        let entries = planner.shownEntries(of: group)
        return Section {
            LazyReorderForEach(entries, in: group.id, isOpen: group.isOpenForLibrary(hasRows: !entries.isEmpty)) { entry in
                TripRow(
                    entry: entry, layout: nil, tiles: tiles, isSelected: planner.selectedEntryID == entry.id,
                    isRaining: planner.isRaining, showsTip: false
                )
                .modifier(TripRowBehavior(entry: entry, planner: planner, notes: notes, select: select))
            } empty: {
                HStack(spacing: 14) {
                    TripTiles(pattern: tiles).frame(width: TripTiles.side)
                    Text(group.entries.isEmpty ? "All of these are planned" : "Nothing here is called \u{201C}\(planner.search)\u{201D}")
                        .font(TripType.text(13)).foregroundStyle(TripInk.quiet.color)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: TripRow.ideaHeight)
            }
        } header: {
            LazyReorderHeading(of: group.id) { heading in
                TripIdeasHeading(group: group, tiles: tiles, count: entries.count, heading: heading, toggle: { planner.toggle(group.id) })
            }
        }
    }
}

extension TripGroup {
    /// An open group with no rows says nothing of being open: then the library shows its `empty:` view, which here has
    /// words for the one who plans. Told that it is open, an empty group would be its heading alone.
    func isOpenForLibrary(hasRows: Bool) -> Bool? { isOpen && !hasRows ? nil : isOpen }
}

/// What a row does, the same in both lists.
private struct TripRowBehavior: ViewModifier {
    let entry: TripEntry
    let planner: TripPlanner
    let notes: TripDragNotes
    let select: (TripEntry.ID) -> Void

    func body(content: Content) -> some View {
        content
            .overlay { TripLineReader(entryID: entry.id, notes: notes) }
            .onTapGesture { select(entry.id) }
            .contextMenu { menu }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(entry.id)
            .accessibilityAddTraits(planner.selectedEntryID == entry.id ? .isSelected : [])
    }

    /// SwiftUI builds the menu of each row with the row, so the rule is asked in the action, and the page says the reason.
    @ViewBuilder private var menu: some View {
        if entry.isBooked {
            Text("Booked: it stays where it is")
        } else {
            ForEach(planner.days) { day in
                Button("Move to \(day.title)") { planner.send(entry.id, toGroupID: day.id) }
            }
            Divider()
            Button("Move Up") { planner.step(entry.id, by: -1) }
            Button("Move Down") { planner.step(entry.id, by: 1) }
            Divider()
            Button("Back to the Ideas") { planner.sendBackToIdeas(entry.id) }
        }
    }
}

/// After a move with the menu or the keys the entry may be out of view.
private struct TripScrollToReveal: ViewModifier {
    let planner: TripPlanner
    let proxy: ScrollViewProxy

    func body(content: Content) -> some View {
        content.onChange(of: planner.reveal) { _, reveal in
            guard let reveal else { return }
            // Queued, as the library asks for: a far scroll right in the change can be taken back.
            Task { proxy.scrollTo(reveal.entryID, anchor: .center) }
        }
    }
}

private struct TripEmptyDayMark: View {
    let isTargeted: Bool
    let landing: TripDragNotes.Landing?

    var body: some View {
        if isTargeted {
            Rectangle().strokeBorder(TripInk.paper.color, lineWidth: 3)
                .overlay(alignment: .trailing) {
                    if let landing {
                        Text(landing.starts.text)
                            .font(TripType.light(26)).foregroundStyle(TripInk.deep.color)
                            .frame(width: 82, height: 32).background(TripInk.paper.color)
                            .padding(.trailing, TripRowLayout.margin)
                    }
                }
        }
    }
}
