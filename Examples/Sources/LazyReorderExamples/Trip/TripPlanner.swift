import LazyReorder
import SwiftUI

/// The trip as it is planned now, and all that can be done with it. A drop, the menu and the keys end in the same few
/// functions, so that each can be undone and each says what it did.
@Observable final class TripPlanner {
    /// An entry the lists scroll to, after a move that was made without the pointer.
    struct Reveal: Equatable {
        let entryID: TripEntry.ID
        /// So that the same entry can be shown again.
        let number: Int
    }

    private(set) var groups: [TripGroup]
    private(set) var undoStack = UndoStack<[TripGroup]>()
    private(set) var lastAction = "Drag an idea into a day. The times follow the order."
    private(set) var reveal: Reveal?
    var selectedEntryID: TripEntry.ID?
    private(set) var search = ""
    var isRaining = false
    /// Set by the page for the time of a drag. Only the drop changes the plan then: the time at the line and the reasons are
    /// those of the plan as it was when the entry was taken.
    @ObservationIgnored var isEntryHeld = false
    /// The group an entry goes back to: where it was as an idea at the start.
    @ObservationIgnored private let homeGroupIDs: [TripEntry.ID: TripGroup.ID]

    init(groups: [TripGroup] = TripStart.groups) {
        self.groups = groups
        homeGroupIDs = Dictionary(uniqueKeysWithValues: TripStart.ideas.flatMap { group in group.entries.map { ($0.id, group.id) } })
    }

    var days: [TripGroup] { groups.filter { $0.day != nil } }
    var ideas: [TripGroup] { groups.filter { $0.day == nil } }

    /// What the list of a group of ideas shows: with a search, only what was found.
    func shownEntries(of group: TripGroup) -> [TripEntry] {
        guard group.day == nil, !search.isEmpty else { return group.entries }
        return group.entries.filter { "\($0.name) \($0.area.name) \($0.kind.name)".localizedStandardContains(search) }
    }

    func entry(_ id: TripEntry.ID) -> TripEntry? {
        for group in groups { if let entry = group.entries.first(where: { $0.id == id }) { return entry } }
        return nil
    }

    func group(of entryID: TripEntry.ID) -> TripGroup? { groups.first { $0.entries.contains { $0.id == entryID } } }

    // MARK: Moves

    /// A drop. The place on a heading is no place in the day, so the first one that is right is taken.
    func drop(_ move: TripMove) {
        var made: TripMove? = move
        if let index = groups.firstIndex(where: { $0.id == move.destination.groupID }) {
            if move.wasDroppedOnHeading, groups[index].day != nil, let entry = entry(move.itemID) {
                made = TripRules.moveToFirstAllowedPlace(of: entry, in: groups[index], of: groups)
            }
            // Set right here: a group that is open for the drag alone would be closed over the entry in the first picture
            // after the drop.
            groups[index].isOpen = true
        }
        apply(made)
    }

    /// Sends an entry to a day, or back to the ideas, at the first place that is right. Says why when there is none.
    /// - Parameter fromEnd: at the last such place instead.
    func send(_ entryID: TripEntry.ID, toGroupID groupID: TripGroup.ID, fromEnd: Bool = false) {
        guard !isEntryHeld, let entry = entry(entryID), let from = group(of: entryID), let group = groups.first(where: { $0.id == groupID }) else { return }
        guard !entry.isBooked else { return say("\(entry.place) is booked and stays where it is") }
        guard from.id != groupID else { return say("\(entry.name) is in \(group.title) already") }
        if let reason = TripRules.refusalReason(for: entry, anywhereIn: group) { return say(reason) }
        apply(TripRules.moveToFirstAllowedPlace(of: entry, in: group, of: groups, fromEnd: fromEnd))
        revealEntry(entryID)
    }

    func sendBackToIdeas(_ entryID: TripEntry.ID) {
        guard group(of: entryID)?.day != nil else { return }
        send(entryID, toGroupID: homeGroupIDs[entryID] ?? TripStart.ideas[0].id)
    }

