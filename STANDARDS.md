# Standards

What LazyReorder must do before its first release. A change that misses one line is not done.
A limit is never raised to make a check pass.

## 1. Lazy

- Only items in or near the visible area are built. In a list of 10,000 items the number of
  built items depends on the height of the window, not on the length of the list.
- This stays true while an item is dragged, while the list scrolls under it, and after the drop.
- The dragged item stays with the pointer when its own row is scrolled away and taken down.

## 2. Drag

- An item follows the pointer from its first movement. The others make room where it would land.
- Held near the top or bottom edge, the list scrolls by itself, to its very start and end.
- A click still works, a slightly shaky one too. A right click still opens the item's menu.
- Esc, a drop outside, and the window or app losing the keyboard cancel the drag: the item goes
  back in one movement, and the app is not told of any move.
- A drop on the item's own place is not a move either.

## 3. Drop

- **The first frame after the release shows the new order.** No frame shows the item back in its
  old place, missing, or twice.
- One movement: the item goes from the pointer to its place and stops.
- The next drag can start at once, also while the last item still settles.
- The app is told once for each drop, never while the item is held.
- Scroll place, selection and keyboard focus stay as they are.

## 4. Smooth

Release build, 10,000 items, 20 drops, on a display that draws 120 frames a second (8.3 ms each).

| Moment | Middle of 20 | Worst of 20 |
| --- | --- | --- |
| Main thread's own work in one turn, while an item is held | 4 ms | 8 ms |
| The same, in the 0.5 s after the release | 4 ms | 8 ms |
| Frames late by one or more, from the release to 0.5 s after it | 0 | 1 |
| Time until everything stands still | 0.12 s | 0.12 s |

- These count the library's work with plain rows. The app's own work in the move is measured apart.
- Only items whose place or content changed are evaluated again.
- With Reduce Motion an item is in place at once, with no slide.

## 5. Groups

- An item can be dropped into another group of the same list, also an empty one.
- An item can be dropped into another list in the same window, also an empty one. While it
  crosses, it is drawn above both lists and is never cut off at an edge.
- Headings stay where they are. On either side of a heading it is clear which group gets the item.

## 6. Items of any height

- Items of very different heights in one list, from one line to taller than the visible area.
- The gap has the height of the dragged item.
- A height that changes on screen, also during a drag, moves the others with no jump.
- The heights of items never built are not needed.

## 7. Control and access

- The app can lock single items: they can't be dragged. Others can still move past them.
- With a handle, only the handle starts a drag.
- VoiceOver can move an item up and down, also into the next group.

## How it is proven

- Rules that can be decided from plain values (which gap, which offset, how far to scroll) are
  separate from the views and have unit tests.
- What is seen is checked in the demo app with real drags: every frame from the release to 0.5 s
  after it, and the item's place in each.
- Numbers come from a release build. If the system's own drawing misses one, say which part is
  the library's and which the system's, with both times.
- Smoothness is measured on macOS 27. macOS 26 is tried on a real Mac before the first release.
