# LazyReorder

Drag to reorder for lazy SwiftUI lists on macOS, with drops that land at once.

A Swift package that adds drag and drop reordering to a `LazyVStack` in a `ScrollView`: within a list, between
groups, and between lists, such as the columns of a board. No dependencies, MIT.

**Status: what is listed below works, and there is no release yet. Still to come before the first one: a try
on a Mac with macOS 26. So far it was tried on macOS 27 only.**

SwiftUI's own `reorderable()` needs macOS 27, and a dropped row waits about 0.3 seconds
before it is drawn in its place (measured on macOS 27.3). LazyReorder uses a drag of its
own instead, so that it decides how an item lands. [Which one to take](#lazyreorder-or-swiftuis-own) is below.

## What it does

- Stays lazy: only items in or near the visible area are built, in a list of 10,000 too.
- Drops with no wait: the first frame the app draws after the release has the item in its new place, and nothing slides.
- Shows where the item would land with a line. No other item moves while one is held, but as a group opens or closes
  for the drag.
- Moves items between groups of a list, and between lists of a window, empty ones too.
- Refuses a place by [a rule of your app](#what-may-go-where): by the item, where it comes from and where it would go.
- Takes an item into a closed or empty group by its heading, and opens a group the item is held on.
- Takes items of any height, also when a height changes on screen or while an item is held.
- Scrolls at the edges, to the very start and end of the list.
- Cancels with Esc, with a drop outside, and when the window or the app loses the keyboard.
- Leaves clicks, buttons, text fields and menus in a row as they are.
- Makes the same move without a drag, for a menu, a key or a test of your app.
- Locks single items, and drags by a handle.
- Hands your own views [what the drag does](#what-your-views-can-show): a border around a column, a group that refuses,
  a row that lights up. The line can be [a view of your own](#a-line-of-your-own).
- [Tells your app](#following-a-drag), if it asks, when an item is held, which group it is over and how the drag ended.
- Shows a pulse around the item on a drop, but not with Reduce Motion.
- Takes the [look of your app](#the-look-of-a-drag) for the line, the row left behind, the background of a group and the pulse.

The full list, with numbers, is in [STANDARDS.md](STANDARDS.md). What it does not do is [below](#what-it-does-not-do).

## LazyReorder or SwiftUI's own

| | LazyReorder | SwiftUI's `reorderable()` |
| --- | --- | --- |
| Needs | macOS 26 | macOS 27, iOS 27 |
| Works in | a `LazyVStack` in a `ScrollView` | lists, stacks, grids and custom layouts |
| While an item is held | a line shows the place, the other items stand still unless a group opens or closes | the other items move to show a space |
| After the drop | in its place in the first frame the app draws, with [few exceptions](#what-it-does-not-do) | in its place after about 0.3 seconds (measured on macOS 27.3) |

Take SwiftUI's own for a grid, for iOS, or to drag items out to other apps. Take LazyReorder for a `LazyVStack` where
you can't ask for macOS 27 (not yet tried on macOS 26, see the status above), or where the wait after a drop is too long.
LazyReorder does not work in a `List`: use `onMove` for one on macOS 26.

## Requirements

macOS 26 or later, Swift 6.2.

## How to add it

There is no release yet, so take the branch `main` in your `Package.swift`:

```swift
.package(url: "https://github.com/aslandev2k/LazyReorder.git", branch: "main")
```

And in the target that uses it:

```swift
.product(name: "LazyReorder", package: "LazyReorder")
```

## The shortest example

Put `LazyReorderForEach` in place of `ForEach`, and `lazyReorderContainer` on the scroll view:

```swift
import LazyReorder
import SwiftUI

struct Item: Identifiable {
    let id: Int
    var title: String
}

struct ItemList: View {
    @State private var items = (1...10_000).map { Item(id: $0, title: "Item \($0)") }

    var body: some View {
        ScrollView {
            LazyVStack {
                LazyReorderForEach(items) { item in
                    Text(item.title).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
            }
        }
        .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
    }
}
```

`move` is called once for each drop that changes the order. Change your data right there, not later: until then the
item is shown in its old place, and the drop has no pulse. To refuse a move, leave your data as it is. The library saves
nothing, so [save the new order](#saving-the-new-order) there too.

In any list, another change that moves the rows, such as showing a bar, belongs right there too: what you put on the
main queue in `move` runs after the library has looked at the list. A scroll may be queued.

When your data is not an array, move the item in your own store. `move.destination.nextItemID` is the item that now
follows it, or `nil` when it is the last one of its group:

```swift
.lazyReorderContainer(for: Item.self) { move in
    store.move(move.itemID, before: move.destination.nextItemID)
}
```

If LazyReorder saved you time, [a star](https://github.com/aslandev2k/LazyReorder) helps other developers find it.
Using it in an app? [Open an issue](https://github.com/aslandev2k/LazyReorder/issues/new) and I will list it here.

## Saving the new order

The library saves nothing: what `LazyReorderForEach` shows is your data, and so is what stays when the app starts again.
Save the new order in `move`. **Change your data first, save it after that**, in this order: the data at once, so that the
first frame is right, and the save without waiting for it.

A move says where the item was and where it is now:

| | |
| --- | --- |
| `itemID` | the item that moves |
| `source` | where it was: of a drop, right before the release |
| `destination` | where it is now |
| `wasDroppedOnHeading` | no place was chosen, see [Closed and empty groups](#closed-and-empty-groups) |

`source` and `destination` are each a `LazyReorderPlace`:

| | |
| --- | --- |
| `groupID` | the group, as given to `LazyReorderForEach` |
| `indexInGroup` | from 0, counted with the moved item itself taken out |
| `previousItemID` | the item before it, `nil` for the first |
| `nextItemID` | the item after it, `nil` for the last |

`apply` moves the item and hands back the move as it was made in your data, or `nil` when nothing changed. **Save that
one.** The list may not know yet what your app changed right before the release, so `move.source` can be behind, and what
`apply` hands back is not:

```swift
.lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
    // The data first, so that the first frame is right. Then the saving.
    guard let move = move.apply(to: &groups, items: \.items) else { return }
    Task {
        do {
            try await store.save(move.itemID, from: move.source, to: move.destination)
        } catch {
            move.reversedMove.apply(to: &groups, items: \.items)
        }
    }
}
```

Inside `withAnimation`, when you don't use what `apply` hands back, write `_ = withAnimation { move.apply(to: &items) }`:
without `_ =` the compiler warns that the result is not used.

When the save fails, `move.reversedMove` puts the item back, and it serves an undo too. Its `apply` changes nothing and
hands back `nil` when the item, its old group or the item that followed it is gone: then read your store again. Save one
move after the other: when two are saved at once and the first fails, it is undone in the order as it is by then.

**The index or the ids?** `indexInGroup` counts the items you give to `LazyReorderForEach`. So it is the place in your
database only when that is all of the group, in your order. At the destination it is where the item stands in the new
order, also when it moved down: no 1 is to be taken away, and it is not an offset for `move(fromOffsets:toOffset:)`. In a
list that is filtered, use `previousItemID` and `nextItemID`: they name the items, wherever those are in your data.

A number in each row, 0, 1, 2: close the gap, make room, then place the item.

```swift
guard let moved = rows.first(where: { $0.id == itemID }) else { return }
for row in rows where row.groupID == source.groupID && row.position > source.indexInGroup { row.position -= 1 }
for row in rows where row.id != itemID && row.groupID == destination.groupID && row.position >= destination.indexInGroup { row.position += 1 }
moved.groupID = destination.groupID
moved.position = destination.indexInGroup
```

A rank between two others writes the moved item alone. After many moves into one gap a `Double` has no room left
between the two: number the group anew then.

```swift
let rank: Double = switch (rank(of: destination.previousItemID), rank(of: destination.nextItemID)) {
case (let previous?, let next?): (previous + next) / 2
case (let previous?, nil): previous + 1
case (nil, let next?): next - 1
case (nil, nil): 0
}
ranksByItemID[itemID] = (destination.groupID, rank)
```

A store in which each item names the next one writes the items beside the old place and beside the new one:
`previousItemID` and `nextItemID` of both.

## Groups

A list with groups says which one each row is in, and which groups there are:

```swift
ScrollView {
    LazyVStack {
        ForEach(groups) { group in
            Text(group.title)
            LazyReorderForEach(group.items, in: group.id) { item in
                Row(item: item)
            } empty: {
                Text("No items").frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
.lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
    move.apply(to: &groups, items: \.items)
}
```

- Give the container the ids of all groups in the order they are shown, empty ones too. A group that
  is not among them takes no item and gives none away.
- Two `LazyReorderForEach` in one container, such as pinned items and others, are two groups: give each an id of its
  own. With the same one, or none, only the rows of one of them can be dragged. A debug build says so when it is tried.
- `empty:` is what a group shows while it has no items. An item can be dropped on it, and its
  background changes then, as wide as the view is. Left out, or with nothing inside, it is a clear
  space 32 points high.
- Over a heading, the upper half means the end of the group above, the lower half the start of the
  one below. A heading that lies over rows is another matter, see below, and so is that of a group that is closed or
  empty and [takes the item](#closed-and-empty-groups).
- `move.destination.groupID` is the group the item was dropped into, `move.source.groupID` the one it came from.

## Headings

Wrap your heading in `LazyReorderHeading`, above all one that stays in view. SwiftUI tells nobody where a heading is,
so without it the library can't know that a row lies under one:

```swift
ScrollView {
    LazyVStack(pinnedViews: .sectionHeaders) {
        ForEach(groups) { group in
            Section {
                LazyReorderForEach(group.items, in: group.id) { item in
                    Row(item: item)
                }
            } header: {
                LazyReorderHeading(of: group.id) {
                    Text(group.title).frame(maxWidth: .infinity, alignment: .leading).background(.background)
                }
            }
        }
    }
}
.lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
    move.apply(to: &groups, items: \.items)
}
```

In a list without groups it takes no id:

```swift
ScrollView {
    LazyVStack(pinnedViews: .sectionHeaders) {
        Section {
            LazyReorderForEach(items) { item in
                Row(item: item)
            }
        } header: {
            LazyReorderHeading {
                Text("All items").frame(maxWidth: .infinity, alignment: .leading).background(.background)
            }
        }
    }
}
.lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
```

- A press on the heading starts no drag. Its clicks, buttons and menu work as before, and it looks as you made it.
- An item that is dropped on a heading that lies over rows goes to the first place that is seen right below it, and the
  line is there while the item is over the heading. The list still scrolls while the item is held near its top.
- The id of the group is of the same type as those you give to the container.
- A heading that scrolls with the list can be wrapped too. A press on it starts no drag either, and in the middle of the
  view a drop on its halves means what is said under [Groups](#groups).

## Closed and empty groups

A group that can be closed, or that should not keep a space while it is empty, takes a held item by its heading. Give
its `LazyReorderForEach` `isOpen:`, and wrap its heading in `LazyReorderHeading`:

```swift
ScrollView {
    LazyVStack(alignment: .leading) {
        ForEach($groups) { $group in
            LazyReorderHeading(of: group.id) { heading in
                Button {
                    group.isOpen.toggle()
                } label: {
                    Label(group.title, systemImage: group.isOpen || heading.isOpenedByDrag ? "chevron.down" : "chevron.right")
                        .bold(heading.isTargeted && heading.acceptsHeldItem)
                }
                .buttonStyle(.plain)
            }
            LazyReorderForEach(group.items, in: group.id, isOpen: group.isOpen) { item in
                Row(item: item)
            }
        }
    }
}
.lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
    move.apply(to: &groups, items: \.items)
    // Dropped on the heading: open that group, to show where the item went.
    if move.wasDroppedOnHeading, let index = groups.firstIndex(where: { $0.id == move.destination.groupID }) {
        groups[index].isOpen = true
    }
}
.lazyReorderHeadingBehavior(opensGroupAfter: .seconds(1), closesGroup: .whenDragEnds, acceptsDrop: true)
```

- Give all items of the group, also while it is closed. The library shows the rows while `isOpen` is true or the held
  item has opened the group, and never writes to your data.
- While a group shows no rows, all of its heading takes the item, and its background changes then. A group that is
  empty has no space of its own. An open group with rows is as any other.
- A drop on the heading puts the item into the group. `move.wasDroppedOnHeading` says so, for an app that places it itself;
  `move.apply` puts it at the end.
- An item that is held on the heading for a second opens the group for the time of the drag, and can be dropped between
  its rows, or in the space of an empty one. `heading.isOpenedByDrag` says so, for your arrow.
- `heading.isTargeted` says that the item is over the heading of a closed or empty group, and
  `heading.acceptsHeldItem` whether a drop there puts it into the group: see [What your views can show](#what-your-views-can-show).
  A drop moves nothing with `acceptsDrop: false`, or when the item is in that group already.
- `lazyReorderHeadingBehavior(opensGroupAfter:closesGroup:acceptsDrop:)` goes around the headings and sets it, both on by
  default: `opensGroupAfter: nil` opens no group, and `acceptsDrop: false` takes no drop. `closesGroup:` says when an opened
  group closes: `.whenDragEnds` at the end of the drag, `.whenPointerLeaves` as soon as the pointer leaves it,
  `.afterPointerLeaves(_:)` so long after it left. The last two can move rows under the pointer.
- At the end of a drag every group is as your app says. To keep one open, set that in `move`: set later, a frame shows
  it closed.
- After the drop the list stays where it was, though a group above has closed. Near the start of a list there is nothing
  to scroll back, and then what is below the closed group moves up. When the item is not shown, the pulse goes around
  the heading of its group.
- A group that refuses the item, with `acceptsDrop` or with [`allowsMove:`](#what-may-go-where), does not change its
  background and does not open.
- A closed group needs its heading wrapped: without one it takes nothing, and a debug build says so. A group without
  `isOpen:` behaves as described above.

## Two lists and more

To move items between lists too, put one container around all of them and give it the groups of all.
Each list is a `ScrollView` of its own. `acceptsDrop` refuses an item for a group:

```swift
HStack {
    ForEach(columns) { column in
        ScrollView {
            LazyVStack {
                LazyReorderForEach(column.items, in: column.id, acceptsDrop: { !$0.isDraft }) { item in
                    Row(item: item)
                }
            }
        }
    }
}
.lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
    move.apply(to: &columns, items: \.items)
}
```

- `acceptsDrop` is asked when the item comes to a group, also when it comes back, again when your data have changed and
  once more at the release, not on each movement. A group that refuses it shows no line and takes nothing. Within its own
  group an item can always be moved, unless [`allowsMove:`](#what-may-go-where) says no.
- An empty list with nothing else in it takes an item anywhere, and all of it changes its background.
- The container can also go around a `NavigationSplitView` with lists in its columns, as long as `scaleEffect` does not
  scale that split view.

## What may go where

`canDrag` and `acceptsDrop` are each about one thing. A rule that depends on the item, on where it comes from and on where
it would go at once is `allowsMove:` on the container. It gets the item and the very move that a drop would make. Here a
card goes on and never back, a column has a limit, and pinned cards stay on top:

```swift
struct Board: View {
    @State private var columns = [Column(id: 0, cards: [Card(id: 0, isPinned: true), Card(id: 1)]), Column(id: 1)]

    var body: some View {
        HStack {
            ForEach(columns) { column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(column.cards, in: column.id) { card in
                            Text(card.title)
                                .contextMenu { menu(for: card, in: column.id) }
                        }
                    }
                }
            }
        }
        .lazyReorderContainer(for: Card.self, in: columns.map(\.id)) { move in
            move.apply(to: &columns, items: \.cards)
        } allowsMove: { card, move in
            allowsMove(card, move)
        }
    }

    /// One rule for the whole board, for a drag and for a menu.
    func allowsMove(_ card: Card, _ move: LazyReorderMove<Card.ID, Column.ID>) -> Bool {
        guard let from = columns.firstIndex(where: { $0.id == move.source.groupID }),
              let to = columns.firstIndex(where: { $0.id == move.destination.groupID })
        else { return false }
        // A card goes on, never back.
        if to < from { return false }
        // A column that is full takes no more.
        if to != from && columns[to].cards.count >= columns[to].limit { return false }
        // Pinned cards stay on top. The index counts without the card itself, so the count does too.
        let pinnedCount = columns[to].cards.filter { $0.isPinned && $0.id != card.id }.count
        return card.isPinned ? move.destination.indexInGroup <= pinnedCount : move.destination.indexInGroup >= pinnedCount
    }

    @ViewBuilder func menu(for card: Card, in columnID: Column.ID) -> some View {
        ForEach(columns.filter { $0.id != columnID }) { column in
            // Below the pinned cards: a place that is right for a card of either kind.
            let nextCardID = column.cards.first { !$0.isPinned }?.id
            let move = LazyReorderMove(itemID: card.id, toGroupID: column.id, beforeItemID: nextCardID, in: columns, items: \.cards)
            if let move, allowsMove(card, move) {
                Button("Move to \(column.title)") { move.apply(to: &columns, items: \.cards) }
            }
        }
    }
}
```

- A place it refuses shows no line and no background, and a drop there moves nothing. The library picks no other place.
- An item is dropped only where `canDrag`, `acceptsDrop` and `allowsMove` all say yes. Its own place is never asked about,
  the rest of its own group is.
- It is asked when the pointer means another move, again when your data have changed, and once more at the release, not on
  each movement. A view that [reads whether a group takes the item](#what-your-views-can-show) has it asked about the end of
  that group too. Over the heading of a closed or empty group it is asked about the end of that group, with
  `move.wasDroppedOnHeading`, and a group that it refuses does not open.
- The list scrolls while it is asked: answer at once, change nothing in it, and look nothing up over the network. A rule
  that has to wait for a server is not for this.
- Data that SwiftUI is not told of count from the next of those times on.
- For a move your app makes itself, ask the same function, so that a menu shows only what is allowed, as above. SwiftUI
  builds the menu of every row with the row: with many items, make the move in the action of the button and ask there.

## Locks and handles

`canDrag` locks single items: they can't be dragged, and others can still be moved past them. `lazyReorderHandle` makes
a view in a row the only part that starts a drag. Make it at least 24 by 24 points:

```swift
LazyReorderForEach(items, canDrag: { !$0.isLocked }) { item in
    HStack {
        Text(item.title)
        Spacer()
        Image(systemName: "line.3.horizontal")
            .frame(width: 24, height: 24)
            .lazyReorderHandle()
    }
}
```

`isEnabled: false` turns dragging off for all of a container. Clicks and menus still work:

```swift
.lazyReorderContainer(for: Item.self, isEnabled: !isReadOnly) { move in move.apply(to: &items) }
```

## Without dragging

Not everybody can drag. For a menu, a key or a test of your app, make the move yourself and give it to the code that
takes a drop. Here `store` is the one with a number in each row from [Saving the new order](#saving-the-new-order):

```swift
struct MenuList: View {
    @Binding var groups: [Part]
    let store: NumberStore

    var body: some View {
        ScrollView {
            LazyVStack {
                ForEach(groups) { group in
                    Text(group.title)
                    LazyReorderForEach(group.items, in: group.id) { item in
                        Row(item: item)
                            .contextMenu { menu(for: item.id, in: group.id) }
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, in: groups.map(\.id), move: perform)
    }

    /// A drop and the menu both end here: the data first, then the saving.
    func perform(_ move: LazyReorderMove<Item.ID, Part.ID>?) {
        guard let move = move?.apply(to: &groups, items: \.items) else { return }
        Task {
            do {
                try await store.save(move.itemID, from: move.source, to: move.destination)
            } catch {
                move.reversedMove.apply(to: &groups, items: \.items)
            }
        }
    }

    @ViewBuilder func menu(for itemID: Item.ID, in groupID: Part.ID) -> some View {
        Button("Move Up") { perform(LazyReorderMove(itemID: itemID, stepsForwardInGroup: -1, in: groups, items: \.items)) }
        Button("Move Down") { perform(LazyReorderMove(itemID: itemID, stepsForwardInGroup: 1, in: groups, items: \.items)) }
        Button("Move to Top") {
            let firstItemID = groups.first { $0.id == groupID }?.items.first?.id
            perform(LazyReorderMove(itemID: itemID, toGroupID: groupID, beforeItemID: firstItemID, in: groups, items: \.items))
        }
        ForEach(groups.filter { $0.id != groupID }) { other in
            Button("Move to \(other.title)") {
                perform(LazyReorderMove(itemID: itemID, toGroupID: other.id, beforeItemID: nil, in: groups, items: \.items))
            }
        }
    }
}
```

| | |
| --- | --- |
| `LazyReorderMove(itemID:toGroupID:beforeItemID:in:items:)` | into a group, before an item there, or to its end with `nil` |
| `LazyReorderMove(itemID:stepsForwardInGroup:in:items:)` | some steps on in its own group: `-1` is one up, `1` one down |
| `LazyReorderMove(itemID:beforeItemID:in:)` | as the first one, in a list without groups |
| `LazyReorderMove(itemID:stepsForward:in:)` | as the second one, in a list without groups |

- Each gives `nil` when there is no move: the item, the group or the item to go before is not there, the steps lead out of
  the group, or the item is at that place already. So "Move Up" does nothing for the first item of a group, and "before the
  item that follows it" is no way to move it down.
- Make the move in the action of the button, not while the menu is built: SwiftUI builds the menu of every row together
  with the row, and each move looks through your data.
- Read `groups` in the action, not the `group` that the row was made with, which can be an old one.
- `move` is not called for your own move, nothing is told to `onDragChange:`, there is no pulse, and the list does not scroll. When the item may be out of
  view afterwards, scroll to it.
- `canDrag`, `acceptsDrop` and `allowsMove` are not asked. Leave out the entries your list would not allow: for
  `allowsMove:`, ask your function with the move, as under [What may go where](#what-may-go-where).

A list without groups names no group:

```swift
struct MenuListWithoutGroups: View {
    @Binding var items: [Item]

    var body: some View {
        ScrollView {
            LazyVStack {
                LazyReorderForEach(items) { item in
                    Row(item: item)
                        .contextMenu { menu(for: item.id) }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, move: perform)
    }

    func perform(_ move: LazyReorderMove<Item.ID, LazyReorderSingleGroup>?) {
        move?.apply(to: &items)
    }

    @ViewBuilder func menu(for itemID: Item.ID) -> some View {
        Button("Move Up") { perform(LazyReorderMove(itemID: itemID, stepsForward: -1, in: items)) }
        Button("Move Down") { perform(LazyReorderMove(itemID: itemID, stepsForward: 1, in: items)) }
        Button("Move to Top") { perform(LazyReorderMove(itemID: itemID, beforeItemID: items.first?.id, in: items)) }
    }
}
```

## What your views can show

A column with a border, a heading that turns red where it refuses, words of its own in an empty group, a row that lights
up. A `LazyReorderGroupReader` hands your view what the drag does with one group, `LazyReorderHeading` hands the same to
a heading, and a `LazyReorderRowReader` hands [a row](#a-row-that-lights-up) its part of it. Here each column has a border, red where it takes no draft, and the library's own background of an empty
group is off:

```swift
struct MarkedColumns: View {
    @State private var columns = parts

    var body: some View {
        HStack {
            ForEach(columns) { column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(column.items, in: column.id, acceptsDrop: { !$0.isDraft }) { item in
                            Row(item: item)
                        } empty: {
                            LazyReorderGroupReader(of: column.id) { group in
                                Text(group.isTargeted && !group.acceptsHeldItem ? "Not here" : "No items")
                                    .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                .background {
                    LazyReorderGroupReader(of: column.id) { group in
                        // Blue where the item would land, faint where it could, red where the column refuses it.
                        RoundedRectangle(cornerRadius: 8).stroke(
                            group.isTargeted ? group.acceptsHeldItem ? Color.blue : .red : group.acceptsHeldItem ? .blue.opacity(0.2) : .clear,
                            lineWidth: 2
                        )
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
            move.apply(to: &columns, items: \.items)
        }
        .lazyReorderStyle(targetedGroupBackgroundColor: .clear)
    }
}
```

In a list without groups the reader takes no id:

```swift
struct MarkedList: View {
    @State private var items = parts[0].items

    var body: some View {
        ScrollView {
            LazyVStack {
                LazyReorderForEach(items) { item in
                    Row(item: item)
                }
            }
        }
        .background {
            LazyReorderGroupReader { group in
                Color.blue.opacity(group.isTargeted ? 0.05 : 0)
            }
        }
        .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
    }
}
```

The heading of a closed or empty group, which [takes the item](#closed-and-empty-groups) itself:

```swift
struct MarkedHeadings: View {
    @State private var groups = parts

    var body: some View {
        ScrollView {
            LazyVStack {
                ForEach(groups) { group in
                    LazyReorderHeading(of: group.id) { heading in
                        Text(group.title)
                            .bold(heading.isTargeted && heading.acceptsHeldItem)
                            .foregroundStyle(heading.isTargeted && !heading.acceptsHeldItem ? Color.red : .primary)
                    }
                    LazyReorderForEach(group.items, in: group.id, isOpen: group.isOpen, acceptsDrop: { !$0.isDraft }) { item in
                        Row(item: item)
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
            move.apply(to: &groups, items: \.items)
        }
    }
}
```

### A row that lights up

A `LazyReorderRowReader` in the `overlay` or the `background` of a row says what the drag does with that row:

```swift
struct LitRows: View {
    @State private var items = parts[0].items

    var body: some View {
        ScrollView {
            LazyVStack {
                LazyReorderForEach(items) { item in
                    Row(item: item).overlay {
                        LazyReorderRowReader { row in Color.blue.opacity(row.dropLineEdge != nil ? 0.1 : 0) }.allowsHitTesting(false)
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
    }
}
```

- `row.dropLineEdge` is the edge of the row with the line, `.top` or `.bottom`, and `nil` where the line is not at it.
  It is set exactly while the line stands at this row, also at the item's own place.
- `row.isNearestToPointer` says the pointer means a place beside this row, also where the item is refused there and no
  line shows. Only one row is told: the one whose half the pointer is in, or else the nearest of its list.
- An `overlay` needs `.allowsHitTesting(false)`, or the row takes no click. A `background` is not seen behind a row with a
  fill of its own.

### A line of your own

Give the container `dropLine:`, and your view stands where the library's line would, above the picture, and never slides:

```swift
struct DottedLine: View {
    @State private var columns = parts

    var body: some View {
        HStack {
            ForEach(columns) { column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(column.items, in: column.id) { item in
                            Row(item: item)
                        }
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
            move.apply(to: &columns, items: \.items)
        } dropLine: { line in
            Rectangle().frame(width: line.length, height: 2).overlay(alignment: .leading) { Circle().frame(width: 8, height: 8) }
        }
    }
}
```

- It gets `line.length`, how far the line goes across its row, and `line.groupID`, the group the item would land in. It is
  offered that length and the thickness of the library's line, and stands at its start, halfway up.
- Without `dropLine:` the line is the library's. With it `dropLineColor:` paints nothing: paint your view yourself.
- It is evaluated when the length or the group changes, not when the line only moves.

### What the views are told

| Value | `true` |
| --- | --- |
| `group.isTargeted` | the pointer means a place in this group: a row, its space, or its heading while that takes items. Also where the group refuses the item |
| `group.acceptsHeldItem` | an item is held and this group takes it: where the pointer is, or, while the pointer is elsewhere, at its end |
| `heading.isTargeted` | the item is over the heading of a closed or empty group, also one that refuses it |
| `heading.acceptsHeldItem` | a drop on this heading puts the item into the group |
| `heading.isOpenedByDrag` | the group is open because the item was held on its heading |

- All are `false` or `nil` while nothing is held, the values of a row too. In the item's own group `acceptsHeldItem` is `true` too, though a drop in its own
  place moves nothing.
- A view that reads `acceptsHeldItem` of a group the pointer is not in makes the library ask about the end of that group:
  `acceptsDrop`, and `allowsMove:` with a move to there. Only groups whose views are built are asked, once each, and
  again when your data have changed or a list is built, as while a list scrolls. A group whose rows have never been built,
  as one far off screen, is `false` until they are.
- The values follow the line a frame later, at most once a frame, and only for the newest place: what was passed on the way
  is never told. At the end of the drag all are taken back in the first frame, with no animation.
- A reader whose group or row the item was in, and left, is built anew at the end of the drag, so that nothing of an
  animation is left: its `@State` is lost then. So is one in a row whose line went from one of its edges to the other. A heading is not, nor a reader with a `LazyReorderForEach` in it: there an animation
  that began before the release runs out.

To keep a reaction light:

- Put the reader in the `background` or an `overlay` of a view, not around it: then only what it shows is evaluated. An
  overlay needs `.allowsHitTesting(false)`: one that takes clicks keeps the list from scrolling at its edges.
- Read only what you show. A view that reads one value is evaluated only when that one changes.
- Change paint, such as a color, an opacity or a border, not size: a row that moves under the pointer changes where the
  item lands.
- Answer at once: your closure runs on the main thread, and the picture stands still while it works.

## Following a drag

Your app can be told of each drag, to show a bar while an item is held, or to note how drags end. To mark a column or a
heading, [let the view read it](#what-your-views-can-show). Give the container `onDragChange:`. It is given a `LazyReorderDrag`, which says all there is to know each time:

```swift
@Observable final class BoardDrag {
    var targetedColumnID: Part.ID?
}

struct FollowedColumns: View {
    @State private var columns = parts
    @State private var board = BoardDrag()

    var body: some View {
        HStack {
            ForEach(columns) { column in
                ScrollView {
                    LazyVStack {
                        LazyReorderForEach(column.items, in: column.id) { item in
                            Row(item: item)
                        }
                    }
                }
                .background { ColumnMark(board: board, columnID: column.id) }
            }
        }
        .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
            move.apply(to: &columns, items: \.items)
        } onDragChange: { drag in
            board.targetedColumnID = drag.targetedGroupID
        }
    }
}

/// A view of its own: only it is evaluated when the item comes to another column.
struct ColumnMark: View {
    let board: BoardDrag
    let columnID: Part.ID

    var body: some View {
        board.targetedColumnID == columnID ? Color.accentColor.opacity(0.1) : Color.clear
    }
}
```

`drag.event`, a `LazyReorderDragEvent`, says what happened:

| `drag.event` | When |
| --- | --- |
| `.began` | an item is held |
| `.targetChanged` | it is over another group or over none, or whether it is taken there has changed |
| `.dropped` | `move` was just called, and `drag.completedMove` is what it was given, also when your app left its data as they were |
| `.droppedWithoutMove` | it was let go over a group and nothing moves: in its own place, or where it is not taken |
| `.cancelled` | Esc, a drop outside all groups, the window or the app lost the keyboard, the list or the item went away or the item was locked, or dragging was turned off |

```swift
struct DragStatus {
    var text = ""
    var lastEnd: LazyReorderDragEvent?

    mutating func note(_ drag: LazyReorderDrag<Item.ID, Part.ID>) {
        if !drag.isInProgress { lastEnd = drag.event }
        switch drag.event {
        case .began:
            text = "Item \(drag.itemID) taken from group \(drag.source.groupID)"
        case .targetChanged where drag.targetedGroupID == nil:
            text = "Out of group \(drag.targetedGroupIDBeforeChange ?? 0)"
        case .targetChanged where !drag.targetAcceptsHeldItem:
            text = "Not taken there"
        case .dropped:
            text = "Moved to group \(drag.completedMove?.destination.groupID ?? 0)"
        case .droppedWithoutMove:
            text = "Nothing moved"
        case .cancelled:
            text = "Cancelled"
        default:
            text = ""
        }
    }
}
```

- `drag.isInProgress` says whether the item is still held. `drag.itemID` and `drag.source` say which item, and where it was
  taken from, as your data is now. `drag.targetedGroupID` is the group it is over, also one that refuses it.
  `drag.targetAcceptsHeldItem` says whether it is taken where the pointer is: with `allowsMove:` that can differ from
  place to place in one group. In a list without groups a `targetedGroupID` says only `nil` or not.
- Never on each pointer move. What happens while the item is held is told a frame later, at most once a frame, and then the
  newest only.
- The end is not put off: it is told right after `move`, in the same update, so your app's first picture after the release
  has the new order and the end of the drag. Of a drag shorter than a frame, the begin is told at its end too.
- Every drag that was told to begin is told to end, once. An app that quits while an item is held is told nothing more.
- Your own moves are no drags: see [Without dragging](#without-dragging).

While an item is held, do not delete it or lock it, turn dragging off, or open a window or an alert: each of them cancels
the drag. Keep the closure light, as it runs on the main thread. And read what you keep of it in a view of its own, as
`ColumnMark` does: a view that holds the list builds its rows again when what it reads changes.

At the end of a drop animations are off, as for `move`: `.animation(_:value:)` does nothing there. `withAnimation` does
animate, and after a move SwiftUI then evaluates the view that holds the list a second time. Do not run a modal window in
`move` or at the end of a drag, as the first picture would wait for it: start it in a `Task`.

## The picture and the pulse

A picture of the row follows the pointer, held at the point where you took it. To put a look of your own around it, give
`preview:` two values: `rowPicture` is the row as it was at the press, so your app builds it only once.

```swift
.lazyReorderContainer(for: Item.self) { move in
    move.apply(to: &items)
} preview: { _, rowPicture in
    rowPicture.shadow(radius: 8).scaleEffect(1.03).opacity(0.9)
}
```

With a badge, and with a background for a row that has none of its own:

```swift
.lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
    move.apply(to: &groups, items: \.items)
} preview: { item, rowPicture in
    rowPicture
        .background(.background, in: .rect(cornerRadius: 6))
        .shadow(radius: 8)
        .overlay(alignment: .topTrailing) {
            if item.isDraft { Text("Draft").padding(4).background(.tint, in: .capsule) }
        }
}
```

- The point where you took the row stays at the pointer, whatever padding, scale or turn you put around `rowPicture`. Where
  the item lands depends on the pointer alone.
- A shadow is not cut off at the edge of the list. Only the window cuts it, or a view of yours that clips the container.
- A row without a background of its own gives a picture that is clear between its letters, so a shadow falls from the
  letters. Give it `.background(...)` first. The library fills nothing in by itself.
- It is a picture: what changes in the row after the press is not in it. What you put around it follows your app.
- It has the pixels of the row, so a scale much above 1 makes it soft. For a large one, draw a view of your own.
- Show a shadow or a scale from the first frame. A size or a place that you animate is not followed on its way, so the
  picture can be off its point meanwhile. A shadow and an opacity may be animated.
- When the compiler says of such a closure that it "expects 1 argument, but 2 were used", the mistake is inside the closure,
  not in its two values.

To draw something else in its place, give `preview:` the item alone. `showsDropPulse: false` gives a drop without the
pulse, one band that goes once around the item:

```swift
.lazyReorderContainer(for: Item.self, showsDropPulse: false) { move in
    move.apply(to: &items)
} preview: { item in
    Text(item.title).padding(8).background(.tint, in: .capsule)
}
```

- Your preview may have any size. It is offered the size of what is seen of the row, so `.frame(maxWidth: .infinity)` makes
  it as wide.
- What you set on the rows, such as a font, does not reach a view you draw. Set it in `preview:`, or around the container.
  `rowPicture` has it already.
- The line, and the background of an empty group or a heading while an item is over it, have the color of `.tint` on the
  container. The pulse has the accent color that macOS gives your app, not your `.tint`. To give each its own color, see
  [The look of a drag](#the-look-of-a-drag).

## The look of a drag

`lazyReorderStyle` draws what the library draws in the look of your app. Put it around the container, for all of its lists,
around the `ScrollView` of one list, or around one `LazyReorderHeading`. What you leave out stays as set further out, and
in the end as it is without the modifier. Here all lists share a thickness, a dimming and a pulse, each list has a line of
its own color, and a heading shows by its own text that it takes the item:

```swift
HStack {
    ForEach(columns) { column in
        ScrollView {
            LazyVStack {
                LazyReorderHeading(of: column.id) { heading in
                    Text(column.title).bold(heading.isTargeted && heading.acceptsHeldItem)
                }
                .lazyReorderStyle(targetedGroupBackgroundColor: .clear)
                LazyReorderForEach(column.items, in: column.id, isOpen: column.isOpen) { item in
                    Row(item: item)
                }
            }
        }
        .lazyReorderStyle(dropLineColor: column.color)
    }
}
.lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
    move.apply(to: &columns, items: \.items)
}
.lazyReorderStyle(dropLineThickness: 4, heldRowOpacityInList: 0.2, dropPulseColor: .orange, dropPulseCornerRadius: 12)
```

- Around one list, not around its `LazyReorderForEach`: a row that comes into a group from another one keeps what is around
  the rows of its old group.
- The row left behind has the look of its own list. The line, the background and the pulse have that of the place they are at.
- The background lies over what is there, so a color that lets nothing through hides it: give it an opacity, such as
  `.blue.opacity(0.2)`. `.clear` draws none, and your views
  [are told all the same](#what-your-views-can-show).

| What is seen of a drag | As it is | How to change it, or why it is fixed |
| --- | --- | --- |
| Color of the line | the `.tint` of the container | `dropLineColor:` |
| Thickness of the line | 2 points | `dropLineThickness:`, at least 1, so that there is always a line |
| Where the line is, how wide | in the middle between two rows, as wide as the row | Fixed: it says where the item lands |
| What the line looks like | a bar with round ends | `dropLine:` draws your own view there |
| Order of the line and the picture | the line above, with no animation | Fixed: the picture never hides where the item would land |
| The row of the held item | 40 % of it is seen | `heldRowOpacityInList:`, from 0 to 1. Its place and size are fixed: no item moves |
| Color of the background of an empty group, or of a heading that takes the item | `.tint` at 15 % | `targetedGroupBackgroundColor:` |
| Corners of that background | 6 points | `targetedGroupBackgroundCornerRadius:` |
| Color of the pulse | the accent color of macOS | `dropPulseColor:` |
| Corners of the pulse | 6 points, at most half of the row | `dropPulseCornerRadius:`, those of your rows |
| Whether there is a pulse | yes, never with Reduce Motion | `showsDropPulse: false` on the container |
| Width and time of the pulse | grows to 12 points, gone 0.7 s after the drop at the latest | Fixed: it moves nothing and is soon out of the way |
| Picture at the pointer | the row as it was taken | `preview:`, around `rowPicture` or in its place |
| The point of the picture that is at the pointer | where the row was taken | Fixed: what you took stays in your hand, also through your padding, scale and turn |
| The other rows while an item is held | stand still | Fixed: no item moves, but as a group opens or closes |
| A group that opens under a held item | after 1 s on its heading, closed again after the drag | `lazyReorderHeadingBehavior(opensGroupAfter:closesGroup:)` |
| Scrolling at the edges | faster nearer the edge, and the longer an item is held there | Its speed is fixed: it starts slowly, so that an item taken near an edge does not leap, and gets faster to cross a long list. `scrollDisabled` after the container turns it off |
| Where a row can be taken | anywhere on it | `lazyReorderHandle()` |

## Good to know

- Clicks, double clicks, buttons, text fields and context menus in a row work as before: a drag starts
  only after 4 points.
- No drag starts while another mouse button is down. Once it is up, a new press drags.
- Esc cancels a drag when the window of the list has the keyboard. While no item is held, Esc reaches your app as usual.
  A drag that is cancelled moves nothing, and `move` is not called.
- There is nothing to write for the scrolling at the edges. The wheel and the trackpad scroll while an item is held, too.
- The place beside a row that is cut off at an edge of the list can be out of sight. The list then scrolls on the drop, by
  the least that shows the item.
- In another list SwiftUI builds a new row for the item. It does not keep the keyboard focus or its `@State`, so what must
  stay belongs in your data. Within one list, also from group to group, both stay.

To give the focus back after a move to another list, set your own `@FocusState` in a `Task` in the move. Here `focus` is
`@FocusState private var focus: Item.ID?`, and the field in the row has `.focused($focus, equals: item.id)`. All of the
field's text is selected then, so the next key replaces it.

```swift
.lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
    let was = focus
    move.apply(to: &columns, items: \.items)
    Task { focus = was }
}
```

## What it does not do

Not in the first version: horizontal lists, grids, iOS and dragging several items at once. The library itself moves
nothing by keyboard or VoiceOver: your app can, see [Without dragging](#without-dragging).
It also saves nothing and keeps nothing for the next start of your app, see [Saving the new order](#saving-the-new-order).

What a list has to keep to:

- **A `LazyVStack` in a `ScrollView`, not a `List`.** In a `List` nothing can be dragged.
- **One `ScrollView` for each list**, and lists that do not overlap, as a drawer over a list would.
- **One type of view for the rows of all groups.** Put what differs from group to group inside the closure of the row,
  not around the `LazyReorderForEach`.
- **No `Button` as a whole row or as a handle.** A drag that starts on a button or a text field belongs to that control.
  Use `onTapGesture` for a row that is clicked.
- **`scrollDisabled` after `lazyReorderContainer`.** Directly on the `ScrollView` it is not seen by the library, and the
  list still scrolls at its edges.
- **`disabled` after `lazyReorderContainer`**, or `isEnabled: false`. Directly on the `ScrollView` it does not stop a drag.
- **No list, group or row that is turned or mirrored inside the container**, with `rotationEffect` or a negative
  `scaleEffect`. What is inside a row may be, a handle too.
- **No padding around the stack of a list that may be empty.** With padding only the space of the empty group takes an
  item, not all of the list. For space at the edges use `contentMargins`.

What is not right yet:

- Footers that stay in view (`pinnedViews: .sectionFooters`) are not known to the library, nor is a heading that is not
  wrapped in `LazyReorderHeading`: a press or a drop on one means the row under it.
- With `contentMargins`, in a list wider than about 1,000 points, a small button that floats over the margin can be in the
  picture of an item taken there.
- Between rows of very different heights SwiftUI can lose its place in a long list when an item leaves from above the
  view. After a drop the library looks for the place before the next frame is drawn, for at most 50 ms. When it is not
  found in that time, the list shows another part of itself, as it does without this library, and that drop can take
  0.1 s or more. The library does not look for it:
  - after a drop into an empty group, or of the only item of its group,
  - after a drop on a heading when no group closes,
  - when your move adds or removes other items too,
  - when the list now stands at its very start or end,
  - when only the headings are very tall (1,000 points, say) and all rows have one height.

  SwiftUI does not lose its place each time, so one drop can end in two ways. Where the place was lost and then found,
  the rows after the line stay where they were. Where SwiftUI keeps those before it still instead, the item lands at the
  line, and the list moves by the least that shows it.
- When rows in any list of the container had different heights since it was shown, a far scroll that your app makes
  directly in the move, or directly in `onChange` of your data, can be taken back. Queue it in the move instead, with
  `DispatchQueue.main.async { proxy.scrollTo(move.itemID) }` or `Task { proxy.scrollTo(move.itemID) }`. The library turns
  animations off until the drop is drawn, so for an animated scroll wait a moment first:
  `Task { try? await Task.sleep(for: .milliseconds(20)); withAnimation { proxy.scrollTo(move.itemID) } }`.
- When a button in a row goes away or is disabled while it is pressed, and the pointer is within 12 points of the press, the
  rest of that press can drag the row. From further away nothing is dragged.
- A row with a long press whose `maximumDistance` is above 12 points can't be dragged slowly. SwiftUI's own default is fine.
- When your app moves its window while an item is held and the mouse stands still, the line can be off until the mouse
  moves again. When it resizes the window, or moves the lists inside it, the line is right at once.
- On a Mac with nothing else to do, the system may run your app on its slow cores. There one frame can come late right
  after a drop. The item is in its new place all the same. A drop right after a long scroll at the edge can come two
  frames late.
- When the held item has opened a long group above the place where you let go, it closes again at the release. With 500
  rows in that group the release then takes about 39 ms in one turn of the main thread, 16 of them SwiftUI's own, and one
  frame comes late. The held picture stays for about 56 ms. This is so after a drop, and after a drag that is cancelled.
- A hold that opens a group of 500 rows takes about 23 ms in one turn of the main thread, 17 of them SwiftUI's own.

## Try the demo

```sh
swift run LazyReorderDemo
```

The sidebar has a case for each thing that can be tried by hand: long lists, very different heights,
empty and closed groups, two lists, locked items and more. Each one says what to try and what to expect,
and shows the moves the app was told of. Command-R puts it back as it was at the start.

Every case is dragged with the library. On macOS 27 the picker below the lists changes to SwiftUI's own
`reorderable()`, where that can do the same, to compare the two. In the first case, turn on Record to see what each
drop did.

The demo can also drag by itself and print how smooth it was, from a release build. It ends with code 2 when a limit of
[STANDARDS.md](STANDARDS.md) is missed or not proven. `closing` drops into a list in which a group of 500 rows, which
the held item had opened above it, closes again:

```sh
swift run -c release LazyReorderDemo --measure library
swift run -c release LazyReorderDemo --measure closing
swift run -c release LazyReorderDemo --help
```

Or drag by itself and say of each thing if it is right, here for scrolling at the edges, for groups,
for two lists, for clicks, the menu and hover, for what cancels a drag, for locks and handles, and for heights that
change. It ends with code 1 when one is not:

```sh
swift run LazyReorderDemo --check edges
swift run LazyReorderDemo --check groups
swift run LazyReorderDemo --check lists
swift run LazyReorderDemo --check controls
swift run LazyReorderDemo --check cancel
swift run LazyReorderDemo --check locks
swift run LazyReorderDemo --check heights
```

## License

MIT, see [LICENSE](LICENSE).
