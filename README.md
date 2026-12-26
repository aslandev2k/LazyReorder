# LazyReorder

Drag to reorder for lazy SwiftUI lists on macOS, with drops that land at once.

**Status: in the making. Dragging does not work yet, and there is no release.**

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

## Requirements

macOS 26 or later, Swift 6.2.

## Try the demo

```sh
swift run LazyReorderDemo
```

The sidebar has a case for each thing that can be tried by hand: long lists, very different heights,
empty groups, two lists, locked items and more. Each one says what to try and what to expect,
and shows the moves the app was told of. Command-R puts it back as it was at the start.

The library's own drag is still to come. Until then, on macOS 27, most cases are dragged with
SwiftUI's own `reorderable()`, to compare with. The others name the issue they wait for. In the
first case, turn on Record to see what each drop did.

The demo can also drag by itself and print how smooth it was, from a release build:

```sh
swift run -c release LazyReorderDemo --help
```

## License

MIT, see [LICENSE](LICENSE).
