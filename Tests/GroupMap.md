# Which tests a change needs

1. Take each source file you changed, and the groups in its row below.
2. For the five files that every drag passes through, take the row of what your change does.
3. Run each group in a call of its own. Never tests of the library and of the demo in one call: both take the keyboard
   focus. A time is about what the group takes alone.

A new source file needs a row, and a new suite a group: a test fails without.

## Groups of the library

### rules

About 1 minute. Rules that need no list on screen, and this map.

    swift test --filter '^LazyReorderTests\..*(DragStateTests/|EdgeScrollSpeedRuleTests/|GroupItemsTests/|DropTargetTests/|ListDirectionTests/|GroupStateTests/|LandingScrollTests/|LocksPublicAPITests/|LostPlaceSearchTests/|LostPlaceRuleTests/|JumpInMidViewTests/|MoveTests/|MovePlaceTests/|MoveWithoutDragTests/|SavingOrderTests/|DropPlaceTests/|DrawnPlacePointTests/|PlaceGuessTests/|PressPathTests/|PressWatchTests/|LayerPictureTests/|TwoListsRuleTests/|TwoListsStateTests/|TwoListsPublicAPITests/|PublicAPITests/|WaitTests/|AllowsMoveTests/|GroupMapTests/)'

### horizontal

About 1 minute. A list from left to right: its line, picture, pulse, clicks, locks, handle and cancel, its
scrolling at the edges and after a drop, its groups and empty groups, several of them in one container, and its
headings: pinned ones, closed groups and the pulse around a heading. Also lists that run both ways in one container, and
the layouts apps put a horizontal list in, also one that turns into a vertical one.

    swift test --filter '^LazyReorderTests\..*(HorizontalListTests/|HorizontalScrollingTests/|HorizontalGroupsTests/|HorizontalHeadingsTests/|HorizontalRightToLeftTests/|MixedListAxesTests/|HorizontalLayoutTests/|HorizontalAxisSwitchTests/)'

### press

About 1 minute. Where a drag starts and where a click goes: a click, a gesture of a row, a heading over rows, a handle, a
margin.

    swift test --filter '^LazyReorderTests\..*(ClickTests/|HandleTests/|MarginDragTests/)'

### locks

About 1 minute. Locked items, and a list whose dragging is off.

    swift test --filter '^LazyReorderTests\..*(GroupLockTests/|LockedItemTests/|DraggingOffTests/)'

### cancel

About 1 minute. A drag that is cancelled or cut short.

    swift test --filter '^LazyReorderTests\..*(CancelTests/|TwoListsLocksAndCancelWithMouseTests/)'

### edge-drops

About 1 minute. A drop at an edge of a list that scrolled, with rows of all heights.

    swift test --filter '^LazyReorderTests\..*(DropWhileEdgeScrollingTests/)'

### edge-scroll

About 1 minute. A list that scrolls by itself while an item is held.

    swift test --filter '^LazyReorderTests\..*(EdgeScrollInListTests/)'

### groups

About 1 minute. Items in groups, empty ones too, rows that go from one to another, and headings that stay in view.

    swift test --filter '^LazyReorderTests\..*(HiddenWindowGroupsTests/|HeadingTests/)'

### closed-groups

About 1 minute. Groups that are closed or empty and take an item by their heading.

    swift test --filter '^LazyReorderTests\..*(ClosedGroupTests/)'

### nothing-lost

About 1 minute. What the drag and the app write as groups open and close, and as a drag ends, reaches every view that
reads it.

    swift test --filter '^LazyReorderTests\..*(OpenedGroupDrawingTests/)'

### groups-at-edges

About 1 minute. Groups while the list scrolls, and a drop far from where the item was taken.

    swift test --filter '^LazyReorderTests\..*(EdgeScrollAcrossGroupsTests/|FarDropTests/)'

### two-lists

About 1 minute. Two lists side by side.

    swift test --filter '^LazyReorderTests\..*(HiddenWindowListsTests/|TwoListsEdgeTests/|DragBetweenListsWithMouseTests/)'

### moving-rows

About 1 minute. Rows or the whole container that move or change their height while an item is held, one container
around a split view, and a list that is replaced by another one through its id.

    swift test --filter '^LazyReorderTests\..*(HeightTests/|SelectionTests/|MovedContainerTests/|SplitViewTests/|ReplacedListTests/)'

### cut-off-rows

About 1 minute. Where the list stands after a drop beside a row that is cut off.

    swift test --filter '^LazyReorderTests\..*(CutOffRowDropTests/(?!equalRows)|ChangedHeightDropTests/)'

### equal-rows

About 1 minute: one test, over every cut of a row, at both edges. The list stands after a drop among rows of one height.

    swift test --filter '^LazyReorderTests\..*(CutOffRowDropTests/equalRowsAreSeenAndTheListDoesNotJump)'

### jumped-list

About 1 minute. A drop after which SwiftUI would jump.

    swift test --filter '^LazyReorderTests\..*(JumpedListDropTests/)'

