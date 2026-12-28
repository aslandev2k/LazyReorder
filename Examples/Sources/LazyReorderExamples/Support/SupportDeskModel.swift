import LazyReorder
import SwiftUI

/// What the page shows and does. A drag, a menu, a key and "Share out" all end in `commit`: the order is changed first,
/// so that the first frame is right, and saved after that.
@Observable final class SupportDeskModel {
    /// What each list shows: of the queue only what the filter lets through.
    private(set) var shownRequests: [SupportListID: [SupportRequest]] = [:]
    private(set) var waitingCount = 0
    private(set) var isLoaded = false
    private(set) var message = "Drag a request to a gate, or select one and press 1 to 5"
    private(set) var saveState = SaveState.saved
    private(set) var undoStack = UndoStack<SupportRequestStore>()
    private(set) var selectedID: SupportRequest.ID?
    /// A row to bring into view, after a move that no pointer made.
    private(set) var rowToReveal: RowToReveal?
    var filter = SupportFilter() {
        didSet { if filter != oldValue { filterChanged() } }
    }
    /// The switch "Connection fails" of the page.
    var connectionFails = false

    enum SaveState { case saved, saving, failed }

    struct RowToReveal: Equatable {
        let requestID: SupportRequest.ID
        let listID: SupportListID
        /// The same row can be asked for twice.
        let askedCount: Int
    }

    /// One change that waits for the server, and what there was to undo before it.
    private struct Save {
        let moves: [SupportMove]
        let undoStackBefore: UndoStack<SupportRequestStore>
    }

    @ObservationIgnored private(set) var store = SupportRequestStore(people: SupportStartData.people, requestsByList: [:])
    @ObservationIgnored let rowTurns = SupportRowTurns()
    @ObservationIgnored private var startStore: SupportRequestStore?
    @ObservationIgnored private var saves: [Save] = []
    @ObservationIgnored private var savingTask: Task<Void, Never>?
    /// Rows that came back to the queue though the filter hides their like: they stay in sight until it changes.
    @ObservationIgnored private var keptIDs: Set<SupportRequest.ID> = []
    /// Nothing may change under a held request, so what a failed save takes back waits for its end.
    @ObservationIgnored private var isRequestHeld = false

    var people: [SupportPerson] { store.people }
    var listIDs: [SupportListID] { [.queue] + people.map { .person($0.id) } }

    // MARK: The start

    func load() async {
        guard startStore == nil else { return }
        let made = await SupportStartData.made()
        startStore = made
        show(made)
    }

    func startOver() {
        guard let startStore else { return }
        filter = SupportFilter()
        show(startStore)
        message = "The shift starts over"
    }

    private func show(_ newStore: SupportRequestStore) {
        savingTask?.cancel()
        (savingTask, saves, saveState) = (nil, [], .saved)
        undoStack = UndoStack()
        keptIDs = []
        store = newStore
        rowTurns.turnOverNewRows(.all)
        refresh()
        isLoaded = true
        selectedID = shownRequests[.queue]?.first { !$0.isLocked }?.id
        if let first = shownRequests[.queue]?.first { reveal(first.id, in: .queue) }
    }

    private func filterChanged() {
        keptIDs = []
        rowTurns.turnOverNewRows(.all)
        refresh()
        // The keys 1 to 5 never send a request that one can't see.
        guard let selectedID, store.listID(of: selectedID) == .queue, let shown = shownRequests[.queue] else { return }
        if !shown.contains(where: { $0.id == selectedID }) { self.selectedID = shown.first { !$0.isLocked }?.id }
    }

    /// Goes through 10,000 requests: once for each change of the data or of the filter, never in a `body`.
    private func refresh() {
        var shown: [SupportListID: [SupportRequest]] = [:]
        for listID in listIDs { shown[listID] = store.requests(in: listID) }
        waitingCount = shown[.queue]?.count ?? 0
        shown[.queue] = filter.shown(of: shown[.queue] ?? [], alsoShowing: keptIDs)
        shownRequests = shown
    }

    // MARK: Moves

    func refusalReason(for request: SupportRequest, movedBy move: SupportMove) -> String? {
        SupportRules.refusalReason(for: request, movedBy: move, in: store)
    }

    /// The move of a drop. The rules were asked by the list.
    func drop(_ move: SupportMove) {
        rowTurns.turnOverNewRows(.dropped(move.itemID))
        if commit([move]), let request = store.requestsByID[move.itemID] { message = sentence(for: request, in: move.destination.groupID) }
    }

