import CoreGraphics

/// About where a row in view is in its group. Only somewhere to start to look: rows may differ in height, and SwiftUI
/// itself guesses the height of those it has not built.
nonisolated enum PlaceGuess {
    /// About how many items all groups have. `nil`: the group was never built, and has as many as the others on the whole.
    static func estimatedTotal(_ counts: [Int?]) -> Int {
        let known = counts.compactMap { $0 }, sum = known.reduce(0, +)
        return sum + (counts.count - known.count) * sum / max(known.count, 1)
    }

    /// - Parameters:
    ///   - shown: every row and every empty group that is built, of all lists. The rows too have the type of an empty
    ///     group: it holds the group, the frame and the viewport, which is all that is read here.
    ///   - count: how many items its group has.
    ///   - groups: all of them in their order, with how many items each has. `nil`: it was never built. There may be
    ///     thousands, so they are asked for only when what is in view does not tell.
    ///   - place: how far the middle of the row is below the start of its list, and how high all of that list is.
    static func likelyIndexes<ItemID, GroupID>(
        of row: RowFrame<ItemID, GroupID>, among shown: [EmptyGroupFrame<GroupID>], count: Int, groups: () -> [(id: GroupID, count: Int?)], at place: (depth: CGFloat, height: CGFloat)?
    ) -> [Int] {
        let list = shown.filter { $0.viewport == row.viewport && $0.viewport.map($0.frame.intersects) ?? true }
        // Where its group starts or ends in view, the rows between are counted.
        let above = list.filter { $0.frame.minY < row.frame.minY }, below = list.filter { $0.frame.minY > row.frame.minY }
        if above.contains(where: { $0.group != row.group }) { return [above.count { $0.group == row.group }] }
        if below.contains(where: { $0.group != row.group }) { return [count - 1 - below.count { $0.group == row.group }] }
        guard let place else { return [] }
        // SwiftUI builds all groups above a row, but not those below: one of them may have as many items as the others.
        let others = Set(shown.filter { $0.viewport != row.viewport }.map(\.group)).subtracting([row.group])
        let own = groups().filter { !others.contains($0.id) }, known = own.compactMap(\.count), usual = known.reduce(0, +) / max(known.count, 1)
        let all = own.reduce(0) { $0 + ($1.count ?? usual) }, before = own.prefix { $0.id != row.group }.reduce(0) { $0 + ($1.count ?? usual) }
        let seen = list.map(\.frame).reduce(row.frame) { $0.union($1) }.height / CGFloat(max(list.count, 1))
        // By its share of the list, and by the height of the rows in view.
        return [place.depth / place.height * CGFloat(all), place.depth / max(seen, 1)].map { Int(min(max($0, 0), CGFloat(all))) - before }
    }
}
