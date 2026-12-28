# Kanban board: what it uses of the library

A payments team's board of six columns, with rules for what may go where, a limit for each column and a column that folds.
To open it: `swift run --package-path Examples LazyReorderExamples`, then "Kanban board" in the sidebar.

Each entry says what one may want, how this page does it, and where. How each part works in full is in
[the guide](../../../../Sources/LazyReorder/README.md), and the other pages are in [the overview](../../../README.md).

## Columns and headings

### Drag cards between columns that stand side by side

One `lazyReorderContainer` lies around all six columns and gets their ids. Each column is a scroll view of its own with a
`LazyReorderForEach` in it. The container is around the sideways scrolling too, so the held card is cut off at no edge of
the board. [KanbanPage.swift](KanbanPage.swift), [KanbanColumnView.swift](KanbanColumnView.swift)

### Keep the heading of a column in view, as a sticky header

The heading is a pinned section header inside a `LazyReorderHeading`. So the library knows that cards lie hidden under it,
and a card can be dropped on it too. [KanbanColumnView.swift](KanbanColumnView.swift)

### Collapse a column to a strip that still takes a card

A folded column has `isOpen: false`, and all of its strip is its heading. A card that is dropped on it goes in while it
stays folded. `move.wasDroppedOnHeading` says that no place was chosen, so the page puts the card right below the pinned ones.
[KanbanColumnView.swift](KanbanColumnView.swift), [KanbanRules.swift](KanbanRules.swift)

### Expand a collapsed column while a card is held on it

`lazyReorderHeadingBehavior(opensGroupAfter: .milliseconds(600))` opens it sooner than the usual second.
`heading.isOpenedByDrag` turns the strip into a whole column, and the page scrolls that into view.
[KanbanPage.swift](KanbanPage.swift), [KanbanColumnView.swift](KanbanColumnView.swift)

### Show words of your own in an empty column, and let it take a card

The view given as `empty:` says where its cards come from, and takes a drop. For that an open column gives `isOpen: nil`: with
`true`, an empty one would be its heading alone. [KanbanColumnView.swift](KanbanColumnView.swift)

## What may go where

### Allow or refuse a place by the card, where it comes from and where it would go

`allowsMove:` gets the card and the `LazyReorderMove` that a drop would make. The rule reads `move.source.groupID` and
`move.destination.groupID`, and gives back `nil` or the reason in words. [KanbanRules.swift](KanbanRules.swift)

### Set the order of the steps, so that no card skips one

Testing takes cards from Review only, and Done from Testing only. A card that waits for something can only go back. It is the
same `allowsMove:`. [KanbanRules.swift](KanbanRules.swift), [KanbanCard.swift](KanbanCard.swift)

### Limit how many cards a column holds (a WIP limit)

With `allowsMove:`, a column that is full refuses a card from another one, and its own cards can still change places.
[KanbanRules.swift](KanbanRules.swift)

### Keep pinned cards on top

No card goes above a pinned one, unless it is pinned too, and a pinned card goes below none that is not. The rule
finds the place by the neighbours, `destination.previousItemID` and `destination.nextItemID`, as a filter can hide cards
between them. [KanbanRules.swift](KanbanRules.swift)

### Lock a single card, so that it can't be dragged

`canDrag: { !$0.isLocked }`. Other cards still move past it. [KanbanColumnView.swift](KanbanColumnView.swift)

### Make the whole board read only

`isEnabled: false` on the container turns off all dragging. A click still selects a card, and its menu still opens.
[KanbanPage.swift](KanbanPage.swift)

## While a card is held

### Light up the columns that take the card, before it gets there

When `drag.event` in `onDragChange:` is `.began`, the page asks its rule about each column, lights up those that take the card and
dims the disabled ones. A `LazyReorderGroupReader` alone would not do: of a column the pointer is not in, `acceptsHeldItem`
answers for the end, where a pinned card is refused. [KanbanDrag.swift](KanbanDrag.swift),
[KanbanVessel.swift](KanbanVessel.swift)

### Show your own message when a card is held over a column that is not allowed

A note beside the held card says why the column is closed to it, and what would work. The words are those the rule gave in
`allowsMove:`, kept for each column, and a reader shows them where the pointer is:

