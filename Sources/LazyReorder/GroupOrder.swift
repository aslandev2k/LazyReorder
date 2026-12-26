/// The groups of a list as the app gave them, also those that are not built, in the order they are shown.
nonisolated struct GroupOrder<GroupID: Hashable & Sendable>: Sendable {
    let ids: [GroupID]
    /// So that a pointer move looks through no ids.
    private let known: Set<GroupID>

    init(_ ids: [GroupID]) {
        self.ids = ids
        known = Set(ids)
    }

    func contains(_ id: GroupID) -> Bool { known.contains(id) }
}
