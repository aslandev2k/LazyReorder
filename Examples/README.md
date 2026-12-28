# What the examples show

Five pages, each a whole screen of an app, made with LazyReorder. Each has a list of every feature of the library that it uses:
what one may want, how the page does it, and in which file.

```sh
swift run --package-path Examples LazyReorderExamples
```

| Page | What it is |
| --- | --- |
| [Kanban board](Sources/LazyReorderExamples/Kanban/README.md) | six columns with limits, steps, pinned and locked cards, and a column that folds |
| [Sprint planning](Sources/LazyReorderExamples/Sprint/README.md) | a backlog and its sprints, with an order kept as ranks |
| [Support desk](Sources/LazyReorderExamples/Support/README.md) | a queue of 10,000 requests and five people, with a save that can fail |
| [Form builder](Sources/LazyReorderExamples/Form/README.md) | questions with text fields, dragged by a handle into the sections of a form |
| [Trip planner](Sources/LazyReorderExamples/Trip/README.md) | days whose times follow the order, with a drop line that says them |

How to use each part of the library is in [the guide](../Sources/LazyReorder/README.md).

## By what you want to do

### What may go where

| To | See |
| --- | --- |
| Refuse a place by the item, where it comes from and where it would go | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#allow-or-refuse-a-place-by-the-card-where-it-comes-from-and-where-it-would-go), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#let-an-item-go-back-only-to-the-group-it-belongs-to), [Trip](Sources/LazyReorderExamples/Trip/README.md#refuse-a-place-by-the-time-it-would-be-such-as-opening-hours) |
| Close a group or a list for an item as a whole | [Sprint](Sources/LazyReorderExamples/Sprint/README.md#close-a-group-for-good-so-that-it-takes-nothing), [Support](Sources/LazyReorderExamples/Support/README.md#refuse-an-item-for-a-whole-list-by-who-can-take-it) |
| Limit how many items a column or group holds (a WIP limit) | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#limit-how-many-cards-a-column-holds-a-wip-limit), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#limit-how-much-fits-into-a-group), [Support](Sources/LazyReorderExamples/Support/README.md#limit-how-many-items-a-list-takes), [Form](Sources/LazyReorderExamples/Form/README.md#limit-how-many-items-a-section-holds) |
| Keep an order of steps, or an item after the one it depends on | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#set-the-order-of-the-steps-so-that-no-card-skips-one), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#refuse-a-place-by-an-order-that-holds-over-all-groups-such-as-what-depends-on-what), [Form](Sources/LazyReorderExamples/Form/README.md#keep-an-item-after-the-one-it-depends-on-over-all-sections) |
| Keep pinned or important items on top | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#keep-pinned-cards-on-top), [Support](Sources/LazyReorderExamples/Support/README.md#keep-important-items-on-top) |
| Lock items, so that they can't be dragged | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#lock-a-single-card-so-that-it-cant-be-dragged), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#lock-the-items-that-are-done), [Support](Sources/LazyReorderExamples/Support/README.md#lock-an-item-while-somebody-works-on-it), [Form](Sources/LazyReorderExamples/Form/README.md#lock-the-first-and-the-last-item), [Trip](Sources/LazyReorderExamples/Trip/README.md#lock-items-that-are-fixed-such-as-a-booking) |
| Turn dragging off: read only, disabled, locked | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#make-the-whole-board-read-only), [Form](Sources/LazyReorderExamples/Form/README.md#turn-off-all-dragging-while-the-form-is-locked) |

### While an item is held

| To | See |
| --- | --- |
| Show your own message and picture over a place that is disabled or not allowed | [Kanban, the message](Sources/LazyReorderExamples/Kanban/README.md#show-your-own-message-when-a-card-is-held-over-a-column-that-is-not-allowed), [Kanban, the picture](Sources/LazyReorderExamples/Kanban/README.md#change-the-picture-in-the-hand-over-a-place-that-is-disabled), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#say-why-a-place-is-closed-on-the-card-in-the-hand), [Support](Sources/LazyReorderExamples/Support/README.md#say-in-the-picture-in-the-hand-what-a-drop-would-do-or-why-it-is-not-allowed), [Form](Sources/LazyReorderExamples/Form/README.md#show-a-message-with-the-reason-under-the-item-in-the-hand-when-a-place-is-not-allowed), [Trip](Sources/LazyReorderExamples/Trip/README.md#show-the-reason-on-the-card-in-the-hand-over-a-place-that-is-disabled) |
| Say what would work instead | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#show-your-own-message-when-a-card-is-held-over-a-column-that-is-not-allowed), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#say-why-a-place-is-closed-on-the-card-in-the-hand), [Support](Sources/LazyReorderExamples/Support/README.md#show-who-can-take-the-item-from-the-moment-it-is-held), [Form](Sources/LazyReorderExamples/Form/README.md#show-a-message-with-the-reason-under-the-item-in-the-hand-when-a-place-is-not-allowed), [Trip](Sources/LazyReorderExamples/Trip/README.md#say-what-would-work-instead-of-a-place-that-is-not-allowed) |
| Highlight where the item can go, before the pointer is there | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#light-up-the-columns-that-take-the-card-before-it-gets-there), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#highlight-the-groups-that-take-the-issue-and-dim-the-disabled-ones), [Support](Sources/LazyReorderExamples/Support/README.md#show-who-can-take-the-item-from-the-moment-it-is-held), [Form](Sources/LazyReorderExamples/Form/README.md#say-in-each-section-whether-the-item-fits-in), [Trip](Sources/LazyReorderExamples/Trip/README.md#darken-the-groups-that-cant-take-the-item-before-the-pointer-is-there) |
| Say what a drop would change: the room left, the points, the times | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#say-in-the-heading-what-a-drop-would-leave), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#show-what-a-drop-would-change-before-it-is-made), [Trip](Sources/LazyReorderExamples/Trip/README.md#say-in-the-heading-what-a-drop-would-do-to-the-group) |
| Mark the row beside the drop line, or beside a refused place | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#light-up-the-edge-of-the-row-that-the-line-is-at), [Form](Sources/LazyReorderExamples/Form/README.md#darken-the-row-beside-a-disabled-place-where-no-line-shows), [Trip](Sources/LazyReorderExamples/Trip/README.md#know-which-row-the-drop-line-is-at) |
| Keep a reason on screen after a drop that was refused | [Sprint](Sources/LazyReorderExamples/Sprint/README.md#leave-the-reason-on-screen-after-a-drop-that-was-refused) |
| Change nothing in the data during a drag | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#let-nothing-change-the-board-during-a-drag), [Support](Sources/LazyReorderExamples/Support/README.md#hold-back-a-change-from-outside-until-the-drag-is-over), [Trip](Sources/LazyReorderExamples/Trip/README.md#let-nothing-change-the-plan-during-a-drag) |

### The look of the drag

| To | See |
| --- | --- |
| Custom drag preview, made from the row | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#lift-the-card-in-the-hand-a-custom-drag-preview-made-from-the-row-itself), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#lift-the-card-in-the-hand-a-custom-drag-preview-made-from-the-row-itself), [Form](Sources/LazyReorderExamples/Form/README.md#make-a-tall-item-smaller-in-the-hand) |
| Custom drag preview, drawn anew | [Support](Sources/LazyReorderExamples/Support/README.md#draw-a-drag-preview-of-your-own-instead-of-the-row), [Trip](Sources/LazyReorderExamples/Trip/README.md#draw-a-drag-preview-of-your-own-instead-of-the-row) |
| Custom drop indicator: a line of your own, with a time on it too | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#draw-your-own-line-where-the-card-would-land-a-custom-drop-indicator), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#draw-the-drop-line-under-the-held-card-so-that-it-strikes-out-no-words), [Form](Sources/LazyReorderExamples/Form/README.md#draw-a-different-drop-line-in-each-list-a-custom-drop-indicator), [Trip](Sources/LazyReorderExamples/Trip/README.md#put-words-on-the-drop-line-such-as-a-time-a-custom-drop-indicator) |
| Color and thickness of the library's drop line | [Support](Sources/LazyReorderExamples/Support/README.md#change-the-color-and-the-thickness-of-the-drop-line) |
| Light up a whole card or list as the drop target | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#light-up-the-columns-that-take-the-card-before-it-gets-there), [Support, the light](Sources/LazyReorderExamples/Support/README.md#light-up-a-whole-card-where-the-item-would-go), [Support, the place](Sources/LazyReorderExamples/Support/README.md#make-a-whole-card-the-drop-target-not-only-its-rows) |
| Change the pulse after the drop, or turn it off | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#match-the-pulse-after-the-drop-and-the-card-left-behind-to-your-app), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#match-the-pulse-after-the-drop-and-the-card-left-behind-to-your-app), [Support](Sources/LazyReorderExamples/Support/README.md#change-the-color-and-the-thickness-of-the-drop-line), [Form](Sources/LazyReorderExamples/Form/README.md#turn-off-the-pulse-after-a-drop-and-show-your-own-mark), [Trip](Sources/LazyReorderExamples/Trip/README.md#match-the-pulse-after-the-drop-to-your-app) |
| Turn off the library's highlight of an empty group | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#match-the-pulse-after-the-drop-and-the-card-left-behind-to-your-app), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#match-the-pulse-after-the-drop-and-the-card-left-behind-to-your-app), [Support](Sources/LazyReorderExamples/Support/README.md#change-the-color-and-the-thickness-of-the-drop-line), [Form](Sources/LazyReorderExamples/Form/README.md#turn-off-the-librarys-highlight-of-an-empty-group), [Trip](Sources/LazyReorderExamples/Trip/README.md#match-the-pulse-after-the-drop-to-your-app) |
| Another look for each list | [Trip](Sources/LazyReorderExamples/Trip/README.md#give-two-lists-of-one-container-a-different-look) |

### Lists, groups and rows

| To | See |
| --- | --- |
| Two lists or more side by side, such as a board | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#drag-cards-between-columns-that-stand-side-by-side), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#drag-between-two-lists-side-by-side-each-with-groups-in-it-nested-groups), [Support](Sources/LazyReorderExamples/Support/README.md#drag-from-one-long-list-into-several-small-ones), [Form](Sources/LazyReorderExamples/Form/README.md#drag-from-a-palette-of-blocks-into-a-form), [Trip](Sources/LazyReorderExamples/Trip/README.md#drag-between-a-plan-and-a-list-of-ideas-each-with-groups-in-it-nested-groups) |
| Groups inside each list (nested groups) | [Sprint](Sources/LazyReorderExamples/Sprint/README.md#drag-between-two-lists-side-by-side-each-with-groups-in-it-nested-groups), [Form](Sources/LazyReorderExamples/Form/README.md#drag-from-a-palette-of-blocks-into-a-form), [Trip](Sources/LazyReorderExamples/Trip/README.md#drag-between-a-plan-and-a-list-of-ideas-each-with-groups-in-it-nested-groups) |
| Sticky headers | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#keep-the-heading-of-a-column-in-view-as-a-sticky-header), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#keep-the-headings-of-the-groups-in-view-as-sticky-headers), [Form](Sources/LazyReorderExamples/Form/README.md#keep-the-headings-of-the-sections-in-view-as-sticky-headers), [Trip](Sources/LazyReorderExamples/Trip/README.md#keep-the-headings-of-the-days-in-view-as-sticky-headers) |
| Collapse and expand: a closed group that opens under a held item | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#expand-a-collapsed-column-while-a-card-is-held-on-it), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#expand-a-collapsed-group-while-an-issue-is-held-on-its-heading), [Trip](Sources/LazyReorderExamples/Trip/README.md#collapse-and-expand-groups-and-open-a-closed-one-under-a-held-item) |
| Drop into a collapsed group | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#collapse-a-column-to-a-strip-that-still-takes-a-card), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#drop-into-a-collapsed-group-and-leave-it-closed-or-keep-it-open-after-the-drop), [Trip, the heading](Sources/LazyReorderExamples/Trip/README.md#highlight-the-heading-of-a-collapsed-group-as-a-drop-target), [Trip, the place](Sources/LazyReorderExamples/Trip/README.md#choose-the-place-yourself-after-a-drop-on-a-collapsed-group-and-keep-it-open) |
| Empty groups and lists: a placeholder that takes a drop | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#show-words-of-your-own-in-an-empty-column-and-let-it-take-a-card), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#show-words-in-an-empty-group-once-it-is-opened), [Support](Sources/LazyReorderExamples/Support/README.md#show-words-of-your-own-in-an-empty-list-and-change-them-while-an-item-is-over-it), [Form](Sources/LazyReorderExamples/Form/README.md#show-a-dashed-placeholder-in-an-empty-section-and-light-it-up-as-a-drop-target), [Trip](Sources/LazyReorderExamples/Trip/README.md#show-in-an-empty-group-what-a-drop-would-do) |
| A long list of 10,000 rows | [Support](Sources/LazyReorderExamples/Support/README.md#reorder-a-list-of-10000-rows) |
| Rows of very different heights | [Form](Sources/LazyReorderExamples/Form/README.md#mix-rows-of-very-different-heights) |
| A drag handle | [Form](Sources/LazyReorderExamples/Form/README.md#drag-only-by-a-drag-handle) |
| Text fields and buttons in rows, and the keyboard focus after a move | [Form, fields and buttons](Sources/LazyReorderExamples/Form/README.md#put-text-fields-buttons-and-menus-into-rows-that-can-be-dragged), [Form, the focus](Sources/LazyReorderExamples/Form/README.md#keep-the-keyboard-focus-in-a-field-when-its-row-goes-to-another-list) |

### Saving, and moves without a drag

| To | See |
| --- | --- |
| Put a drop into an array of groups, right in the first frame | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#put-a-drop-into-an-array-of-columns-with-one-call), [Form](Sources/LazyReorderExamples/Form/README.md#number-the-items-anew-in-the-same-frame-as-the-drop), [Trip](Sources/LazyReorderExamples/Trip/README.md#work-out-values-from-the-order-right-in-the-first-frame-after-the-drop) |
| Use a store of your own, not an array of groups | [Support](Sources/LazyReorderExamples/Support/README.md#use-a-store-that-is-not-an-array-of-groups) |
| Save the order as ranks for a database (a fractional index) | [Sprint](Sources/LazyReorderExamples/Sprint/README.md#save-the-order-as-ranks-for-a-database-a-fractional-index) |
| Save on a server, with a rollback when that fails | [Support](Sources/LazyReorderExamples/Support/README.md#save-a-drop-on-a-server-and-take-it-back-when-that-fails-a-rollback) |
| Drop into a filtered or searched list | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#drop-into-a-filtered-list-with-cards-hidden-between-the-rows), [Support](Sources/LazyReorderExamples/Support/README.md#drop-into-a-list-that-a-search-has-filtered) |
| Undo and redo | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#undo-and-redo-a-drop), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#undo-several-moves-as-one-step), [Support](Sources/LazyReorderExamples/Support/README.md#undo-and-redo-a-drop-or-many-moves-as-one-step), [Form](Sources/LazyReorderExamples/Form/README.md#undo-a-drop-among-other-steps-such-as-a-deleted-item), [Trip](Sources/LazyReorderExamples/Trip/README.md#undo-and-redo-a-drop) |
| Move from a menu or with keys, by the same rules | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#move-a-card-from-a-menu-or-with-keys-by-the-same-rules), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#move-an-issue-from-a-menu-or-with-keys-by-the-same-rules), [Support](Sources/LazyReorderExamples/Support/README.md#send-an-item-to-another-list-with-a-key-or-from-a-menu-by-the-same-rules), [Form](Sources/LazyReorderExamples/Form/README.md#move-an-item-from-a-menu-with-keys-or-with-voiceover-by-the-same-rules), [Trip](Sources/LazyReorderExamples/Trip/README.md#move-an-item-to-a-group-from-a-menu-or-with-keys-by-the-same-rules) |
| Scroll to an item that was moved without a drag | [Kanban](Sources/LazyReorderExamples/Kanban/README.md#move-a-card-from-a-menu-or-with-keys-by-the-same-rules), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#move-an-issue-from-a-menu-or-with-keys-by-the-same-rules), [Support](Sources/LazyReorderExamples/Support/README.md#scroll-to-a-row-that-was-moved-without-a-drag), [Form](Sources/LazyReorderExamples/Form/README.md#move-an-item-from-a-menu-with-keys-or-with-voiceover-by-the-same-rules), [Trip](Sources/LazyReorderExamples/Trip/README.md#move-an-item-to-a-group-from-a-menu-or-with-keys-by-the-same-rules) |

### Without any code

Auto scroll at the edges, Esc and a drop outside as a cancel, a drop that stands in its place in the first frame, clicks and menus
that still work: the library does all this by itself. What of it each page lets one see is at the end of its list: [Kanban](Sources/LazyReorderExamples/Kanban/README.md#without-any-code-here), [Sprint](Sources/LazyReorderExamples/Sprint/README.md#without-any-code-here), [Support](Sources/LazyReorderExamples/Support/README.md#without-any-code-here), [Form](Sources/LazyReorderExamples/Form/README.md#without-any-code-here), [Trip](Sources/LazyReorderExamples/Trip/README.md#without-any-code-here).

## By name

Which pages use a public name of the library in their code, the files they share in `Shared/` included. Where no page writes a
name, the link goes to its place in the guide. A type that a closure hands over, such as `LazyReorderDrag`, stands with the pages
that write its name, and others use what is in it.

### Views and modifiers

| Name | Pages |
| --- | --- |
| `lazyReorderContainer`, `LazyReorderForEach`, `LazyReorderGroupReader`, `lazyReorderStyle` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `LazyReorderHeading`, `LazyReorderRowReader` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `lazyReorderHandle` | [Form](Sources/LazyReorderExamples/Form/README.md) |
| `lazyReorderHeadingBehavior` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md) |
| `LazyReorderHeldRowPicture` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Form](Sources/LazyReorderExamples/Form/README.md) |

### What `lazyReorderContainer` takes

| Name | Pages |
| --- | --- |
| `allowsMove`, `onDragChange`, `preview` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `dropLine` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `isEnabled` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Form](Sources/LazyReorderExamples/Form/README.md) |
| `showsDropPulse` | [Form](Sources/LazyReorderExamples/Form/README.md) |

### What `LazyReorderForEach` takes

| Name | Pages |
| --- | --- |
| `canDrag`, `empty` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `acceptsDrop` | [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md). That of `lazyReorderHeadingBehavior`: none |
| `isOpen` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |

### What `lazyReorderHeadingBehavior` takes

| Name | Pages |
| --- | --- |
| `opensGroupAfter` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md) |
| `closesGroup`, `LazyReorderGroupClosing`, `whenDragEnds`, `whenPointerLeaves`, `afterPointerLeaves` | none, see [the guide](../Sources/LazyReorder/README.md#closed-and-empty-groups) |

### What `lazyReorderStyle` takes

| Name | Pages |
| --- | --- |
| `heldRowOpacityInList`, `targetedGroupBackgroundColor` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `targetedGroupBackgroundCornerRadius` | none, see [the guide](../Sources/LazyReorder/README.md#the-look-of-a-drag) |
| `dropPulseColor`, `dropPulseCornerRadius` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `dropLineColor` | [Support](Sources/LazyReorderExamples/Support/README.md) |
| `dropLineThickness` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Support](Sources/LazyReorderExamples/Support/README.md) |

### What a view is told of the drag

| Name | Pages |
| --- | --- |
| `isTargeted`, `acceptsHeldItem` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `isOpenedByDrag` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `dropLineEdge` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `isNearestToPointer` | [Form](Sources/LazyReorderExamples/Form/README.md) |
| `length` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `LazyReorderGroupState` | [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `LazyReorderHeadingState` | [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `LazyReorderRowState` | none writes the name of what a `LazyReorderRowReader` hands over, see [the guide](../Sources/LazyReorder/README.md#a-row-that-lights-up) |
| `LazyReorderDropLineState` | none writes the name of what `dropLine:` hands over, see [the guide](../Sources/LazyReorder/README.md#a-line-of-your-own) |

### What `onDragChange:` is told

| Name | Pages |
| --- | --- |
| `LazyReorderDrag`, `targetedGroupID`, `targetAcceptsHeldItem` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `event`, `began`, `isInProgress` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `droppedWithoutMove`, `targetedGroupIDBeforeChange` | [Sprint](Sources/LazyReorderExamples/Sprint/README.md) |
| `LazyReorderDragEvent`, `targetChanged`, `dropped`, `cancelled`, `completedMove` | none, see [the guide](../Sources/LazyReorder/README.md#following-a-drag) |

### A move and its places

| Name | Pages |
| --- | --- |
| `LazyReorderMove`, `itemID`, `destination`, `groupID`, `apply`, `reversedMove`, `toGroupID`, `beforeItemID`, `stepsForwardInGroup` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `source`, `previousItemID` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md) |
| `nextItemID` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `indexInGroup` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Support](Sources/LazyReorderExamples/Support/README.md), [Form](Sources/LazyReorderExamples/Form/README.md) |
| `wasDroppedOnHeading` | [Kanban](Sources/LazyReorderExamples/Kanban/README.md), [Sprint](Sources/LazyReorderExamples/Sprint/README.md), [Trip](Sources/LazyReorderExamples/Trip/README.md) |
| `LazyReorderPlace` | [Sprint](Sources/LazyReorderExamples/Sprint/README.md) |
| `LazyReorderSingleGroup`, `stepsForward` | none, see [the guide](../Sources/LazyReorder/README.md#without-dragging) |
