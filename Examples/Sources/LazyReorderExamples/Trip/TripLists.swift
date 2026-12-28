import LazyReorder
import SwiftUI

/// The plan: a group for each day, with a heading that stays in view.
struct TripPlanList: View {
    let planner: TripPlanner
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>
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
            // The row dims what is written in it by itself: see `TripLeftBehind`.
            .lazyReorderStyle(heldRowOpacityInList: 1)
        }
    }

    private func section(_ group: TripGroup, _ day: TripDay) -> some View {
        // Once for the day and not in each row.
        let schedule = TripSchedule(entries: group.entries, day: day)
        let layouts = Dictionary(uniqueKeysWithValues: schedule.visits.indices.map { (schedule.visits[$0].entryID, TripRowLayout(schedule.visits, at: $0)) })
        return Section {
            LazyReorderForEach(group.entries, in: group.id, isOpen: group.isOpenForLibrary(hasRows: !group.entries.isEmpty), canDrag: { !$0.isBooked }) { entry in
                TripRow(
                    entry: entry, groupID: group.id, layout: layouts[entry.id], isSelected: planner.selectedEntryID == entry.id,
                    isRaining: planner.isRaining, notes: notes
                )
                .modifier(TripRowBehavior(entry: entry, planner: planner, notes: notes, select: select))
            } empty: {
                LazyReorderGroupReader(of: group.id) { state in
                    TripEmptyDay(groupID: group.id, day: day, isRaining: planner.isRaining, isTargeted: state.isTargeted && state.acceptsHeldItem, notes: notes)
                }
            }
        } header: {
            LazyReorderHeading(of: group.id) { heading in
                TripDayHeading(
                    group: group, day: day, schedule: schedule, isRaining: planner.isRaining, notes: notes, reasons: reasons, heading: heading,
                    toggle: { planner.toggle(group.id) }
                )
            }
        }
    }
}

/// What is not planned yet, in groups. Its cards have space between them, so the line of a drop stands in it.
struct TripIdeasList: View {
    let planner: TripPlanner
    let notes: TripDragNotes
    let select: (TripEntry.ID) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: TripSpace.part, pinnedViews: .sectionHeaders) {
                    ForEach(planner.ideas) { group in section(group) }
                }
                .padding([.horizontal, .bottom], TripSpace.inset)
            }
            .scrollIndicators(.never)
            .modifier(TripScrollToReveal(planner: planner, proxy: proxy))
        }
        .background(TripInk.panel.color)
        // The panel is narrow on every page, and its cards reach into its margin, so that their words stand on it.
        .environment(\.tripMargin, TripSpace.area)
    }

    private func section(_ group: TripGroup) -> some View {
        let entries = planner.shownEntries(of: group), isSearching = !planner.search.isEmpty
        return Section {
            LazyReorderForEach(entries, in: group.id, isOpen: isSearching ? group.isOpen : group.isOpenForLibrary(hasRows: !entries.isEmpty)) { entry in
                TripRow(entry: entry, groupID: group.id, layout: nil, isSelected: planner.selectedEntryID == entry.id, isRaining: planner.isRaining, notes: notes)
                    .modifier(TripRowBehavior(entry: entry, planner: planner, notes: notes, select: select))
            } empty: {
                Text("All of these are planned. Drag one back here if you change your mind.")
                    .font(TripType.body)
                    .foregroundStyle(TripInk.quietText.color)
                    .padding(.horizontal, TripSpace.inset)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } header: {
            LazyReorderHeading(of: group.id) { heading in
                TripIdeasHeading(group: group, foundCount: entries.count, isSearching: isSearching, heading: heading, toggle: { planner.toggle(group.id) })
                    // As wide as the panel, so that no card is seen beside it, and over the space to its first card: that
                    // is half of what stands between two groups.
                    .padding(.horizontal, -TripSpace.inset)
                    .padding(.bottom, -TripSpace.part)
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
            Text("Booked, so it stays where it is")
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