    /// For the menu and the keys: to a list, at the place that is right there.
    func send(_ requestID: SupportRequest.ID, to listID: SupportListID) {
        guard !isRequestHeld, let request = store.requestsByID[requestID] else { return }
        guard store.listID(of: requestID) != listID, let move = store.move(requestID, to: listID) else {
            message = "\(request.id) is there already"
            return
        }
        if let reason = refusalReason(for: request, movedBy: move) {
            message = "\(request.id) stays: \(reason)"
            return
        }
        let nextID = requestAfter(requestID)
        commit([move], turningOver: true)
        message = sentence(for: request, in: listID)
        reveal(requestID, in: listID)
        // On to the next one of the list, so that a hand on the keys 1 to 5 works through the queue.
        if let nextID { select(nextID) }
    }

    /// Some places up or down in its own list, as far as the list shows it.
    func moveSelected(stepsForward: Int) {
        guard !isRequestHeld, let selectedID, let request = store.requestsByID[selectedID], let listID = store.listID(of: selectedID) else { return }
        let lists = [ShownList(id: listID, requests: shownRequests[listID] ?? [])]
        guard let move = SupportMove(itemID: selectedID, stepsForwardInGroup: stepsForward, in: lists, items: \.requests) else { return }
        if let reason = refusalReason(for: request, movedBy: move) {
            message = "\(request.id) stays: \(reason)"
            return
        }
        commit([move])
        message = "\(request.id) moved \(stepsForward < 0 ? "up" : "down")"
        reveal(selectedID, in: listID)
    }

    private struct ShownList: Identifiable {
        let id: SupportListID
        let requests: [SupportRequest]
    }

    func shareOut(_ requestCount: Int = 10) {
        guard !isRequestHeld else { return }
        let moves = SupportRules.movesToShareOut(requestCount, of: store)
        guard !moves.isEmpty else {
            message = "Nobody can take any of the \(requestCount) most urgent now"
            return
        }
        commit(moves, turningOver: true)
        let left = requestCount - moves.count
        message = "Shared out \(moves.count) of the \(requestCount) most urgent" + (left > 0 ? ", nobody can take the other \(left)" : "")
    }

    func undo() { changeByStep("Undone") { undoStack.undo(in: &store) } }
    func redo() { changeByStep("Done again") { undoStack.redo(in: &store) } }

    private func changeByStep(_ words: String, _ change: () -> Void) {
        guard !isRequestHeld else { return }
        let undoStackBefore = undoStack
        change()
        let moves = store.takeMovesToSave()
        guard let last = moves.last else { return }
        rowTurns.turnOverNewRows(.only(Set(moves.map(\.itemID))))
        noteMovesToQueue(moves)
        refresh()
        save(moves, undoStackBefore: undoStackBefore)
        message = moves.count == 1 ? "\(words): \(last.itemID) is \(whereabouts(last.destination.groupID))" : "\(words): \(moves.count) moves"
        reveal(last.itemID, in: last.destination.groupID)
    }

    /// `false`: nothing changed.
    @discardableResult private func commit(_ moves: [SupportMove], turningOver: Bool = false) -> Bool {
        let undoStackBefore = undoStack
        let made = moves.compactMap { store.make($0) }
        guard !made.isEmpty else { return false }
        if turningOver { rowTurns.turnOverNewRows(.only(Set(made.map(\.itemID)))) }
        undoStack.record(made) { move, store in store.make(move) }
        noteMovesToQueue(made)
        refresh()
        save(store.takeMovesToSave(), undoStackBefore: undoStackBefore)
        return true
    }

    private func noteMovesToQueue(_ moves: [SupportMove]) {
        for move in moves where move.destination.groupID == .queue { keptIDs.insert(move.itemID) }
    }

    // MARK: Saving

    /// One save after the other. When one fails, it is taken back together with all that wait behind it, the newest
    /// first: those were made in an order that the server never got. So the page is again as the server has it.
    private func save(_ moves: [SupportMove], undoStackBefore: UndoStack<SupportRequestStore>) {
        saves.append(Save(moves: moves, undoStackBefore: undoStackBefore))
        saveState = .saving
        guard savingTask == nil else { return }
        savingTask = Task {
            while let next = saves.first {
                let isSaved = await sendToServer(next.moves)
                guard !Task.isCancelled else { return }
                if isSaved { saves.removeFirst() } else { await takeBackAllSaves() }
                guard !Task.isCancelled else { return }
            }
            savingTask = nil
            if saveState == .saving { saveState = .saved }
        }
    }

    /// The server of the example: it answers after 0.4 s.
    private func sendToServer(_ moves: [SupportMove]) async -> Bool {
        try? await Task.sleep(for: .seconds(0.4))
        return !connectionFails
    }

