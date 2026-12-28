import AppKit
// Not @testable: what an app can write.
import LazyReorder
import SwiftUI
import Testing

private typealias AppItem = Readme.More.Item
private typealias AppPart = Readme.More.Part

/// Moves that an app makes itself, without a drag.
struct MoveWithoutDragTests {
    private let start = [
        AppPart(id: 1, title: "Group 1", items: (1...4).map { AppItem(id: $0) }),
        AppPart(id: 2, title: "Group 2", items: (5...6).map { AppItem(id: $0) }),
        AppPart(id: 3, title: "Group 3", items: []),
    ]
    private let flatStart = (1...3).map { AppItem(id: $0) }

    private func itemIDs(_ groups: [AppPart]) -> [[Int]] { groups.map { $0.items.map(\.id) } }

    /// The items of each group after the move, `nil` when no move is made.
    private func itemIDs(moving itemID: Int, toGroupID: Int, beforeItemID: Int?) -> [[Int]]? {
        var groups = start
        return LazyReorderMove(itemID: itemID, toGroupID: toGroupID, beforeItemID: beforeItemID, in: groups, items: \.items)?
            .apply(to: &groups, items: \.items).map { _ in itemIDs(groups) }
    }

    private func itemIDs(moving itemID: Int, stepsForwardInGroup steps: Int) -> [[Int]]? {
        var groups = start
        return LazyReorderMove(itemID: itemID, stepsForwardInGroup: steps, in: groups, items: \.items)?
            .apply(to: &groups, items: \.items).map { _ in itemIDs(groups) }
    }

    private func flatItemIDs(moving itemID: Int, stepsForward steps: Int) -> [Int]? {
        var items = flatStart
        return LazyReorderMove(itemID: itemID, stepsForward: steps, in: items)?.apply(to: &items).map { _ in items.map(\.id) }
    }

    @Test func aMoveIsMadeWithAndWithoutGroups() throws {
        var groups = start
        let move = try #require(LazyReorderMove(itemID: 1, toGroupID: 2, beforeItemID: 6, in: groups, items: \.items))
        #expect(move.itemID == 1 && !move.wasDroppedOnHeading)
        #expect(move.source.groupID == 1 && move.source.indexInGroup == 0 && move.source.previousItemID == nil && move.source.nextItemID == 2)
        #expect(move.destination.groupID == 2 && move.destination.indexInGroup == 1 && move.destination.previousItemID == 5 && move.destination.nextItemID == 6)
        let made = move.apply(to: &groups, items: \.items)
        #expect(made == move && itemIDs(groups) == [[2, 3, 4], [5, 1, 6], []])

        let intoEmptyGroup = try #require(LazyReorderMove(itemID: 2, toGroupID: 3, beforeItemID: nil, in: groups, items: \.items))
        #expect(intoEmptyGroup.destination.indexInGroup == 0 && intoEmptyGroup.destination.previousItemID == nil && intoEmptyGroup.destination.nextItemID == nil)
        intoEmptyGroup.apply(to: &groups, items: \.items)
        #expect(itemIDs(groups) == [[3, 4], [5, 1, 6], [2]])

        var items = flatStart
        let flat = try #require(LazyReorderMove(itemID: 3, beforeItemID: 1, in: items))
        #expect(flat.source.indexInGroup == 2 && flat.destination.indexInGroup == 0 && flat.destination.nextItemID == 1)
        flat.apply(to: &items)
        #expect(items.map(\.id) == [3, 1, 2])
        // A part of an array, whose first index is not 0.
        #expect(LazyReorderMove(itemID: 1, stepsForward: -1, in: items[1...]) == nil)
        #expect(LazyReorderMove(itemID: 2, stepsForward: -1, in: items[1...])?.destination.nextItemID == 1)
    }

    @Test func oneUpAndOneDownStopAtTheEnds() {
        #expect(flatItemIDs(moving: 2, stepsForward: -1) == [2, 1, 3])
        #expect(flatItemIDs(moving: 2, stepsForward: 1) == [1, 3, 2])
        #expect(flatItemIDs(moving: 1, stepsForward: 2) == [2, 3, 1])
        #expect(flatItemIDs(moving: 3, stepsForward: -2) == [3, 1, 2])
        for (itemID, steps) in [(1, -1), (3, 1), (2, 2), (2, -2), (2, Int.max), (2, Int.min)] {
            #expect(flatItemIDs(moving: itemID, stepsForward: steps) == nil, "item \(itemID), \(steps) steps")
        }
        #expect(itemIDs(moving: 6, stepsForwardInGroup: -1) == [[1, 2, 3, 4], [6, 5], []])
        #expect(itemIDs(moving: 3, stepsForwardInGroup: 1) == [[1, 2, 4, 3], [5, 6], []])
        // Never into the group above or below.
        #expect(itemIDs(moving: 5, stepsForwardInGroup: -1) == nil)
        #expect(itemIDs(moving: 4, stepsForwardInGroup: 1) == nil)
    }