    /// One step up or down. Past an end of a day it goes on into the next one, at the nearest place that is right there.
    func step(_ entryID: TripEntry.ID, by steps: Int) {
        guard !isEntryHeld, let entry = entry(entryID), let group = group(of: entryID) else { return }
        guard let move = TripMove(itemID: entryID, stepsForwardInGroup: steps, in: groups, items: \.entries) else {
            let alike = groups.filter { ($0.day == nil) == (group.day == nil) }
            guard !entry.isBooked, let index = alike.firstIndex(where: { $0.id == group.id }), alike.indices.contains(index + steps) else { return }
            return send(entryID, toGroupID: alike[index + steps].id, fromEnd: steps < 0)
        }
        if let reason = TripRules.refusalReason(for: entry, move, in: groups) { return say(reason) }
        apply(move)
        revealEntry(entryID)
    }

    private func apply(_ move: TripMove?) {
        guard let move = move?.apply(to: &groups, items: \.entries) else { return }
        undoStack.record(move) { move, groups in _ = move.apply(to: &groups, items: \.entries) }
        say(sentence(about: move.itemID))
    }

    private func sentence(about entryID: TripEntry.ID) -> String {
        guard let entry = entry(entryID), let group = group(of: entryID) else { return "" }
        guard let day = group.day else { return "\(entry.name) is an idea again, in \(group.title)" }
        let start = tripVisits(of: group.entries, dayStarts: day.starts).first { $0.entryID == entryID }?.starts
        return "\(entry.name): \(day.weekday.name) at \(start?.text ?? "")"
    }

    // MARK: The rest

    func undo() {
        guard !isEntryHeld else { return }
        undoStack.undo(in: &groups)
        say("Taken back")
    }

    func redo() {
        guard !isEntryHeld else { return }
        undoStack.redo(in: &groups)
        say("Done again")
    }

    /// Itself a step that can be undone, so it asks nothing.
    func startOver() {
        let before = groups
        guard !isEntryHeld else { return }
        guard before.map(\.entries) != TripStart.groups.map(\.entries) else { return say("This is the trip as it was at the start") }
        groups = TripStart.groups
        undoStack.record(undo: { $0 = before }, redo: { $0 = TripStart.groups })
        say("Back to the trip as it was at the start")
    }

    func toggle(_ groupID: TripGroup.ID) {
        guard !isEntryHeld, let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].isOpen.toggle()
    }

    func find(_ text: String) {
        guard !isEntryHeld else { return }
        search = text
    }

    /// The entry above or below the selected one, in the list it is in, open groups only.
    func select(stepsDown: Int) {
        guard let selectedEntryID, let selectedGroup = group(of: selectedEntryID) else {
            return select(days.first { $0.isOpen && !$0.entries.isEmpty }?.entries.first?.id)
        }
        let shown = groups.filter { $0.isOpen && ($0.day == nil) == (selectedGroup.day == nil) }.flatMap(shownEntries)
        guard let index = shown.firstIndex(where: { $0.id == selectedEntryID }) else { return select(shown.first?.id) }
        guard shown.indices.contains(index + stepsDown) else { return }
        select(shown[index + stepsDown].id)
    }

    /// The first entry of the other list.
    func selectInOtherList(isPlan: Bool) {
        guard selectedEntryID.flatMap(group(of:)).map({ ($0.day != nil) != isPlan }) ?? true else { return }
        select(groups.filter { $0.isOpen && ($0.day != nil) == isPlan }.flatMap(shownEntries).first?.id)
    }

    private func select(_ entryID: TripEntry.ID?) {
        guard !isEntryHeld, let entryID else { return }
        selectedEntryID = entryID
        revealEntry(entryID)
    }

    private func revealEntry(_ entryID: TripEntry.ID) {
        if let index = groups.firstIndex(where: { $0.entries.contains { $0.id == entryID } }) { groups[index].isOpen = true }
        reveal = Reveal(entryID: entryID, number: (reveal?.number ?? 0) + 1)
    }

    private func say(_ sentence: String) { lastAction = sentence }
}

extension TripPlanner {
    /// `nil` for an idea.
    func rowLayout(of entryID: TripEntry.ID) -> TripRowLayout? {
        guard let group = group(of: entryID), let day = group.day else { return nil }
        let visits = tripVisits(of: group.entries, dayStarts: day.starts)
        return visits.firstIndex { $0.entryID == entryID }.map { TripRowLayout(visits, at: $0) }
    }
}
