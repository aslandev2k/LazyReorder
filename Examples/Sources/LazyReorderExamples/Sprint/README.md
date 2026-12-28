# Sprint planning: what it uses of the library

A backlog at the right and its sprints at the left, each with a bar of its points that a held issue fills.
To open it: `swift run --package-path Examples LazyReorderExamples`, then "Sprint planning" in the sidebar.

Each entry says what one may want, how this page does it, and where. How each part works in full is in
[the guide](../../../../Sources/LazyReorder/README.md), and the other pages are in [the overview](../../../README.md).

## Lists, groups and headings

### Drag between two lists side by side, each with groups in it (nested groups)

Sprints are the groups of one list, and the epics of the backlog those of the other. One `lazyReorderContainer` lies around
both and gets the ids of all groups, so an issue goes from any group to any other. [SprintPage.swift](SprintPage.swift),
[SprintLists.swift](SprintLists.swift)

### Keep the headings of the groups in view, as sticky headers

Each heading is a pinned section header inside a `LazyReorderHeading`. [SprintLists.swift](SprintLists.swift)

### Expand a collapsed group while an issue is held on its heading

`LazyReorderForEach` gets `isOpen:`, and `lazyReorderHeadingBehavior(opensGroupAfter: .milliseconds(700))` says how long it takes.
`heading.isOpenedByDrag` turns the arrow. [SprintLists.swift](SprintLists.swift), [SprintHeadings.swift](SprintHeadings.swift)

### Drop into a collapsed group and leave it closed, or keep it open after the drop

A closed sprint takes the issue on its heading. `move.wasDroppedOnHeading` tells the two apart: after a drop on the heading the
sprint stays closed, and after one between its cards the page opens it in the move, so that the card stays in view.
[SprintPlanner.swift](SprintPlanner.swift)

### Show words in an empty group once it is opened

`empty:` says "Drop it here, as the first one". At rest an empty group is its heading alone. [SprintLists.swift](SprintLists.swift)

## What may go where

### Refuse a place by an order that holds over all groups, such as what depends on what

An issue that waits for another one can't stand before it, in no sprint. `allowsMove:` gets the `LazyReorderMove` a drop would
make, and the rule looks at the whole plan as it would be then. [SprintRule.swift](SprintRule.swift)

### Limit how much fits into a group

`allowsMove:` again: the sprint that runs takes an issue only while there is room for its points. A later one can be overfull, and
says so. [SprintRule.swift](SprintRule.swift)

### Close a group for good, so that it takes nothing

A finished sprint refuses each issue with `acceptsDrop:`. A group that says no there is not asked about its places.
[SprintLists.swift](SprintLists.swift)

### Let an item go back only to the group it belongs to

In the backlog an issue goes to its own epic and to no other. The rule compares the epic that `move.destination.groupID` stands
for with that of the issue. Within one group (`move.source.groupID` is the same) it does not ask.
[SprintRule.swift](SprintRule.swift)

### Lock the items that are done

`canDrag:` asks the rule for each issue: what is done, or in a finished sprint, can't be dragged.
[SprintLists.swift](SprintLists.swift)

## While an issue is held

### Say why a place is closed, on the card in the hand

The card that `preview:` draws has the reason above itself, and what would work: "This one has no estimate yet." The words are
those of the rule, kept when the library asked with `allowsMove:` or `acceptsDrop:`. [SprintLists.swift](SprintLists.swift),
[RefusalReasons.swift](../Shared/RefusalReasons.swift)

### Highlight the groups that take the issue and dim the disabled ones

A `LazyReorderGroupReader` behind each heading and over each card reads `group.acceptsHeldItem` and `group.isTargeted`: soft
light where it may go, bright where it would go now, coral where it is refused, and dark for the rest. The heading says "Can go
here", "Drop it here" or "Not here". [SprintHeadings.swift](SprintHeadings.swift)

### Show what a drop would change before it is made

The bar of the sprint under the pointer grows by the points of the held issue, and says how much room is left then.
`onDragChange:` tells the page which issue is held, from `drag.itemID` at `.began`. [SprintHeadings.swift](SprintHeadings.swift),
[SprintPlanner.swift](SprintPlanner.swift)

### Leave the reason on screen after a drop that was refused

`drag.event` is `.droppedWithoutMove`, and `drag.targetedGroupIDBeforeChange` names the group that refused it. The reason goes to
the line at the bottom. While the issue is held (`drag.isInProgress`) the page reads `targetedGroupID` and `targetAcceptsHeldItem`
of the `LazyReorderDrag`. [SprintPlanner.swift](SprintPlanner.swift)

## The look of the drag

### Lift the card in the hand: a custom drag preview made from the row itself

`preview:` gets the picture of the row. The page cuts it to the round card and adds a shadow. [SprintLists.swift](SprintLists.swift)

### Draw the drop line under the held card, so that it strikes out no words

Each card draws the line at its own edge with a `LazyReorderRowReader` and `row.dropLineEdge`. The library's `dropLine:` lies
above the held card, so here it draws only a short start of the line. [SprintLists.swift](SprintLists.swift)

### Match the pulse after the drop, and the card left behind, to your app

`lazyReorderStyle` sets `dropPulseColor:`, `dropPulseCornerRadius:` and `heldRowOpacityInList:`, and turns the library's
background off with `targetedGroupBackgroundColor: .clear`. [SprintPage.swift](SprintPage.swift)

## Your data

### Save the order as ranks for a database (a fractional index)

A move writes one row: the group and a number between those of the two neighbours. The `LazyReorderPlace` of the destination
names them. When a gap has no number left, the group is numbered anew.

```swift
private func rank(at place: LazyReorderPlace<SprintIssue.ID, SprintGroupID>) -> Double? {
    Self.rank(
        between: place.previousItemID.flatMap { issuesByID[$0]?.rank },
        and: place.nextItemID.flatMap { issuesByID[$0]?.rank }
    )
}
```

`move.apply(to:items:)` on a copy of the groups gives the neighbours as they are now. [SprintPlan.swift](SprintPlan.swift)

### Undo several moves as one step

"Finish sprint" sends all open issues on. Undo makes each `move.reversedMove`, the last one first.
[SprintPlanner.swift](SprintPlanner.swift), [UndoStack.swift](../Shared/UndoStack.swift)

## Without dragging

### Move an issue from a menu or with keys, by the same rules

A menu names a sprint and no place in it, so the page tries one place after the other with
`LazyReorderMove(itemID:toGroupID:beforeItemID:in:items:)` until the rule allows one. Option and the arrows take
`LazyReorderMove(itemID:stepsForwardInGroup:in:items:)`. The library scrolls only for a drop, so here the page scrolls to the
issue, in a `Task`. [SprintRule.swift](SprintRule.swift), [SprintPlanner.swift](SprintPlanner.swift),
[SprintIssueCard.swift](SprintIssueCard.swift), [SprintPage.swift](SprintPage.swift), [SprintLists.swift](SprintLists.swift)

## Without any code here

The library does this by itself:

- Auto scroll: each list scrolls while an issue is held near its top or bottom, and the wheel works too.
- Esc, a drop outside of the lists and a switch to another app cancel the drag. No issue moves.
- The first frame after the drop has the issue in its new place, and nothing slides there.
- No other card moves while one is held, but when a closed group opens. Each group that the drag opened closes at its end, unless
  the page opens it in the move.
- The held card is drawn over both lists and is cut off at the edge of neither.
- A press on the estimate of a card is a click on that button and drags nothing. A click selects a card, and a right click
  opens its menu.
- With Reduce Motion there is no pulse.