    @Test func whatIsNotThereMakesNoMove() {
        // The same calls with what is there make a move.
        #expect(itemIDs(moving: 1, toGroupID: 2, beforeItemID: 5) != nil && itemIDs(moving: 1, stepsForwardInGroup: 1) != nil)
        #expect(LazyReorderMove(itemID: 1, beforeItemID: nil, in: flatStart) != nil && flatItemIDs(moving: 1, stepsForward: 1) != nil)

        #expect(itemIDs(moving: 9, toGroupID: 2, beforeItemID: 5) == nil, "no such item")
        #expect(itemIDs(moving: 1, toGroupID: 9, beforeItemID: nil) == nil, "no such group")
        #expect(itemIDs(moving: 1, toGroupID: 2, beforeItemID: 9) == nil, "no item to go before")
        #expect(itemIDs(moving: 1, toGroupID: 2, beforeItemID: 3) == nil, "the item to go before is in another group")
        #expect(itemIDs(moving: 9, stepsForwardInGroup: 1) == nil)
        #expect(LazyReorderMove(itemID: 9, beforeItemID: nil, in: flatStart) == nil)
        #expect(LazyReorderMove(itemID: 1, beforeItemID: 9, in: flatStart) == nil)
        #expect(flatItemIDs(moving: 9, stepsForward: 1) == nil)
        #expect(LazyReorderMove(itemID: 1, stepsForward: 0, in: [AppItem]()) == nil)
    }

    @Test func itsOwnPlaceMakesNoMove() {
        // One place on from each of these is a move.
        #expect(itemIDs(moving: 2, toGroupID: 1, beforeItemID: 4) != nil && itemIDs(moving: 4, toGroupID: 1, beforeItemID: 3) != nil)

        #expect(itemIDs(moving: 2, toGroupID: 1, beforeItemID: 2) == nil, "before itself")
        #expect(itemIDs(moving: 2, toGroupID: 1, beforeItemID: 3) == nil, "before the one that follows it")
        #expect(itemIDs(moving: 4, toGroupID: 1, beforeItemID: nil) == nil, "to the end, where it is")
        #expect(itemIDs(moving: 2, stepsForwardInGroup: 0) == nil)
        #expect(LazyReorderMove(itemID: 2, beforeItemID: 3, in: flatStart) == nil && LazyReorderMove(itemID: 3, beforeItemID: nil, in: flatStart) == nil)
        #expect(flatItemIDs(moving: 2, stepsForward: 0) == nil)
    }

    @Test func aMoveKeptForAWhileLooksAgain() throws {
        var groups = start
        let move = try #require(LazyReorderMove(itemID: 1, toGroupID: 1, beforeItemID: 4, in: groups, items: \.items))
        groups[0].items.insert(AppItem(id: 9), at: 0)
        let made = try #require(move.apply(to: &groups, items: \.items))
        #expect(itemIDs(groups)[0] == [9, 2, 3, 1, 4] && made.source.indexInGroup == 1 && made.destination.indexInGroup == 3)

        var later = start
        later[0].items.removeAll { $0.id == 4 }
        let withoutTheNext = move.apply(to: &later, items: \.items)
        #expect(withoutTheNext == nil && itemIDs(later)[0] == [1, 2, 3])
        later = start
        later[0].items.removeFirst()
        let withoutTheItem = move.apply(to: &later, items: \.items)
        #expect(withoutTheItem == nil && itemIDs(later)[0] == [2, 3, 4])
    }

    /// The data of an app behind the menu of the README.
    private final class AppGroups {
        var groups: [AppPart]
        init(_ groups: [AppPart]) { self.groups = groups }
    }

