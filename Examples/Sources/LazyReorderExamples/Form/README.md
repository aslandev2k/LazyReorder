# Form builder: what it uses of the library

Questions go from a library into the sections of a form, by a handle at their side, and all texts are edited in the rows.
To open it: `swift run --package-path Examples LazyReorderExamples`, then "Form builder" in the sidebar.

Each entry says what one may want, how this page does it, and where. How each part works in full is in
[the guide](../../../../Sources/LazyReorder/README.md), and the other pages are in [the overview](../../../README.md).

## Lists, rows and headings

### Drag from a palette of blocks into a form

The question library is one list and one group. The form is another list, with a group for each section. One
`lazyReorderContainer` lies around both. A block moves, it is not copied. [FormPage.swift](FormPage.swift),
[FormBank.swift](FormBank.swift)

### Drag only by a drag handle

`lazyReorderHandle()` on the colored side of a block, with its dots, makes that the only part that starts a drag.
[FormBlockRow.swift](FormBlockRow.swift)

### Put text fields, buttons and menus into rows that can be dragged

A row is a plain view and no `Button`. With `lazyReorderHandle()` a press on a text is never a drag.
[FormBlockRow.swift](FormBlockRow.swift)

### Mix rows of very different heights

A short question, a picture and a choice of seven options stand in one `LazyReorderForEach`, and a block grows while one types in
it. Nothing has to be told its height. [FormSections.swift](FormSections.swift), [FormBlockRow.swift](FormBlockRow.swift)

### Keep the keyboard focus in a field when its row goes to another list

SwiftUI builds a new row there, and the field loses the focus. After `move.apply(to:items:)` the page gives it back, in a `Task`.
[FormFocus.swift](FormFocus.swift), [FormPage.swift](FormPage.swift)

### Keep the headings of the sections in view, as sticky headers

Each heading is a pinned section header inside a `LazyReorderHeading`. [FormSections.swift](FormSections.swift)

### Show a dashed placeholder in an empty section, and light it up as a drop target

The view given as `empty:` has a `LazyReorderGroupReader` in its background, with `group.isTargeted` and
`group.acceptsHeldItem`. [FormDragMarks.swift](FormDragMarks.swift)

## What may go where

### Lock the first and the last item

The welcome and the consent can't be dragged, by `canDrag:`. No other block goes above the one or below the other, by
`allowsMove:`. [FormSections.swift](FormSections.swift), [FormRules.swift](FormRules.swift)

### Keep an item after the one it depends on, over all sections

A question that is asked only after a certain answer must follow that question. The rule gets the `LazyReorderMove` that a drop
would make, and reads its `destination.groupID` and `destination.indexInGroup`. [FormRules.swift](FormRules.swift)

### Limit how many items a section holds

`allowsMove:` refuses a question for a section that has six. A text or a picture does not count.
[FormRules.swift](FormRules.swift)

### Turn off all dragging while the form is locked

`isEnabled: false` on the container. `disabled` stands after the container, so that the lists still scroll.
[FormPage.swift](FormPage.swift)

## While a block is held

### Show a message with the reason under the item in the hand when a place is not allowed

A light plate below the held block, drawn in `preview:`, says why, and what would work. The same words stand below the name of the
section. They are those that the rule gave when the library asked with `allowsMove:`. [FormDragMarks.swift](FormDragMarks.swift),
[RefusalReasons.swift](../Shared/RefusalReasons.swift)

### Say in each section whether the item fits in

When `drag.event` is `.began`, `onDragChange:` works out from `drag.itemID` which sections have a place for it. Those say "It fits
in here", and the others go dark until `drag.isInProgress` is `false`. The words are chosen from the `LazyReorderGroupState` of a
section. [FormPage.swift](FormPage.swift), [FormDragMarks.swift](FormDragMarks.swift)

### Darken the row beside a disabled place, where no line shows

A `LazyReorderRowReader` tells a row that the pointer means a place beside it, also a refused one:

```swift
LazyReorderRowReader { row in
    if row.isNearestToPointer, row.dropLineEdge == nil { FormBlockShape(block, isInBank: isInBank).fill(FormColor.ground.opacity(0.6)) }
}
```

[FormDragMarks.swift](FormDragMarks.swift)

## The look of the drag

### Make a tall item smaller in the hand

`preview:` gets a `LazyReorderHeldRowPicture`. The page cuts it to the shape of the block, scales it to 0.8 and turns it a little.
The point that was taken stays at the pointer. [FormDragMarks.swift](FormDragMarks.swift)

### Draw a different drop line in each list, a custom drop indicator

`dropLine:` reads `line.length`, and `line.groupID` for whether it is in the library or in the form.
[FormPage.swift](FormPage.swift), [FormBlockShape.swift](FormBlockShape.swift)

### Turn off the pulse after a drop, and show your own mark

`showsDropPulse: false`. A light on the block fades instead, and begins after the first frame. [FormPage.swift](FormPage.swift),
[FormDragMarks.swift](FormDragMarks.swift)

### Turn off the library's highlight of an empty group

`lazyReorderStyle` with `targetedGroupBackgroundColor: .clear`. `heldRowOpacityInList:` dims the block left behind.
[FormPage.swift](FormPage.swift)

## Your data

### Number the items anew in the same frame as the drop

`move.apply(to:items:)` changes the form right in the move, and the numbers of the questions follow from it.
[FormEditor.swift](FormEditor.swift)

### Undo a drop among other steps, such as a deleted item

A drop is undone with `move.reversedMove`, on one stack with added, copied and deleted blocks.
[FormEditor.swift](FormEditor.swift), [UndoStack.swift](../Shared/UndoStack.swift)

## Without dragging

### Move an item from a menu, with keys or with VoiceOver, by the same rules

`LazyReorderMove(itemID:stepsForwardInGroup:in:items:)` moves a block up or down, and at the end of a section
`LazyReorderMove(itemID:toGroupID:beforeItemID:in:items:)` takes it into the next one. What the rule refuses is disabled in the
menu. The library scrolls only for a drop, so here the page scrolls to the block, in a `Task`.
[FormEditor.swift](FormEditor.swift), [FormBlockRow.swift](FormBlockRow.swift), [FormFocus.swift](FormFocus.swift),
[FormSections.swift](FormSections.swift)

## Without any code here

The library does this by itself:

- Auto scroll: each list scrolls while a block is held near its top or bottom, and the wheel works too.
- Esc, a drop outside of the lists and a switch to another app cancel the drag. No block moves.
- The first frame after the drop has the block in its new place, and nothing slides there.
- No other block moves while one is held.
- The line stands right between two blocks, however tall they are and the held one is.
- The held block is drawn over both lists and is cut off at the edge of neither.
- A field keeps the keyboard focus when its block moves within the form, also to another section.