### lost-place

About 1 minute. A list that lost its place is put where it stood, and the app's own scroll wins.

    swift test --filter '^LazyReorderTests\..*(LostPlaceTests/(?!aBarTheAppShows|aSearchEvaluatesFewRows|aSearchThatIsGivenUp))'

### lost-place-search

About 1 minute. What the search for a lost place costs, and what is shown when it gives up.

    swift test --filter '^LazyReorderTests\..*(LostPlaceTests/(aSearchEvaluatesFewRows|aSearchThatIsGivenUp))'

### bar-in-move

About 1 minute. A lost place while the app shows a bar in its move.

    swift test --filter '^LazyReorderTests\..*(LostPlaceTests/aBarTheAppShowsInItsMoveDoesNotHideTheRows)'

### drawn

About 1 minute. What is drawn while an item is held and after the drop: the picture, the line, the pulse.

    swift test --filter '^LazyReorderTests\..*(HiddenWindowListTests/[a-z])'

### app-choices

About 1 minute. What an app can choose and is told, its look, the examples of the two READMEs and the rules on their text.

    swift test --filter '^LazyReorderTests\..*(AppChoiceTests/|ReadmeTests/|TwoReadmeTests/|StyleTests/|DecoratedPictureTests/|DragChangeTests/)'

### reactions

About 1 minute. What the views of an app read of the drag, the readers of a group, the heading and a row, and the line
an app draws itself.

    swift test --filter '^LazyReorderTests\..*(ReactionTests/|OwnDropLineTests/)'

## Files of Sources/LazyReorder

| Files | Groups |
| --- | --- |
| `DragState.swift`, `LazyReorderContainer.swift`, `LazyReorderForEach.swift`, `DragOverlayView.swift`, `EdgeScroller.swift` | by what the change does |
| `CancelWatch.swift` | cancel |
| `DrawnPlace.swift` | rules, moving-rows, horizontal |
| `ListDirection.swift` | rules, horizontal |
| `DropPlace.swift` | rules, edge-drops, edge-scroll, groups, two-lists |
| `BoundItem.swift`, `DropTarget.swift`, `LazyReorderMove.swift`, `LazyReorderPlace.swift` | rules, groups, two-lists |
| `EmptyGroupView.swift` | rules, groups, two-lists, moving-rows, horizontal |
| `HeadingCover.swift`, `LazyReorderHeading.swift` | press, groups, closed-groups, reactions, horizontal |
| `ClosedGroups.swift`, `HeadingHold.swift`, `LazyReorderHeadingBehavior.swift` | closed-groups, nothing-lost, reactions, horizontal |
| `LazyReorderGroupReader.swift`, `LazyReorderRowReader.swift`, `LazyReorderDropLineState.swift` | reactions, horizontal |
| `EdgeScrollSpeed.swift` | rules, edge-drops, edge-scroll |
| `LostPlaceSearch.swift`, `PlaceGuess.swift` | rules, lost-place, lost-place-search, bar-in-move |
| `GroupItems.swift` | rules, locks, groups, two-lists |
| `GroupOrder.swift` | rules, groups |
| `LandingScroll.swift` | rules, edge-drops, edge-scroll, groups-at-edges, cut-off-rows, equal-rows, jumped-list, lost-place, lost-place-search, bar-in-move |
| `LayerPicture.swift` | rules, drawn |
| `LazyReorderHandle.swift`, `OtherMouseButtonFilter.swift` | press, cancel |
| `LazyReorderStyle.swift` | app-choices, drawn |
| `LazyReorderHeldRowPicture.swift` | rules, drawn, app-choices |
| `LazyReorderDrag.swift` | cancel, app-choices |
| `PressWatch.swift` | rules, press |
| `RowHost.swift` | groups, two-lists |

## Files every drag passes through

Run `rules` with the named tests added to its filter, in one call, and then the groups of the row.

| What the change does | Tests to add to `rules` | Groups |
| --- | --- | --- |
| a drop | `theFirstPictureAfterADropIsRight`, `anItemGoesToTheEndAndBackToTheStart` | edge-drops, cut-off-rows, jumped-list, lost-place, drawn, nothing-lost |
| a scroll | `reachesTheVeryEndAndStart`, `anItemGoesToTheEndAndBackToTheStart` | edge-scroll, edge-drops, groups-at-edges, lost-place, moving-rows |
| a press | `aClickOfAnotherButtonWhileAnItemIsHeldIsNotTold`, `aFieldTakesTheClickAndTheText`, `aDoubleClickReachesTheRow` | press, locks, cancel, moving-rows, drawn |
| groups | `aGroupDeletedWhileItsItemIsHeldDoesNoHarm`, `groupsThatChangePlacesKeepTheirRules` | groups, groups-at-edges, two-lists, locks |
| two lists | `aDropInAnotherListIsToldOnce`, `onlyTheListUnderThePointerHasAPlace` | two-lists, cancel, locks, groups |
| a cancel | `escEndsTheDragAndGoesNoFurther`, `theFirstPictureAfterACancelIsAsBefore` | cancel, press, locks, nothing-lost |
| what an app chooses or is told | `thePulseBeginsWhenItIsStarted`, `theShortestExampleWorks` | app-choices, drawn |

