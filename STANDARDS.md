# Standards

What LazyReorder must do before its first release. A change that misses one line is not done.
A limit is never raised to make a check pass.

One exception, for speed only (the table of section 4). When two tries in a row bring a missed number no closer to its
limit, the work on it stops, the code of these tries is taken out again, and the level reached is accepted and written
down. The limit stays as it is. What a person sees or does wrongly is never accepted this way.

## 1. Lazy

- Only items in or near the visible area are built. In a list of 10,000 items the number of
  built items depends on the height of the window, not on the length of the list.
- This stays true while an item is dragged, while the list scrolls under it, and after the drop.
- The dragged item stays with the pointer when its own row is scrolled away and taken down.

## 2. Drag

- A picture of the item follows the pointer from its first movement, held at the point where it was
  taken. It looks exactly like the item at the press; the app can give another picture instead.
- Held near the top or bottom edge, the list scrolls by itself, to its very start and end.
- A click still works, a slightly shaky one too. A right click still opens the item's menu.
- Esc, a drop outside, and the window or app losing the keyboard cancel the drag: the
  picture and the line are gone at once, no item moves, and the app is not told of any move.
- A drop on the item's own place is not a move either.
- While an item is held no other item moves, except when a group opens or closes for the drag. Its
  own row stays where it is, dimmed to 40 %, and a line shows where it would land. The line is drawn
  above the picture, which never hides it. The app can set another opacity for the row, and the color
  and the thickness of the line: none of them changes where the item lands. An app can draw the line
  itself: it stands at the same place, above the picture, and never slides.
- The place depends on the pointer alone: over the upper half of a row it is before that row, over
  the lower half after it. The size of the item and of its picture changes nothing.

## 3. Drop

- **The first frame after the release shows the new order.** No frame shows the item back in its
  old place, missing, or twice.
- Nothing slides: in that same frame the picture is gone and every item stands in its place. Groups
  opened by the drag close in that same first frame, with no slide.
- The next drag can start at once, also while the pulse of the last drop still runs.
- The app is told of the move once for each drop, never while the item is held.
- Scroll place, selection and keyboard focus stay as they are. Two exceptions. When the item would land out of
  sight, the list scrolls in that same frame, by the least that shows it. When the item goes to another list, a field in
  its row loses the keyboard focus: SwiftUI builds a new row there, as it does without this library.
- A pulse shows where the item was dropped: one band around the item, at its new place, that grows
  outward from its border and fades away. It has the accent color, or the color the app sets. It lies
  around the item: only its round corners touch the corners of the item, and the app can set how round
  they are. It is only drawn on top: no item moves for it, clicks and drags go through it, and it is
  over 0.7 s after the release. When the item is in a closed group, the pulse is around the heading.

## 4. Smooth

Release build, 10,000 items, 20 drops, on a display that draws 120 frames a second (8.3 ms each).

| Moment | Middle of 20 | Worst of 20 |
| --- | --- | --- |
| Main thread's own work in one turn, while an item is held | 4 ms | 8 ms |
| The library's part of the same, in the 0.5 s after the release | 4 ms | 8 ms |
| Frames late by one or more, from the release to 0.5 s after it | 0 | 1 |
| Time until everything but the pulse stands still | 0.12 s | 0.12 s |

- These are measured with plain rows. While an item is held the whole turn counts. After the release
  the library's part counts: the most work in one turn, less SwiftUI's own part, which is the middle
  value of the same moves made without the library in the same run, the lower one of two in the
  middle. The whole turn is always shown beside it. The app's own work in the move is measured apart.
  The limits of this work count while it runs on the Mac's fast cores. A Mac that has nothing else to do
  often runs an app on its slow cores, where the same work takes about three times as long. There they
  may be missed, and the measuring run then says MISSED: it does not tell the cores apart.
- Only items whose place or content changed are evaluated again, and those views of an app that
  read a value of the drag that changed.
- With Reduce Motion there is no pulse.

Measured on 2026-12-26 with rows of the same height, on an M5 with macOS 27.3, middle / worst of 20.
While other programs ran: 0.8 / 2.2 ms held, 1.0 / 1.6 ms for the library's part, 0 / 0 late frames.
With nearly nothing else running: 3.4 / 8.2 ms held, 4.6 / 7.3 ms for the library's part, 0 / 1 late
frames. A drop right after scrolling through 9,700 rows took 13 to 14 ms for the whole turn, one drop in
each of three runs; the library's part of it is not known.

## 5. Groups

- An item can be dropped into another group of the same list, also an empty one. An empty group has
  no line: its background changes while the item is over it. An empty group: its heading takes the
  item too, and changes its background. The app can set the color and the corners of these
  backgrounds. That background is the default: an app can turn it off and show it in its own way.
- An item can be dropped into another list in the same window, also an empty one. While it
  crosses, it is drawn above both lists and is never cut off at an edge.
- Headings stay where they are. On either side of a heading it is clear which group gets the item.

## 6. Items of any height

- Items of very different heights in one list, from one line to taller than the visible area.
- The line is right between two items, whatever their heights and the height of the dragged one.
- A height that changes on screen, also during a drag, moves the others with no jump.
- The heights of items never built are not needed.

## 7. Control

- The app can lock single items: they can't be dragged. Others can still move past them.
- With a handle, only the handle starts a drag.
- An app that asks is told of the drag itself: when an item is held, when it comes to another group or to none, when the
  answer whether it can be dropped there changes, and how the drag ended. Never on each pointer move. Each drag that was
  told to begin is told to end once, however it ends, after the move and in time for the same frame.
- The app can refuse a place for an item, by the item, where it comes from and where it would go. A refused place shows
  no line and no background, and a drop there moves nothing. The item's own place is never refused.

## Horizontal lists

Every line of this file holds for a list that runs from left to right too, read with "left and right" for "top and
bottom", "width" for "height", "left half" for "upper half" and "right half" for "lower half". Where text runs from right
to left, the leading half stands for the upper one and the other for the lower one. No limit differs.

## How it is proven

- Rules that can be decided from plain values (which place, where the line is, how far to scroll) are
  separate from the views and have unit tests.
- What is seen is checked in the demo app with real drags: every frame from the release to 0.5 s
  after it, and the item's place in each.
- Numbers come from a release build. If the system's own drawing misses one, say which part is
  the library's and which the system's, with both times.
- Smoothness is measured on macOS 27.
