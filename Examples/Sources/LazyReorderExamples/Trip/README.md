# Trip planner: what it uses of the library

Four days in Lisbon with ideas at the right. The drop line says when an entry would start, and closed days and bookings refuse it.
To open it: `swift run --package-path Examples LazyReorderExamples`, then "Trip planner" in the sidebar.

Each entry says what one may want, how this page does it, and where. How each part works in full is in
[the guide](../../../../Sources/LazyReorder/README.md), and the other pages are in [the overview](../../../README.md).

## Lists, groups and headings

### Drag between a plan and a list of ideas, each with groups in it (nested groups)

The days are the groups of one list, and the kinds of ideas those of the other. One `lazyReorderContainer` lies around both, so an
entry goes from any group to any other. [TripPage.swift](TripPage.swift), [TripLists.swift](TripLists.swift)

### Keep the headings of the days in view, as sticky headers

Each heading is a pinned section header inside a `LazyReorderHeading`. [TripLists.swift](TripLists.swift)

### Collapse and expand groups, and open a closed one under a held item

`LazyReorderForEach` gets `isOpen:`. An entry that is held on the heading of a closed day for a second opens it, and
`heading.isOpenedByDrag` turns the arrow. [TripLists.swift](TripLists.swift), [TripHeadings.swift](TripHeadings.swift)

### Highlight the heading of a collapsed group as a drop target

The heading gets a `LazyReorderHeadingState` and lights up when `heading.isTargeted` and `heading.acceptsHeldItem`.
[TripHeadings.swift](TripHeadings.swift)

### Choose the place yourself after a drop on a collapsed group, and keep it open

`move.wasDroppedOnHeading` says that no place was chosen, so the page takes the first one at which the times are right. It opens the
day right in the move: later would show it closed in the first frame. [TripPlanner.swift](TripPlanner.swift)

### Show in an empty group what a drop would do

The view given as `empty:` turns from "Nothing planned yet" into the line with the time. For that an open day with no entries gives
`isOpen: nil`: with `true` it would be its heading alone. [TripLists.swift](TripLists.swift), [TripRow.swift](TripRow.swift)

## What may go where

### Refuse a place by the time it would be, such as opening hours

`allowsMove:` gets the entry and the `LazyReorderMove` that a drop would make. The page puts the entry before
`destination.nextItemID`, works out all times of that day, and refuses it when a place is closed by then, a booking is missed or the
day gets too long. [TripRules.swift](TripRules.swift)

### Say what would work instead of a place that is not allowed

The reason that the rule gives for `allowsMove:` ends with another time of that day, or with another day that has room.
[TripRules.swift](TripRules.swift)

### Lock items that are fixed, such as a booking

`canDrag: { !$0.isBooked }`. Others still move past them, as long as the booking is kept. [TripLists.swift](TripLists.swift)

## While an entry is held

### Show the reason on the card in the hand over a place that is disabled

The lamp on the card goes out, and the card says why in place of its own words. `onDragChange:` gives a `LazyReorderDrag`:
`targetedGroupID` is the day, and `targetAcceptsHeldItem` is `false`. [TripHeldCard.swift](TripHeldCard.swift),
[TripDragNotes.swift](TripDragNotes.swift), [RefusalReasons.swift](../Shared/RefusalReasons.swift)

### Darken the groups that can't take the item, before the pointer is there

When `drag.event` is `.began`, the page finds the entry by `drag.itemID` and looks for a place in each day. A day with none lies in
the dark, and its heading says why. [TripDragNotes.swift](TripDragNotes.swift), [TripHeldCard.swift](TripHeldCard.swift)

### Say in the heading what a drop would do to the group

A `LazyReorderGroupReader` hands the heading a `LazyReorderGroupState`. With `isTargeted` and `acceptsHeldItem` it says how
the day would be then, else why not. [TripHeadings.swift](TripHeadings.swift)

### Know which row the drop line is at

A `LazyReorderRowReader` in each row tells the page its `row.dropLineEdge`. From that come the time at the line and the sentence
below the lists. [TripHeldCard.swift](TripHeldCard.swift), [TripDragNotes.swift](TripDragNotes.swift)

### Let nothing change the plan during a drag

Until `drag.isInProgress` is `false`, Undo, the keys and the search do nothing. [TripPlanner.swift](TripPlanner.swift)

## The look of the drag

### Put words on the drop line, such as a time (a custom drop indicator)

`dropLine:` draws a ray that begins with the time at which the entry would start:

```swift
} dropLine: { line in
    TripDropLine(length: line.length, isInDay: planner.days.contains { $0.id == line.groupID }, notes: notes)
}
```

The library evaluates it when the length or the group changes, not from row to row. So the time is read in a view of its own.
[TripPage.swift](TripPage.swift), [TripHeldCard.swift](TripHeldCard.swift)

### Draw a drag preview of your own instead of the row

`preview:` with the entry alone draws a small card. It is whole also when the row was cut off at the edge of the list.
[TripHeldCard.swift](TripHeldCard.swift)

### Give two lists of one container a different look

`lazyReorderStyle(heldRowOpacityInList: 1)` around the plan alone: its rows dim their own words and keep the sky behind them. The
ideas have the value of the container. [TripLists.swift](TripLists.swift), [TripPage.swift](TripPage.swift)

### Match the pulse after the drop to your app

`dropPulseColor:` and `dropPulseCornerRadius:`. `targetedGroupBackgroundColor: .clear` turns off the library's background, as
the page has its own marks. [TripPage.swift](TripPage.swift)

## Your data

### Work out values from the order, right in the first frame after the drop

`move.apply(to:items:)` changes the days right in the move. All times follow from the order and are stored nowhere.
[TripPlanner.swift](TripPlanner.swift), [TripTimes.swift](TripTimes.swift)

### Undo and redo a drop

`move.reversedMove` takes a move back. [TripPlanner.swift](TripPlanner.swift), [UndoStack.swift](../Shared/UndoStack.swift)

## Without dragging

### Move an item to a group from a menu or with keys, by the same rules

The keys 1 to 4 send the selected entry to a day and 0 back to the ideas, with
`LazyReorderMove(itemID:toGroupID:beforeItemID:in:items:)`. Option and the arrows take
`LazyReorderMove(itemID:stepsForwardInGroup:in:items:)`. A refusal is said below the lists. The library scrolls only for a drop,
so here the page scrolls to the entry, in a `Task`. [TripRules.swift](TripRules.swift), [TripPlanner.swift](TripPlanner.swift),
[TripLists.swift](TripLists.swift), [TripPage.swift](TripPage.swift)

## Without any code here

The library does this by itself:

- Auto scroll: each list scrolls while an entry is held near its top or bottom, and the wheel works too.
- Esc, a drop outside of the lists and a switch to another app cancel the drag. No entry moves.
- The first frame after the drop has the entry in its new place, and nothing slides there.
- No other row moves while one is held, but when a closed group opens. A closed day that refuses the entry does not open.
- A drop on the heading of a scrolled day goes to the first place that is seen below it.
- The held card is drawn over both lists and is cut off at the edge of neither.
- A click selects an entry and a right click opens its menu: a drag starts only after 4 points.
- With Reduce Motion there is no pulse.