## Groups of the demo

### demo-groups

About 1 minute. The demo's lists and groups, dragged.

    swift test --filter '^LazyReorderDemoTests\..*(ListCasesTests/|GroupChecksTests/|GroupCasesTests/)'

### demo-two-lists

About 3 minutes. The checks of two lists side by side in the demo.

    swift test --filter '^LazyReorderDemoTests\..*(ListChecksTests/)'

### demo-checks

About 3 minutes. The checks of the held picture, of the ends of a drag, of locks and of heights, and of horizontal lists.

    swift test --filter '^LazyReorderDemoTests\..*(CancelRulesTests/|CancelCheckTests/|CheckRulesTests/|DemoListWindowTests/|PictureRuleTests/|PictureCheckTests/|EdgeChecksTests/|ExpectedRowsTests/|HeightChecksTests/|LockCasesTests/|ControlRowTests/|ControlChecksTests/|HoverResultTests/|HorizontalChecksTests/|HorizontalCasesTests/)'

### demo-pages

About 1 minute. The demo's pages and lists, and this map.

    swift test --filter '^LazyReorderDemoTests\..*(DemoCasesTests/|ChangeWhileHeldTests/|CasePageTests/|DemoListsTests/|BuiltRowCounterTests/|GroupMapTests/)'

### demo-measuring

About 1 minute. The rules and tools that measure.

    swift test --filter '^LazyReorderDemoTests\..*(MarkedPixelsTests/|MarkAndPulseTests/|DropFramesTests/|MainThreadRulesTests/|DropRecordTests/|DropPlanTests/|RunPlaceTests/|DemoCommandTests/|ScreenPartTests/|LateChangesTests/|FirstPressTests/|ScrollCostsTests/|ScrollRunTests/|ShortfallsTests/|MainThreadWatchTests/|MovesWithoutLibraryTests/)'

## Files of Sources/LazyReorderDemo

| Files | Groups |
| --- | --- |
| `BuiltRowCounter.swift`, `DemoModel.swift`, `DemoListsView.swift`, `DemoData.swift`, `Measure/RunApp.swift` | demo-groups, demo-two-lists, demo-checks, demo-pages, demo-measuring |
| `DemoCase.swift` | demo-groups, demo-two-lists, demo-checks, demo-pages |
| `Measure/SimulatedMouse.swift` | demo-groups, demo-two-lists, demo-checks, demo-measuring |
| `Measure/MarkedPixels.swift` | demo-checks, demo-pages, demo-measuring |
| `Checks/DemoListWindow.swift`, `Checks/CheckRun.swift` | demo-groups, demo-two-lists, demo-checks |
| `Checks/GroupChecks.swift` | demo-groups |
| `Checks/ListChecks.swift`, `Checks/TwoListsWindow.swift` | demo-two-lists |
| `Checks/CancelChecks.swift`, `Checks/ControlChecks.swift`, `Checks/EdgeChecks.swift`, `Checks/HeightChecks.swift`, `Checks/HoverResult.swift`, `Checks/LockChecks.swift`, `Checks/HorizontalChecks.swift`, `ControlLog.swift` | demo-checks |
| `DemoApp.swift`, `DemoSession.swift`, `DemoWindow.swift`, `ManualDragRecording.swift` | demo-pages |
| `Measure/DropPlan.swift` | demo-pages, demo-measuring |
| `DemoCommand.swift` | demo-checks, demo-measuring |
| `Main.swift`, `Measure/FrameRateStrip.swift`, `Measure/RecordingClock.swift`, `Measure/MeasureRun+Closing.swift`, `Measure/MeasureRun+OtherList.swift`, `Measure/DropFrames.swift`, `Measure/DropRecord.swift`, `Measure/FirstPress.swift`, `Measure/LateChanges.swift`, `Measure/MainThread.swift`, `Measure/MeasureRun.swift`, `Measure/DragRecorder.swift`, `Measure/ScreenWatch.swift`, `Measure/ScrollCosts.swift`, `Measure/ScrollRun.swift`, `Measure/EventDeliveryProbe.swift`, `Measure/Shortfalls.swift` | demo-measuring |

## Other files

- `README.md`, `Sources/LazyReorder/README.md`, `LICENSE`, `Package.swift`, `Archive/Package.swift`: rules, app-choices.
- `STANDARDS.md`: demo-pages, demo-measuring (tests read it and hold its limits).

No test runs what is in `Main.swift` and `DemoApp.swift`, nor the runs `checkControls` and `checkLocks`, but for the hovers of
the controls: their groups only show that they still build.
