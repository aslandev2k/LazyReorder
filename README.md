# LazyReorder

Drag to reorder for lazy SwiftUI lists on macOS, with drops that land at once.

A Swift package that adds drag and drop reordering to a `LazyVStack` or a `LazyHStack` in a `ScrollView`, a vertical or a
horizontal list: within a list, between groups, and between lists, such as the columns of a board. No dependencies, MIT.
[What it does not do, and what is not right yet](Sources/LazyReorder/README.md#what-it-does-not-do).

With SwiftUI's own `reorderable()` a dropped row waits about 0.3 seconds before it is drawn in its
place (measured on macOS 27.3). LazyReorder uses a drag of its own instead, so that it decides how
an item lands. [Which one to take](#lazyreorder-or-swiftuis-own) is below.

## What it does

- Stays lazy: only items in or near the visible area are built, in a list of 10,000 too.
- Works in a [horizontal list](Sources/LazyReorder/README.md#horizontal-lists) as in a vertical one, with the same names.
- Drops with no wait: the first frame the app draws after the release has the item in its new place, and nothing slides.
- Shows where the item would land with a line. No other item moves while one is held, but as a group opens or closes
  for the drag.
- Moves items between groups of a list, and between lists of a window, a vertical and a horizontal one too, empty ones too.
- Refuses a place by [a rule of your app](Sources/LazyReorder/README.md#what-may-go-where): by the item, where it comes from and where it would go.
- Takes an item into a closed or empty group by its heading, and opens a group the item is held on.
- Takes items of any height, or of any width in a horizontal list, also when a height or width changes on screen or while an item is held.
- Scrolls at the edges, to the very start and end of the list.
- Cancels with Esc, with a drop outside, and when the window or the app loses the keyboard.
- Leaves clicks, buttons, text fields and menus in a row as they are.
- Makes the same move without a drag, for a menu, a key or a test of your app.
- Locks single items, and drags by a handle.
- Hands your own views [what the drag does](Sources/LazyReorder/README.md#what-your-views-can-show): a border around a column, a group that refuses,
  a row that lights up. The line can be [a view of your own](Sources/LazyReorder/README.md#a-line-of-your-own).
- [Tells your app](Sources/LazyReorder/README.md#following-a-drag), if it asks, when an item is held, which group it is over and how the drag ended.
- Shows a pulse around the item on a drop, but not with Reduce Motion.
- Takes the [look of your app](Sources/LazyReorder/README.md#the-look-of-a-drag) for the line, the row left behind, the background of a group and the pulse.

The full list, with numbers, is in [STANDARDS.md](STANDARDS.md). What it does not do is [in the guide](Sources/LazyReorder/README.md#what-it-does-not-do).

## LazyReorder or SwiftUI's own

| | LazyReorder | SwiftUI's `reorderable()` |
| --- | --- | --- |
| Needs | macOS 27 | macOS 27, iOS 27 |
| Works in | a `LazyVStack` or a `LazyHStack` in a `ScrollView` | lists, stacks, grids and custom layouts |
| While an item is held | a line shows the place, the other items stand still unless a group opens or closes | the other items move to show a space |
| After the drop | in its place in the first frame the app draws, with [few exceptions](Sources/LazyReorder/README.md#what-it-does-not-do) | in its place after about 0.3 seconds (measured on macOS 27.3) |

Take SwiftUI's own for a grid, for iOS, or to drag items out to other apps. Take LazyReorder for a `LazyVStack` or a
`LazyHStack` where the wait after a drop is too long, or where the other items should stand still while one is held.
LazyReorder does not work in a `List`: take SwiftUI's own there too.

## Requirements

macOS 27 or later, Swift 6.4 or later.

## How to add it

The library is the folder `Sources/LazyReorder`. It has no dependencies, and an app that adds the package builds it alone:
neither the demo nor the tests. The [examples](#examples) are a package of their own, in `Examples/`: an app does
not build them either.

In Xcode, choose File > Add Package Dependencies and give it `https://github.com/aslandev2k/LazyReorder.git`. Or add it to
your `Package.swift`:

```swift
.package(url: "https://github.com/aslandev2k/LazyReorder.git", from: "1.0.0")
```

And to the target that uses it:

```swift
.product(name: "LazyReorder", package: "LazyReorder")
```

The versions follow [Semantic Versioning](https://semver.org): what your app uses of the library keeps working in every
1.x version, and only 2.0.0 could change it. The line above takes all of 1.x. What is new in each version is on the
[page of the releases](https://github.com/aslandev2k/LazyReorder/releases).

The folder can also be [copied into a target of your app](Sources/LazyReorder/README.md#copy-the-folder-into-a-target).

## From the archive

Each release has an archive with the library alone, `LazyReorder-<version>.zip`: the folder `Sources/LazyReorder`, a
`Package.swift` of its own and the license. Unpack it beside the `Package.swift` of your app, and add the folder there:

```swift
.package(path: "LazyReorder")
```

The target that uses it takes `.product(name: "LazyReorder", package: "LazyReorder")`. Keep the name of the folder,
`LazyReorder`: the package goes by it.

## The shortest example

Put `LazyReorderForEach` in place of `ForEach`, and `lazyReorderContainer` on the scroll view:

```swift
import LazyReorder
import SwiftUI

struct Item: Identifiable {
    let id: Int
    var title: String
}

struct ItemList: View {
    @State private var items = (1...10_000).map { Item(id: $0, title: "Item \($0)") }

    var body: some View {
        ScrollView {
            LazyVStack {
                LazyReorderForEach(items) { item in
                    Text(item.title).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
            }
        }
        .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
    }
}
```

## The guide

[`Sources/LazyReorder/README.md`](Sources/LazyReorder/README.md) says how to use the library, and goes along in every way to take it:

- [Saving the new order](Sources/LazyReorder/README.md#saving-the-new-order)
- [Groups](Sources/LazyReorder/README.md#groups), [headings](Sources/LazyReorder/README.md#headings), [closed and empty groups](Sources/LazyReorder/README.md#closed-and-empty-groups) and
  [two lists and more](Sources/LazyReorder/README.md#two-lists-and-more)
- [What may go where](Sources/LazyReorder/README.md#what-may-go-where), [locks and handles](Sources/LazyReorder/README.md#locks-and-handles) and moving
  [without dragging](Sources/LazyReorder/README.md#without-dragging)
- [What your views can show](Sources/LazyReorder/README.md#what-your-views-can-show), [following a drag](Sources/LazyReorder/README.md#following-a-drag),
  [the picture and the pulse](Sources/LazyReorder/README.md#the-picture-and-the-pulse) and [the look of a drag](Sources/LazyReorder/README.md#the-look-of-a-drag)
- [Good to know](Sources/LazyReorder/README.md#good-to-know), and [what it does not do](Sources/LazyReorder/README.md#what-it-does-not-do), with what is not right yet

## Examples

Five pages, each a whole screen of an app, in a package of their own in `Examples/` that takes the library as any app
does. They are dark, whatever the Mac is set to, and written to be read and copied from: a page is its folder and
`Shared/`.

```sh
swift run --package-path Examples LazyReorderExamples
```

| Page | What it is | What of the library it shows |
| --- | --- | --- |
| [Kanban board](Examples/Sources/LazyReorderExamples/Kanban/README.md) | A payments team's board of six columns | several lists, rules for what may go where (pinned cards stay on top), locked cards, read only, a folded column that takes a card |
| [Sprint planning](Examples/Sources/LazyReorderExamples/Sprint/README.md) | A backlog and its sprints, with the issues not planned yet at the right | headings that stay in view, closed sprints that open under a held issue, rules over the order of all sprints, an order kept as ranks |
| [Support desk](Examples/Sources/LazyReorderExamples/Support/README.md) | Requests shared out: a queue of 10,000 and five people who can help | a list of 10,000, a store that is not an array of groups, a picture drawn anew, a save that can fail and is taken back, a search and a filter by topic |
| [Form builder](Examples/Sources/LazyReorderExamples/Form/README.md) | Questions in sections: a question library, a form of three sections, and the form as a visitor sees it | rows of very different heights with text fields, a drag by a handle, a drop without a pulse, a form that can be locked |
| [Trip planner](Examples/Sources/LazyReorderExamples/Trip/README.md) | Four days in Lisbon, with ideas waiting for a day at the right | a drop line of the app's own that says when an entry would start, day headings that say what a drop would do, locked bookings, days and groups of ideas that can be closed |

Every page can undo and redo, and makes the same moves from a menu or with keys.

The name of a page leads to a list of all that it uses of the library. To find how something is done, such as a message of your
own while an item is held over a place that does not take it, go [by what you want to do, or by a name](Examples/README.md).

## Try the demo

```sh
swift run LazyReorderDemo
```

The sidebar has a case for each thing that can be tried by hand: long lists, very different heights,
empty and closed groups, two lists, locked items and more, a tray of cards above a list, and horizontal lists under a
heading of their own. Each one says what to try and what to expect, and shows the moves the app was told of. Command-R
puts it back as it was at the start.

Every case is dragged with the library. The picker below the lists changes to SwiftUI's own
`reorderable()`, where that can do the same, to compare the two. In the first case, turn on Record to see what each
drop did.

The demo can also drag by itself and print how smooth it was, from a release build. It ends with code 2 when a limit of
[STANDARDS.md](STANDARDS.md) is missed or not proven. `closing` drops into a list in which a group of 500 rows, which
the held item had opened above it, closes again. `--list-axis horizontal` measures a horizontal list of 10,000 cards:

```sh
swift run -c release LazyReorderDemo --measure library
swift run -c release LazyReorderDemo --measure library --list-axis horizontal
swift run -c release LazyReorderDemo --measure closing
swift run -c release LazyReorderDemo --help
```

Or drag by itself and say of each thing if it is right, here for scrolling at the edges, for groups,
for two lists, for clicks, the menu and hover, for what cancels a drag, for locks and handles, for heights that
change, and for horizontal lists. It ends with code 1 when one is not:

```sh
swift run LazyReorderDemo --check edges
swift run LazyReorderDemo --check groups
swift run LazyReorderDemo --check lists
swift run LazyReorderDemo --check controls
swift run LazyReorderDemo --check cancel
swift run LazyReorderDemo --check locks
swift run LazyReorderDemo --check heights
swift run LazyReorderDemo --check horizontal
```

## Make the archive

```sh
Archive/make.sh 1.0.0
```

It makes `.build/LazyReorder-1.0.0.zip`, the library alone as it is at the tag `1.0.0`. Name a folder after the version to
put it elsewhere.

## Give it a star

LazyReorder is free and open to everyone. If it saved you time, [give it a star](https://github.com/aslandev2k/LazyReorder):
that is how other developers find it.

- **Using it in an app?** [Tell me](https://github.com/aslandev2k/LazyReorder/issues/new), and I will list your app here.
- **Something wrong or missing?** [Open an issue](https://github.com/aslandev2k/LazyReorder/issues/new).

## License

MIT, see [LICENSE](LICENSE).
