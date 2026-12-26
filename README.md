# LazyReorder

Drag to reorder for lazy SwiftUI lists on macOS, with drops that land at once.

**Status: in the making. An item can be dragged to another place, also further than the screen
shows, single items can be locked, a row can be dragged by a handle alone, a drag can be cancelled,
and clicks and menus of a row still work; empty groups and more are still to come. There is no
release.**

SwiftUI's own `reorderable()` needs macOS 27, and a dropped row waits about 0.3 seconds
before it is drawn in its place (measured on macOS 27.3). LazyReorder uses a drag of its
own instead, so that it decides how an item lands.

## What the first version must do

- Stay lazy: only items in or near the visible area are built, in a list of 10,000.
- Drop with no wait: the item is in its new place from the first frame after the release.
- Move items between groups of a list, and between lists.
- Handle items of any height, also when a height changes on screen.
- Scroll at the edges, cancel with Esc, respect Reduce Motion.
- Lock single items, drag by a handle, move items with VoiceOver.

The full list, with numbers, is in [STANDARDS.md](STANDARDS.md).

Not in the first version: horizontal lists, grids, iOS, dragging several items at once.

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

A list with groups says which one each row is in:

```swift
ScrollView {
    LazyVStack {
        ForEach(groups) { group in
            Text(group.title)
            LazyReorderForEach(group.items, in: group.id) { item in Row(item: item) }
        }
    }
}
.lazyReorderContainer(for: Item.self, in: Group.ID.self) { move in
    move.apply(to: &groups, items: \.items)
}
```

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
- `ripple: false` turns off the ripple on a drop.

## Requirements

macOS 26 or later, Swift 6.2.

## Try the demo

```sh
swift run LazyReorderDemo
```

The sidebar has a case for each thing that can be tried by hand: long lists, very different heights,
empty groups, two lists, locked items and more. Each one says what to try and what to expect,
and shows the moves the app was told of. Command-R puts it back as it was at the start.

The first cases are dragged with the library. What it can't do yet is dragged with SwiftUI's own
`reorderable()` on macOS 27, or names the issue it waits for. The picker below the lists changes
between the two, to compare them. In the first case, turn on Record to see what each drop did.

The demo can also drag by itself and print how smooth it was, from a release build:

```sh
swift run -c release LazyReorderDemo --help
```

Or drag by itself and say of each thing if it is right, here for scrolling at the edges, for clicks,
the menu and hover, and for what cancels a drag:

```sh
swift run LazyReorderDemo --check edges
swift run LazyReorderDemo --check controls
swift run LazyReorderDemo --check cancel
```

## License

MIT, see [LICENSE](LICENSE).
