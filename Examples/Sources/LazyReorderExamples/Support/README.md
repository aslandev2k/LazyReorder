# Support desk: what it uses of the library

A queue of 10,000 requests, and five people whose cards say who can take the one in the hand.
To open it: `swift run --package-path Examples LazyReorderExamples`, then "Support desk" in the sidebar.

Each entry says what one may want, how this page does it, and where. How each part works in full is in
[the guide](../../../../Sources/LazyReorder/README.md), and the other pages are in [the overview](../../../README.md).

## The lists

### Reorder a list of 10,000 rows

The queue is a `LazyReorderForEach` in a `LazyVStack`. Only the rows near the visible part are built, also during a drag. "Good to
know", behind the button "?", shows how many there are right now. [SupportQueue.swift](SupportQueue.swift),
[SupportBuiltRows.swift](SupportBuiltRows.swift)

### Drag from one long list into several small ones

One `lazyReorderContainer` lies around the queue and the lists of the five people, six scroll views in all. A row looks different
in the queue and with a person, but is one type of view. [SupportPage.swift](SupportPage.swift),
[SupportRequestRow.swift](SupportRequestRow.swift)

### Make a whole card the drop target, not only its rows

The scroll view of a person is as large as the card, and `contentMargins` puts its `LazyReorderForEach` beside the name. So one
can aim at the person, and the request goes to the nearest place in the list. [SupportPersonCard.swift](SupportPersonCard.swift)

### Show words of your own in an empty list, and change them while an item is over it

In `empty:` a `LazyReorderGroupReader` turns "Drop a request here" into "This would be the first", when `group.isTargeted` and
`group.acceptsHeldItem`.
[SupportPersonCard.swift](SupportPersonCard.swift)

## What may go where

### Refuse an item for a whole list, by who can take it

A person refuses a topic they don't handle, or anything while they are away. `acceptsDrop:` says so for the list as a whole.
[SupportPersonCard.swift](SupportPersonCard.swift), [SupportRules.swift](SupportRules.swift)

### Limit how many items a list takes

A person with a full plate refuses the next request, by the same rule in `acceptsDrop:`. [SupportRules.swift](SupportRules.swift),
[SupportPersonCard.swift](SupportPersonCard.swift)

### Keep important items on top

`allowsMove:` gets the `LazyReorderMove` that a drop would make. With a person, an important request may not stand below the
others, nor another one above it. `destination.indexInGroup` counts without the request itself, so the rule does too.
[SupportRules.swift](SupportRules.swift)

### Lock an item while somebody works on it

`canDrag: { !$0.isLocked }`: a request that is being answered can't be dragged. [SupportQueue.swift](SupportQueue.swift)

## While a request is held

### Show who can take the item from the moment it is held

When `drag.event` is `.began`, the page works out the answer of each person, with `drag.itemID` and `drag.source.groupID`. Who can
take it lights up. The others say why not in place of their rows, and under the pointer also who could.
[SupportDragState.swift](SupportDragState.swift), [SupportPersonCard.swift](SupportPersonCard.swift)

### Say in the picture in the hand what a drop would do, or why it is not allowed

"Let go to give it to Priya", or "Yuki is away until 13:00". `onDragChange:` gives a `LazyReorderDrag`: `targetedGroupID` is the
list under the pointer, and `targetAcceptsHeldItem` says whether it takes the request there. The reason is the one the
rule gave. [SupportHeldRequest.swift](SupportHeldRequest.swift), [RefusalReasons.swift](../Shared/RefusalReasons.swift)

### Light up a whole card where the item would go

`onDragChange:` tells the list under the pointer, `targetedGroupID`, and whether it takes the request, `targetAcceptsHeldItem`.
The card of that person gets an edge of light, and the drop line shows the place between its rows. An empty list has no line:
there the lit card and the words in it say it alone. [SupportDragState.swift](SupportDragState.swift),
[SupportPersonCard.swift](SupportPersonCard.swift)

## The look of the drag

### Draw a drag preview of your own instead of the row

`preview:` with the request alone draws a small note on light paper. It has clear space above, so that the drop line mostly does
not cross its words. [SupportHeldRequest.swift](SupportHeldRequest.swift)

### Change the color and the thickness of the drop line

`lazyReorderStyle` sets `dropLineColor:` and `dropLineThickness:`, `dropPulseColor:` and `dropPulseCornerRadius:` for the
pulse, and `heldRowOpacityInList:` for the row left behind. `targetedGroupBackgroundColor: .clear` turns off the background of
an empty list. [SupportPage.swift](SupportPage.swift)

## Your data

### Use a store that is not an array of groups

Each request is in a dictionary by its number, and a list is an order of numbers. `move.apply(to:items:)` works on whatever has an
`id`, so it moves the numbers. [SupportRequestStore.swift](SupportRequestStore.swift)

### Drop into a list that a search has filtered

The place of a drop counts the shown rows only. So the store goes by the neighbours: right before `destination.nextItemID`, else
right after `destination.previousItemID`. [SupportRequestStore.swift](SupportRequestStore.swift)

### Save a drop on a server, and take it back when that fails (a rollback)

The order changes at once and is saved after that, one save after the other. When one fails, `move.reversedMove` takes back that
move and all made after it, the newest first. The switch "Connection fails" shows it.
[SupportDeskModel.swift](SupportDeskModel.swift)

### Hold back a change from outside until the drag is over

While `drag.isInProgress`, a failed save waits before it takes anything back, so that no row moves under the held request.
[SupportDeskModel.swift](SupportDeskModel.swift)

### Undo and redo a drop, or many moves as one step

"Share out" gives ten requests to people in one step. Undo makes each `reversedMove`, and that is saved too.
[SupportDeskModel.swift](SupportDeskModel.swift), [UndoStack.swift](../Shared/UndoStack.swift)

## Without dragging

### Send an item to another list with a key or from a menu, by the same rules

The keys 1 to 5 give the selected request to a person, and 0 puts it back, with
`LazyReorderMove(itemID:toGroupID:beforeItemID:in:items:)`. Option and the arrows move it in its list, with
`LazyReorderMove(itemID:stepsForwardInGroup:in:items:)`. What the rule refuses is said at that person for four seconds.
[SupportDeskModel.swift](SupportDeskModel.swift), [SupportRequestStore.swift](SupportRequestStore.swift),
[SupportPage.swift](SupportPage.swift), [SupportRequestRow.swift](SupportRequestRow.swift)

### Scroll to a row that was moved without a drag

The library scrolls only for a drop. The page scrolls to the `itemID` of the move, in a `Task`, when the list has its new order.
[SupportQueue.swift](SupportQueue.swift)

## Without any code here

The library does this by itself:

- Auto scroll: the queue scrolls while a request is held near its top or bottom, faster with time, through all 10,000 rows.
- The held request stays at the pointer also when its own row is scrolled far away.
- Esc, a drop outside of the lists and a switch to another app cancel the drag. No request moves.
- The first frame after the drop has the request in its new place, and nothing slides there.
- No other row moves while one is held.
- When a request would land out of sight, its list scrolls by the least that shows it.
- A click selects a request and a right click opens its menu: a drag starts only after 4 points.
- With Reduce Motion there is no pulse.
