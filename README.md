# LazyReorder

Drag to reorder for lazy SwiftUI lists on macOS, with drops that land at once.

**Status: in the making. An item can be dragged to another place, also further than the screen
shows, into an empty group and into another list; single items can be locked, a row can be dragged by
a handle alone, a drag can be cancelled, and clicks and menus of a row still work.
There is no release yet.**

SwiftUI's own `reorderable()` needs macOS 27, and a dropped row waits about 0.3 seconds
before it is drawn in its place (measured on macOS 27.3). LazyReorder uses a drag of its
own instead, so that it decides how an item lands.

## What the first version must do

- Stay lazy: only items in or near the visible area are built, in a list of 10,000.
- Drop with no wait: the item is in its new place from the first frame after the release.
- Move items between groups of a list, and between lists.
- Handle items of any height, also when a height changes on screen.
- Scroll at the edges, cancel with Esc, respect Reduce Motion.
- Lock single items, drag by a handle.

The full list, with numbers, is in [STANDARDS.md](STANDARDS.md).

Not in the first version: horizontal lists, grids, iOS, dragging several items at once, moving items
with the keyboard.

## How to use it

Put `LazyReorderForEach` in place of `ForEach`, and `lazyReorderContainer` on the scroll view:

```swift
ScrollView {
    LazyVStack {
        LazyReorderForEach(items) { item in Row(item: item) }
    }
}
.lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
```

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
- `empty:` is what a group shows while it has no items. An item can be dropped on it, and its
  background changes then, as wide as the view is. Left out, or with nothing inside, it is a clear
  space 32 points high.
- Over a heading, the upper half means the end of the group above, the lower half the start of the
  one below. Headings that stay in view (`pinnedViews: .sectionHeaders`) are not supported yet: a
  press or a drop on one means the row under it.
- Use one type of view for the rows of all groups, and put what differs from group to group inside
  the closure of the row, not around the `LazyReorderForEach`.

To move items between lists too, put one container around all of them and give it the groups of all.
Each list is a `ScrollView` of its own, and they must not overlap, as a drawer over a list would.
`canDrop` refuses an item for a group:

```swift
HStack {
    ForEach(columns) { column in
        ScrollView {
            LazyVStack {
                LazyReorderForEach(column.items, in: column.id, canDrop: { !$0.isDraft }) { item in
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

- `canDrop` is asked once for each drag, when the item first comes to the group. A group that refuses
  it shows no line and takes nothing. Within its own group an item can always be moved.
- An empty list with nothing else in it takes an item anywhere, and all of it changes its background.
- In another list SwiftUI builds a new row for the item: it does not keep the keyboard focus or its
  `@State`. In another group of the same list it does.

In every list:

- `move` is called once for each drop that changes the order. Change your data right there, not
  later: until then the item is shown in its old place. `move.item`, `move.group` and `move.before`
  say what to do when your data is not an array.
- Held near the top or bottom edge of a list, an item scrolls it, to its very start and end. There is
  nothing to write for it. The wheel and the trackpad scroll while an item is held, too.
  To keep a list from scrolling, put `scrollDisabled` after `lazyReorderContainer`: directly on the
  `ScrollView` it is not seen by the library, and the list still scrolls at its edges.
- Clicks, double clicks, buttons, text fields and context menus in a row work as before: a drag starts
  only after 4 points. A drag that starts on a button or a text field belongs to that control, so a row
  that is a `Button` as a whole can't be dragged: use `onTapGesture` for a row that is clicked.
- Esc, a drop outside the list, and the window or app losing the keyboard cancel a drag: nothing
  moves, and `move` is not called. Esc cancels when the window of the list has the keyboard. While
  no item is held, Esc reaches your app as usual.
- `canDrag: { !$0.isLocked }` on `LazyReorderForEach` locks single items: they can't be dragged, and
  others can still be moved past them.
- `.lazyReorderHandle()` on a view in a row makes it the only part that starts a drag. Make it at least
  24 by 24 points, and no `Button`: a drag that starts on one is the button's own.
- `isEnabled: false` on `lazyReorderContainer` turns dragging off. Clicks and menus still work.
- A picture of the row follows the pointer. Give `picture:` to draw your own.
- On a drop a band in the accent color pulses once around the item. `pulse: false` turns it off.

## Requirements

macOS 26 or later, Swift 6.2.

## Try the demo

```sh
swift run LazyReorderDemo
```

The sidebar has a case for each thing that can be tried by hand: long lists, very different heights,
empty groups, two lists, locked items and more. Each one says what to try and what to expect,
and shows the moves the app was told of. Command-R puts it back as it was at the start.

The cases that are done are dragged with the library. What it can't do yet is dragged with SwiftUI's own
`reorderable()` on macOS 27, or names the issue it waits for. The picker below the lists changes
between the two, to compare them. In the first case, turn on Record to see what each drop did.

The demo can also drag by itself and print how smooth it was, from a release build:

```sh
swift run -c release LazyReorderDemo --help
```

Or drag by itself and say of each thing if it is right, here for scrolling at the edges, for groups,
for two lists, for clicks, the menu and hover, for what cancels a drag, and for locks and handles:

```sh
swift run LazyReorderDemo --check edges
swift run LazyReorderDemo --check groups
swift run LazyReorderDemo --check lists
swift run LazyReorderDemo --check controls
swift run LazyReorderDemo --check cancel
swift run LazyReorderDemo --check locks
```

## License

MIT, see [LICENSE](LICENSE).