    /// Presses a button of the README's menu of an item, counted from the top. The buttons of the menu are shown in a
    /// window that is never put on screen, and pressed there: an app can't open a context menu without a pointer.
    private func press(_ entry: Int, of entryCount: Int, in menu: some View) async throws {
        let buttons = MenuButtons(), frame = CGRect(x: 0, y: 0, width: 200, height: 300)
        let view = NSHostingView(rootView: VStack { menu }.buttonStyle(CollectedButtonStyle(buttons: buttons)))
        view.frame = frame
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.contentView = nil }
        try await wait("the \(entryCount) buttons of the menu are shown") {
            view.layoutSubtreeIfNeeded()
            return buttons.pressByTop.count == entryCount
        }
        buttons.pressByTop.sorted { $0.key < $1.key }[entry].value()
    }

    private func wait(_ what: Comment, until isSo: () -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(2)
        while !isSo(), ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(5)) }
        #expect(isSo(), what)
    }

    @Test func theMenuOfTheReadmeMovesUpDownToTheTopAndToAnotherGroup() async throws {
        let app = AppGroups(start), store = Readme.More.NumberStore()
        store.rows = start.flatMap { group in group.items.enumerated().map { Readme.More.NumberedRow(id: $1.id, groupID: group.id, position: $0) } }
        let list = Readme.More.MenuList(groups: Binding(get: { app.groups }, set: { app.groups = $0 }), store: store)
        // From the top of the menu, for an item of Group 1. The other groups come after them, in their order.
        let moveUp = 0, moveDown = 1, moveToTop = 2, moveToFirstOtherGroup = 3, moveToSecondOtherGroup = 4

        /// Presses a button, and waits until the store has the order of the app's groups.
        func expectSaved(_ entry: Int, itemID: Int, groupID: Int, gives expected: [[Int]]) async throws {
            try await press(entry, of: 5, in: list.menu(for: itemID, in: groupID))
            #expect(itemIDs(app.groups) == expected, "entry \(entry) for item \(itemID)")
            try await wait("the store has the order after entry \(entry) for item \(itemID)") { app.groups.map { store.itemIDs(in: $0.id) } == expected }
        }

        try await expectSaved(moveUp, itemID: 3, groupID: 1, gives: [[1, 3, 2, 4], [5, 6], []])
        try await expectSaved(moveDown, itemID: 3, groupID: 1, gives: [[1, 2, 3, 4], [5, 6], []])
        try await expectSaved(moveToTop, itemID: 3, groupID: 1, gives: [[3, 1, 2, 4], [5, 6], []])
        // Nowhere to go: the first one up and to the top, the last one of its group down.
        try await expectSaved(moveUp, itemID: 3, groupID: 1, gives: [[3, 1, 2, 4], [5, 6], []])
        try await expectSaved(moveToTop, itemID: 3, groupID: 1, gives: [[3, 1, 2, 4], [5, 6], []])
        try await expectSaved(moveDown, itemID: 4, groupID: 1, gives: [[3, 1, 2, 4], [5, 6], []])
        try await expectSaved(moveToFirstOtherGroup, itemID: 3, groupID: 1, gives: [[1, 2, 4], [5, 6, 3], []])
        try await expectSaved(moveToSecondOtherGroup, itemID: 5, groupID: 2, gives: [[1, 2, 4], [6, 3], [5]])
    }

    @Test func theMenuOfTheReadmeForAListWithoutGroupsMovesUpDownAndToTheTop() async throws {
        let app = AppItems(flatStart)
        let list = Readme.More.MenuListWithoutGroups(items: Binding(get: { app.items }, set: { app.items = $0 }))
        let moveUp = 0, moveDown = 1, moveToTop = 2
        for (entry, itemID, expected) in [
            (moveUp, 3, [1, 3, 2]), (moveDown, 3, [1, 2, 3]), (moveToTop, 3, [3, 1, 2]),
            // Nowhere to go.
            (moveUp, 3, [3, 1, 2]), (moveToTop, 3, [3, 1, 2]), (moveDown, 2, [3, 1, 2]),
        ] {
            try await press(entry, of: 3, in: list.menu(for: itemID))
            #expect(app.items.map(\.id) == expected, "entry \(entry) for item \(itemID)")
        }
    }

    private final class AppItems {
        var items: [AppItem]
        init(_ items: [AppItem]) { self.items = items }
    }
}

private final class MenuButtons { var pressByTop: [CGFloat: () -> Void] = [:] }

/// Keeps what each button does, by where it stands.
private struct CollectedButtonStyle: PrimitiveButtonStyle {
    let buttons: MenuButtons

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
            buttons.pressByTop[top] = { configuration.trigger() }
        }
    }
}
