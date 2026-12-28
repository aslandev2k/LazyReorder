import Testing
@testable import LazyReorder

private typealias SavedItem = Readme.More.Item
private typealias SavedPart = Readme.More.Part

/// The README's ways to save the new order, run for every move there is between three groups, one of them empty.
struct SavingOrderTests {
    private let start = [SavedPart(id: 1, items: (1...4).map { SavedItem(id: $0) }), SavedPart(id: 2, items: (5...6).map { SavedItem(id: $0) }), SavedPart(id: 3, items: [])]

    private func itemIDs(_ groups: [SavedPart]) -> [[Int]] { groups.map { $0.items.map(\.id) } }

    /// The data after each move, and the move as `apply` handed it back.
    private var everyMove: [(groups: [SavedPart], move: LazyReorderMove<Int, Int>)] {
        (1...6).flatMap { itemID in
            start.flatMap { group in
                ([nil] + group.items.map(\.id)).compactMap { beforeItemID in
                    var groups = start
                    let asked = LazyReorderMove(itemID: itemID, toGroupID: group.id, beforeItemID: beforeItemID, in: start, items: \.items)
                    return asked?.apply(to: &groups, items: \.items).map { (groups, $0) }
                }
            }
        }
    }

    /// The rows are kept in another order than their numbers say, as a database keeps them.
    private func numberStore() -> Readme.More.NumberStore {
        let store = Readme.More.NumberStore()
        store.rows = start.flatMap { group in group.items.enumerated().map { Readme.More.NumberedRow(id: $1.id, groupID: group.id, position: $0) } }.reversed()
        return store
    }

    @Test func aNumberInEachRowGivesTheSameOrderWhenReadAgain() async throws {
        let moves = everyMove
        #expect(moves.count > 30)
        for (groups, move) in moves {
            let store = numberStore()
            try await store.save(move.itemID, from: move.source, to: move.destination)
            for group in groups {
                #expect(store.itemIDs(in: group.id) == group.items.map(\.id), "\(move)")
                // No gap and no number twice.
                #expect(store.rows.filter { $0.groupID == group.id }.map(\.position).sorted() == Array(group.items.indices), "\(move)")
            }
        }
    }

    @Test func aRankBetweenTwoOthersGivesTheSameOrderWhenReadAgain() {
        for (groups, move) in everyMove {
            var store = Readme.More.RankStore()
            for group in start { for (index, item) in group.items.enumerated() { store.ranksByItemID[item.id] = (group.id, Double(index)) } }
            store.save(move.itemID, to: move.destination)
            for group in groups { #expect(store.itemIDs(in: group.id) == group.items.map(\.id), "\(move)") }
        }
    }

    /// As the README's `catch` does it: the save throws, and the data is put back.
    @Test func aSaveThatFailsPutsTheItemBack() async throws {
        for (moved, move) in everyMove {
            var groups = moved
            let store = numberStore()
            store.isFailing = true
            await #expect(throws: Readme.More.SaveFailed.self) { try await store.save(move.itemID, from: move.source, to: move.destination) }
            #expect(move.reversedMove.apply(to: &groups, items: \.items) != nil && itemIDs(groups) == itemIDs(start), "\(move)")
        }
    }
}
