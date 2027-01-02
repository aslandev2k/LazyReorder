# LazyReorder

A SwiftUI library for macOS that adds drag and drop reordering to a `LazyVStack` or a `LazyHStack` in a `ScrollView`: within
a list, between groups, and between lists, such as the columns of a board.
[Horizontal lists](#horizontal-lists) says what differs in a `LazyHStack`.

## Requirements

macOS 27 or later, Swift 6.4 or later.

## From the archive

Each release has an archive with the library alone, `LazyReorder-<version>.zip`: the folder `Sources/LazyReorder`, a
`Package.swift` of its own and the license. Unpack it beside the `Package.swift` of your app, and add the folder there:

```swift
.package(path: "LazyReorder")
```

The target that uses it takes `.product(name: "LazyReorder", package: "LazyReorder")`. Keep the name of the folder,
`LazyReorder`: the package goes by it.

## Copy the folder into a target

The folder `Sources/LazyReorder` can also be copied into a target of your app, so that it lies at `LazyReorder/` in the
folder of that target. It is then part of your code: write no `import LazyReorder`, and change what you like. No update
reaches such a copy: to take a new version, copy the folder again, over your changes. Its types and file names are then in
one target with yours, so a type or a file of yours with the same name as one of them can stop the build.

In a `Package.swift`, the target that has the folder needs this:

```swift
exclude: ["LazyReorder/README.md"], swiftSettings: [.defaultIsolation(MainActor.self)]
```

Without `swiftSettings:` it does not build, with errors such as "main actor-isolated default value in a nonisolated
context". The setting is for the whole target, your own code in it too. Without `exclude:` a build warns of a file that is
not handled.

In an Xcode project, set Default Actor Isolation of the target to MainActor (`SWIFT_DEFAULT_ACTOR_ISOLATION`), and take
`README.md` out of the target, or it is copied into your app.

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

## Saving the new order

`move` is called once for each drop that changes the order. Change your data right there, not later: until then the
item is shown in its old place, and the drop has no pulse. To refuse a move, leave your data as it is.

In any list, another change that moves the rows, such as showing a bar, belongs right there too: what you put on the
main queue in `move` runs after the library has looked at the list. A scroll may be queued.

When your data is not an array, move the item in your own store. `move.destination.nextItemID` is the item that now
follows it, or `nil` when it is the last one of its group:

```swift
.lazyReorderContainer(for: Item.self) { move in
    store.move(move.itemID, before: move.destination.nextItemID)
}
```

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
order, also when it moved toward the end: no 1 is to be taken away, and it is not an offset for
`move(fromOffsets:toOffset:)`. In a list that is filtered, use `previousItemID` and `nextItemID`: they name the items, wherever those are in your data.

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

## Horizontal lists

A list that runs from left to right is a `LazyHStack` in a `ScrollView(.horizontal)`. Tell the container with
`listAxis: .horizontal`:

```swift
struct CardList: View {
    @State private var items = (1...10_000).map { Item(id: $0, title: "Card \($0)") }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                LazyReorderForEach(items) { item in
                    Text(item.title).frame(width: 160, height: 80).background(.quaternary, in: .rect(cornerRadius: 8))
                }
            }
        }
        .lazyReorderContainer(for: Item.self, listAxis: .horizontal) { move in move.apply(to: &items) }
    }
}
```

Without `listAxis: .horizontal` an item lands in another place than the line shows, and a debug build says so.

What you can do with a vertical list you can do with this one, with the same names. Where the rest of this guide speaks
of a vertical list, this is what differs:

- Read "left" for "top" or "above", "right" for "bottom" or "below", "width" for "height", and the left half of a row for
  its upper half. A row is still the view of one item. Where text runs from right to left, the list starts at the right,
  and "left" and "right" change places.
- The line is upright, as high as the row, and `dropLineThickness:` is its width. In a
  [`dropLine:` of your own](#a-line-of-your-own) `line.length` is its height: `.frame(width: 2, height: line.length)`.
- A row reads `row.dropLineHorizontalEdge`, `.leading` or `.trailing`, in place of `row.dropLineEdge`, see
  [A row that lights up](#a-row-that-lights-up).
- A [heading](#headings) is a column, and one that stays in view (`pinnedViews: .sectionHeaders` of the `LazyHStack`) stays
  at the leading edge.
- The space of an [empty group](#groups) is 32 points wide and as high as the list offers. Give a list that may start with
  one a height.
- The wheel and the trackpad scroll it as they do without this library.

### In the layouts of your app

- Cards of different heights can be aligned at the top, in the middle or at the bottom. The line is as high as the card it
  is at, and an item is dropped above and below a low card too: all of the height of the list counts.
- A `LazyHStack` with no height of its own takes it from its first card, with this library as without it. Where the cards
  differ, give the list a height.
- Where text runs from right to left and a window gets narrower, SwiftUI (macOS 27) leaves a list that stood at its
  start out of sight of it. The library scrolls it back to its start, also while nothing is held.
- A strip that does not scroll, such as an `HStack` of tabs, works too, with the line and the drop and no scrolling. With
  no `ScrollView` around it, all of its container counts for it, what lies below it as well. So give it a container of its
  own, or one with lists that run the other way: beside a horizontal list that scrolls, an item held over that list can
  land in the strip. There, put the strip in a `ScrollView(.horizontal)`.
- A tab that is a `Button` can't be dragged: use `onTapGesture`.
- The space of an empty group in such a strip is as high as the container offers. Give the strip a height, or a view of
  its own for the empty group (`empty:`).
- An app may show the same items downward in a narrow window and across in a wide one, with `if` and `else`, a container
  in each branch or `AnyLayout`. Change `listAxis:` in the same update as the layout. An item that is held at that moment
  is let go with no move. Where the list stands after the change is up to your app.
- Do not choose between the two with `ViewThatFits`: it builds both, and a row can then show what the other one draws.
  Choose by the width, which `onGeometryChange` tells.

### Vertical and horizontal lists together

One container can hold lists of both kinds, such as a tray of cards above a list of rows. A `LazyHStack` or a
`LazyVStack` that goes another way than the `listAxis:` of the container says so with `lazyReorderListAxis` on its
`ScrollView`:

```swift
struct TrayAboveList: View {
    @State private var columns = parts

    var body: some View {
        VStack {
            ScrollView(.horizontal) {
                LazyHStack {
                    LazyReorderForEach(columns[0].items, in: columns[0].id) { item in
                        Row(item: item)
                    }
                }
            }
            .frame(height: 80)
            .lazyReorderListAxis(.horizontal)
            ScrollView {
                LazyVStack {
                    LazyReorderForEach(columns[1].items, in: columns[1].id) { item in
                        Row(item: item)
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, in: columns.map(\.id)) { move in
            move.apply(to: &columns, items: \.items)
        }
    }
}
```

- Put it on the `ScrollView` of one list, never on one group of it. Outside a container it does nothing.
- Items move between such lists as between any two, into an empty list, an empty group, or a closed one by its heading.
  The line, the halves of a row, the scrolling at the edges and the place after a drop go by the list the pointer is
  over, whatever list the item was taken from.
- A row reads `row.dropLineEdge` in a vertical list and `row.dropLineHorizontalEdge` in a horizontal one; the other is
  `nil`. A [`dropLine:` of your own](#a-line-of-your-own) is asked in both: `line.length` is how far it goes across the
  list, so choose an upright or a flat one by `line.groupID`.
- Where text runs from right to left, the horizontal lists start at the right; the vertical ones stand as they are.
- A list whose axis changes while an item is held, as when a window gets narrow, lets go of it with no move.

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
  space 32 points high. In a horizontal list that space is 32 points wide and as high as the list offers. A list that
  takes its height from what it holds takes it from its first view: where that is this space, it is as high as items of a
  fixed height (32 points while it has seen none), but items that take the height they are offered, such as text that
  wraps, can be pressed flat. Give such a list a height.
- Over a heading, the upper half means the end of the group above, the lower half the start of the
  one below, in a horizontal list its left and its right half, the other way round where text runs from right to left. A
  heading that lies over rows is another matter, see below, and so is that of a group that is closed or empty and
  [takes the item](#closed-and-empty-groups).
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
- A click on a heading at the upper edge of its list reaches no row that lies under it, also where the heading paints nothing,
  and nothing else you have behind the rows. Beside a heading that is narrower than its list the rows are clicked as ever. The
  wheel scrolls the list over a heading too.
- An item that is dropped on a heading that lies over rows goes to the first place that is seen right below it, and the
  line is there while the item is over the heading. The list still scrolls while the item is held near its top.
- The id of the group is of the same type as those you give to the container.
- A heading that scrolls with the list can be wrapped too. A press on it starts no drag either, and in the middle of the
  view a drop on its halves means what is said under [Groups](#groups).
- All of this holds in a horizontal list, a `LazyHStack`, turned by a quarter. A heading is a column there, as high as
  the list offers or as its content, and one that stays in view stays at the left edge: read "left edge" for "upper edge",
  "right of it" for "right below it", "near its left side" for "near its top" and "lower" for "narrower". Where text runs
  from right to left, "left" and "right" change places there.

## Closed and empty groups

A group that can be closed, or that should not keep a space while it is empty, takes a held item by its heading. Give
its `LazyReorderForEach` `isOpen:`, and wrap its heading in `LazyReorderHeading`. Whole pages with such groups are under
[Lists, groups and rows](https://github.com/aslandev2k/LazyReorder/blob/main/Examples/README.md#lists-groups-and-rows)
of the examples.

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
- After the drop the list stays where it was, though a group before it has closed. Near the start of a list there is
  nothing to scroll back, and then what comes after the closed group moves toward the start. When the item is not shown,
  the pulse goes around the heading of its group.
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
card goes on and never back, a column has a limit, and pinned cards stay on top. More rules, each in a whole page, are under
[What may go where](https://github.com/aslandev2k/LazyReorder/blob/main/Examples/README.md#what-may-go-where)
of the examples.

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
takes a drop. Pages that do so, with undo too, are under
[Saving, and moves without a drag](https://github.com/aslandev2k/LazyReorder/blob/main/Examples/README.md#saving-and-moves-without-a-drag)
of the examples. Here `store` is the one with a number in each row from [Saving the new order](#saving-the-new-order):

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
| `LazyReorderMove(itemID:stepsForwardInGroup:in:items:)` | some steps on in its own group: `-1` is one toward its start, `1` one toward its end |
| `LazyReorderMove(itemID:beforeItemID:in:)` | as the first one, in a list without groups |
| `LazyReorderMove(itemID:stepsForward:in:)` | as the second one, in a list without groups |

- Each gives `nil` when there is no move: the item, the group or the item to go before is not there, the steps lead out of
  the group, or the item is at that place already. So "Move Up" does nothing for the first item of a group, and "before the
  item that follows it" is no way to move it one step on.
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
a heading, and a `LazyReorderRowReader` hands [a row](#a-row-that-lights-up) its part of it. The examples show many such
answers, a message over a refused place too, under
[While an item is held](https://github.com/aslandev2k/LazyReorder/blob/main/Examples/README.md#while-an-item-is-held).
Here each column has a border, red where it takes no draft, and the library's own background of an empty group is off:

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
  It is set exactly while the line stands at this row, also at the item's own place. In a horizontal list it is always
  `nil`: there ask `row.dropLineHorizontalEdge`.
- `row.dropLineHorizontalEdge` is the same for a horizontal list: `.leading` where the line is before the item,
  `.trailing` where it is after it, in reading direction. In a vertical list it is always `nil`.
- `row.isNearestToPointer` says the pointer means a place beside this row, also where the item is refused there and no
  line shows. Only one row is told: the one whose half the pointer is in, or else the nearest of its list.
- An `overlay` needs `.allowsHitTesting(false)`, or the row takes no click. A `background` is not seen behind a row with a
  fill of its own.

In a horizontal list, a bar at the side of a row where the line is:

```swift
struct LitCards: View {
    @State private var items = parts[0].items

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack {
                LazyReorderForEach(items) { item in
                    Row(item: item).overlay {
                        LazyReorderRowReader { row in
                            Color.clear.overlay(alignment: row.dropLineHorizontalEdge == .trailing ? .trailing : .leading) {
                                if row.dropLineHorizontalEdge != nil { Color.blue.frame(width: 4) }
                            }
                        }
                        .allowsHitTesting(false)
                    }
                }
            }
        }
        .lazyReorderContainer(for: Item.self, listAxis: .horizontal) { move in move.apply(to: &items) }
    }
}
```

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
  offered that length and the thickness of the library's line, and stands at its start, halfway up, in a horizontal list
  at its top, halfway across.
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
| `.cancelled` | Esc, a drop outside all groups, the window or the app lost the keyboard, the list or the item went away or the item was locked, dragging was turned off, or the axis of a list or the text direction of a horizontal one changed |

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

A picture of the row follows the pointer, held at the point where you took it. Pictures, lines and pulses of whole pages are
under [The look of the drag](https://github.com/aslandev2k/LazyReorder/blob/main/Examples/README.md#the-look-of-the-drag)
of the examples. To put a look of your own around it, give `preview:` two values: `rowPicture` is the row as it was at the
press, so your app builds it only once.

```swift
.lazyReorderContainer(for: Item.self) { move in
    move.apply(to: &items)
} preview: { _, rowPicture in
    rowPicture.shadow(radius: 8).scaleEffect(1.03).opacity(0.9)
}
```

With a badge, and with a background for a row that has none of its own and nothing painted behind it:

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
- The picture is what the window shows at the row. So what you paint behind a row that has no background of its own, behind
  the rows, the list or the container, is in the picture too, and a shadow falls from all of it. A row with round corners has
  that ground in its corners: put `.clipShape(...)` with the same shape around `rowPicture`.
- Where nothing is painted behind such a row but the color of the window itself, the picture is clear between its letters,
  so a shadow falls from the letters. Give it `.background(...)` first. The library fills nothing in by itself.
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
| Where the line is, how far it goes | in the middle between two rows, across all of the row | Fixed: it says where the item lands |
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

Not in the first version: grids, iOS and dragging several items at once. A page that scrolls up and down around
horizontal lists does not scroll by itself while an item is held. The library itself moves nothing by keyboard or
VoiceOver: your app can, see [Without dragging](#without-dragging).
It also saves nothing and keeps nothing for the next start of your app, see [Saving the new order](#saving-the-new-order).

A horizontal list (`listAxis: .horizontal`) starts at the right where text runs from right to left. SwiftUI (macOS 27)
is not steady there with views of different widths, a heading among them: it shows the start of the list again when your
app changes the items, and it can jump while the list is scrolled. It does so without this library too. After a drop the
library puts the list back.

What a list has to keep to:

- **A `LazyVStack` in a `ScrollView`, or a `LazyHStack` with `listAxis: .horizontal`, not a `List`.** In a `List`
  nothing can be dragged.
- **One `ScrollView` for each list**, and lists that do not overlap, as a drawer over a list would.
- **One type of view for the rows of all groups of a list.** Put what differs from group to group inside the closure of
  the row, not around the `LazyReorderForEach`. A vertical and a horizontal list may each have a view of their own.
- **No `Button` as a whole row or as a handle.** A drag that starts on a button or a text field belongs to that control,
  whatever its `ButtonStyle`. Use `onTapGesture` for a row that is clicked.
- **No `DragGesture` on a whole row**, not to note a press with `minimumDistance: 0` either, and not with
  `.simultaneousGesture`: a drag that starts there belongs to that gesture. On a part of a row it keeps just that part from
  dragging the row. For a pressed look, see [A row that looks pressed](#a-row-that-looks-pressed).
- **A long press that has an end stops a drag that starts after a rest.** Once its time is up, half a second with
  `onLongPressGesture`, the rest of that press belongs to it. A drag that starts sooner works.
- **A view that lies over rows does not keep them from being dragged**, such as a badge or a bar with a background or an
  `onTapGesture`: a row is found by its place. Where it should, give that view `.gesture(DragGesture(minimumDistance: 0))`, or
  lock the rows with `canDrag:`.
- **`scrollDisabled` after `lazyReorderContainer`.** Directly on the `ScrollView` it is not seen by the library, and the
  list still scrolls at its edges.
- **`disabled` after `lazyReorderContainer`**, or `isEnabled: false`. Directly on the `ScrollView` it does not stop a drag.
- **No horizontal list whose text runs another way than around the container.** Set `layoutDirection` around
  `lazyReorderContainer`, or on a view above it, not on a list inside.
- **No list, group or row that is turned or mirrored inside the container**, with `rotationEffect` or a negative
  `scaleEffect`. What is inside a row may be, a handle too.
- **No padding around the stack of a list that may be empty.** With padding only the space of the empty group takes an
  item, not all of the list. For space at the edges use `contentMargins`.

### A row that looks pressed

A long press that never ends tells of the press and leaves both the click and the drag as they are. The picture of the held
row has that look too:

```swift
struct PressedRow: View {
    let item: Item
    let open: () -> Void
    @State private var isPressed = false

    var body: some View {
        Text(item.title)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(isPressed ? Color.gray.opacity(0.3) : .clear)
            .contentShape(.rect)
            .onTapGesture(perform: open)
            .onLongPressGesture(minimumDuration: .infinity) {} onPressingChanged: { isPressed = $0 }
    }
}
```

### What is not right yet

- Footers that stay in view (`pinnedViews: .sectionFooters`) are not known to the library, nor is a heading that is not
  wrapped in `LazyReorderHeading`: a press or a drop on one means the row under it.
- With `contentMargins`, in a list wider than about 1,000 points, a small button that floats over the margin can be in the
  picture of an item taken there.
- Between rows of very different heights, or widths in a horizontal list, SwiftUI can lose its place in a long list when
  an item leaves from above the view, in a horizontal list from before it. After a drop the library looks for the place
  before the next frame is drawn, for at most 50 ms. When it is not found in that time, the list shows another part of
  itself, as it does without this library, and that drop can take 0.1 s or more. The library does not look for it:
  - after a drop into an empty group, or of the only item of its group,
  - after a drop on a heading when no group closes,
  - when your move adds or removes other items too,
  - when the list now stands at its very start or end,
  - when only the headings are very tall (1,000 points, say), or wide in a horizontal list, and all rows have one height
    or width.

  In a horizontal list from right to left it does look after a drop into another list, into an empty group or of the only
  item of its group, when the list now stands at its very start, and when only the headings are wide.

  SwiftUI does not lose its place each time, so one drop can end in two ways. Where the place was lost and then found,
  the rows after the line stay where they were. Where SwiftUI keeps those before it still instead, the item lands at the
  line, and the list moves by the least that shows it.
- When rows in lists of the container that go the same way had different heights, in horizontal lists widths, since the
  container was shown, a far scroll that your app makes directly in the move, or directly in `onChange` of your data, can
  be taken back. In a horizontal list from right to left so can a near one, and after a drop into another list, into an
  empty group, or of the only item of its group any such scroll, whatever the widths. Queue it in the move instead, with
  `DispatchQueue.main.async { proxy.scrollTo(move.itemID) }` or `Task { proxy.scrollTo(move.itemID) }`. The library turns
  animations off until the drop is drawn, so for an animated scroll wait a moment first:
  `Task { try? await Task.sleep(for: .milliseconds(20)); withAnimation { proxy.scrollTo(move.itemID) } }`.
- In a horizontal list from right to left, `contentMargins` that differ on the two sides are not right yet: the line, the
  scrolling at the edges and the place after a drop can be off by the difference. Give both sides the same.
- In a horizontal list from right to left, where SwiftUI had taken the list for longer than it is, a drop can move it by the
  empty room it loses at its end (32 points seen).
- When a button in a row goes away or is disabled while it is pressed, and the pointer is within 12 points of the press, the
  rest of that press can drag the row. From further away nothing is dragged. The same goes for a view of yours that lies over
  the row.
- A row with a long press whose `maximumDistance` is above 12 points can't be dragged slowly. SwiftUI's own default is fine.
- When your app moves its window while an item is held and the mouse stands still, the line can be off until the mouse
  moves again. When it resizes the window, or moves the lists inside it, the line is right at once.
- On a Mac with nothing else to do, the system may run your app on its slow cores. There one frame can come late right
  after a drop, and now and then two. The item is in its new place all the same.
- When the held item has opened a long group before the place where you let go, it closes again at the release. With 500
  rows in that group the release then takes about 40 to 45 ms in one turn of the main thread, 16 to 18 of them SwiftUI's
  own, and one or two frames come late. The held picture stays for about 63 ms. This is so after a drop, and after a drag
  that is cancelled.
- A hold that opens a group of 500 rows takes about 24 ms in one turn of the main thread, 16 of them SwiftUI's own.

## Where this folder comes from

This is [LazyReorder](https://github.com/aslandev2k/LazyReorder), free and open to everyone. If this folder is all you have of it,
you find there:

- [New versions](https://github.com/aslandev2k/LazyReorder/releases), with what changed in each. No update reaches a folder that
  was copied into an app.
- [Five example pages](https://github.com/aslandev2k/LazyReorder#examples), each a whole screen of an app, to read and copy from.
- [The place to say](https://github.com/aslandev2k/LazyReorder/issues/new) that something is wrong or missing, or that your app
  uses it.

If it saved you time, [give it a star](https://github.com/aslandev2k/LazyReorder): that is how other developers find it.

## License

MIT License

Copyright (c) 2026 aslandev2k

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