    private func takeBackAllSaves() async {
        while isRequestHeld {
            try? await Task.sleep(for: .milliseconds(50))
            if Task.isCancelled { return }
        }
        guard let first = saves.first else { return }
        let moves = saves.flatMap(\.moves)
        for move in moves.reversed() { store.make(move.reversedMove) }
        _ = store.takeMovesToSave()
        undoStack = first.undoStackBefore
        saves = []
        rowTurns.turnOverNewRows(.only(Set(moves.map(\.itemID))))
        noteMovesToQueue(moves.map(\.reversedMove))
        refresh()
        saveState = .failed
        let back = first.moves[0].reversedMove
        message = moves.count == 1
            ? "No connection: \(back.itemID) is back \(whereabouts(back.destination.groupID))"
            : "No connection: \(moves.count) moves are taken back"
        reveal(back.itemID, in: back.destination.groupID)
    }

    // MARK: The drag

    func dragChanged(_ drag: LazyReorderDrag<SupportRequest.ID, SupportListID>) {
        isRequestHeld = drag.isInProgress
        if drag.event == .began { select(drag.itemID) }
    }

    // MARK: The selection

    func select(_ requestID: SupportRequest.ID) {
        if selectedID != requestID { selectedID = requestID }
    }

    func selectNext(stepsForward: Int) {
        guard !isRequestHeld else { return }
        let listID = selectedID.flatMap { store.listID(of: $0) } ?? .queue
        let shown = shownRequests[listID] ?? []
        let place = shown.firstIndex { $0.id == selectedID }.map { $0 + stepsForward } ?? 0
        guard shown.indices.contains(place) else { return }
        select(shown[place].id)
        reveal(shown[place].id, in: listID)
    }

    /// To the first request of the next list that has one, from the queue to the gates and around.
    func selectInNextList(listsForward: Int) {
        guard !isRequestHeld else { return }
        let listIDs = listIDs, current = selectedID.flatMap { store.listID(of: $0) } ?? .queue
        guard let place = listIDs.firstIndex(of: current) else { return }
        for step in 1..<listIDs.count {
            let listID = listIDs[(place + step * listsForward + listIDs.count * step) % listIDs.count]
            guard let first = shownRequests[listID]?.first else { continue }
            select(first.id)
            reveal(first.id, in: listID)
            return
        }
    }

    private func requestAfter(_ requestID: SupportRequest.ID) -> SupportRequest.ID? {
        guard let listID = store.listID(of: requestID), let shown = shownRequests[listID],
              let place = shown.firstIndex(where: { $0.id == requestID }) else { return nil }
        return shown[(place + 1)...].first { !$0.isLocked }?.id ?? shown[..<place].last { !$0.isLocked }?.id
    }

    private func reveal(_ requestID: SupportRequest.ID, in listID: SupportListID) {
        rowToReveal = RowToReveal(requestID: requestID, listID: listID, askedCount: (rowToReveal?.askedCount ?? 0) + 1)
    }

    // MARK: Words

    private func sentence(for request: SupportRequest, in listID: SupportListID) -> String {
        "\(request.id) is \(whereabouts(listID))"
    }

    private func whereabouts(_ listID: SupportListID) -> String {
        guard case .person(let personID) = listID, let person = people.first(where: { $0.id == personID }) else { return "in the queue" }
        return "with \(person.firstName), gate \(person.id)"
    }
}

/// What a drag does, for the few small views that show it. The views with the lists never read it.
@Observable final class SupportDragState {
    /// Where the held request was taken from. `nil`: none is held.
    private(set) var sourceListID: SupportListID?
    /// The people who can't take the held request, wherever in their list, and why.
    private(set) var closedGateReasons: [SupportPerson.ID: String] = [:]
    /// The list that would take the request where the pointer is.
    private(set) var takingListID: SupportListID?

    func note(_ drag: LazyReorderDrag<SupportRequest.ID, SupportListID>, in store: SupportRequestStore) {
        guard drag.isInProgress else {
            (sourceListID, closedGateReasons, takingListID) = (nil, [:], nil)
            return
        }
        if drag.event == .began, let request = store.requestsByID[drag.itemID] {
            sourceListID = drag.source.groupID
            for person in store.people where drag.source.groupID != .person(person.id) {
                closedGateReasons[person.id] = SupportRules.refusalReason(
                    for: request, givenTo: person, whoHas: store.requestCount(in: .person(person.id))
                )
            }
        }
        takingListID = drag.targetAcceptsHeldItem ? drag.targetedGroupID : nil
    }
}