```swift
LazyReorderGroupReader(of: groupID) { group in
    if group.isTargeted, !group.acceptsHeldItem, let reason = reasons.refusalReason(for: groupID) {
        content(reason)
    }
}
```

[KanbanHeldCard.swift](KanbanHeldCard.swift), [RefusalReasons.swift](../Shared/RefusalReasons.swift)

### Change the picture in the hand over a place that is disabled

The light on the held card goes out. The page knows it from the `LazyReorderDrag` it is told of: `targetedGroupID` names a
column, and `targetAcceptsHeldItem` is `false`. [KanbanDrag.swift](KanbanDrag.swift), [KanbanHeldCard.swift](KanbanHeldCard.swift)

### Say in the heading what a drop would leave

"Then room for 1 more", and the column fills up by one. Both read `group.isTargeted` and `group.acceptsHeldItem`.
[KanbanColumnView.swift](KanbanColumnView.swift), [KanbanVessel.swift](KanbanVessel.swift)

### Let nothing change the board during a drag

While `drag.isInProgress`, the menu, the keys and Undo change nothing.
[KanbanDrag.swift](KanbanDrag.swift), [KanbanBoard.swift](KanbanBoard.swift)

## The look of the drag

### Lift the card in the hand: a custom drag preview made from the row itself

`preview:` gets the card and a `LazyReorderHeldRowPicture`, the picture of the row. The page adds light, a shadow and a slight
turn. [KanbanHeldCard.swift](KanbanHeldCard.swift)

### Draw your own line where the card would land, a custom drop indicator

`dropLine:` gets how far the line goes, `line.length`. Here it is a bar of light with a dark rim, so that it stands out on
the held card. `dropLineThickness: 4` offers it that height. [KanbanPage.swift](KanbanPage.swift)

### Light up the edge of the row that the line is at

A `LazyReorderRowReader` in the overlay of a card reads `row.dropLineEdge`. [KanbanCardRow.swift](KanbanCardRow.swift)

### Match the pulse after the drop, and the card left behind, to your app

`lazyReorderStyle` sets `dropPulseColor:`, `dropPulseCornerRadius:` and `heldRowOpacityInList:`.
`targetedGroupBackgroundColor: .clear` turns the library's own background off, as the columns light up by themselves.
[KanbanPage.swift](KanbanPage.swift)

## Your data

### Put a drop into an array of columns with one call

`move.apply(to: &columns, items: \.cards)` moves the card, and hands back the move as it was made. The page says "up" or
"down" by its `indexInGroup`. [KanbanBoard.swift](KanbanBoard.swift)

### Drop into a filtered list, with cards hidden between the rows

The move of a drop knows the shown cards only. The page looks up `destination.previousItemID` and `destination.nextItemID` among
all cards, and makes the same move there. [KanbanRules.swift](KanbanRules.swift)

### Undo and redo a drop

`move.reversedMove` takes a move back, and the move itself makes it again.
[UndoStack.swift](../Shared/UndoStack.swift), [KanbanBoard.swift](KanbanBoard.swift)

## Without dragging

### Move a card from a menu or with keys, by the same rules

`LazyReorderMove(itemID:toGroupID:beforeItemID:in:items:)` sends it to another column, and
`LazyReorderMove(itemID:stepsForwardInGroup:in:items:)` one up or down. They go through the same rule as a drop, and what is
refused is said below the board. The library scrolls only for a drop, so here the page scrolls to a card
that a key moved, in a `Task`.
[KanbanBoard.swift](KanbanBoard.swift), [KanbanPage.swift](KanbanPage.swift), [KanbanCardRow.swift](KanbanCardRow.swift),
[KanbanColumnView.swift](KanbanColumnView.swift)

## Without any code here

The library does this by itself:

- Auto scroll: a column scrolls while a card is held near its top or bottom, and the wheel works too.
- Esc, a drop outside of the columns and a switch to another app cancel the drag. No card moves.
- The first frame after the drop has the card in its new place, and nothing slides there.
- No other card moves while one is held, but when a folded column opens. That one folds again at the end of the drag.
- A folded column that refuses the card does not open.
- A drop on the heading of a scrolled column goes to the first place that is seen below it.
- A click selects a card and a right click opens its menu: a drag starts only after 4 points.
- With Reduce Motion there is no pulse.
