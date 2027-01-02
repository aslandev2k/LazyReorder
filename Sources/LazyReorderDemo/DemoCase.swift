import SwiftUI

/// How the rows and lists of a case look.
nonisolated struct DemoLook: Equatable, Sendable {
    enum Rows: Sendable {
        case plain
        /// With a button, a text field and a menu.
        case controls
        case handle
        /// With a menu that moves the item, without a drag.
        case menu
    }

    var rows = Rows.plain
    /// Horizontal: each list is a row of cards, and a second list is below the first one.
    var listAxis = Axis.vertical
    var isRightToLeft = false
    var hasSecondList = true
    /// The first list is a row of cards above the second one, which is a vertical list as `listAxis` says: a container with
    /// lists of both axes. Neither has headings.
    var hasTray = false
    /// None: both lists are as wide.
    var secondWidth: CGFloat?
    /// Without them an empty list has nothing in it at all.
    var hasSecondHeadings = true
    var isDraggingEnabled = true
    /// What follows the pointer is drawn by the app.
    var hasOwnPicture = false
    /// The app puts a shadow, a scale and an opacity around the picture of the row.
    var hasDecoratedPicture = false
    var hasPulse = true
    /// An empty group says so in a view of the app's own.
    var hasEmptyText = false
    /// The headings stay in view while their rows scroll below them.
    var hasPinnedHeadings = false
    /// A click on a heading opens and closes its group, and the heading takes an item while its group shows no rows.
    var foldsGroups = false
    /// What the library draws has a look of the app's own, and the second list a line of another color.
    var hasOwnLook = false
    /// The app has a rule for every place, see ``DemoLists/allowsMove(_:_:)``.
    var hasMoveRules = false
    /// Views of the app show what the drag does: a border around a list, words in an empty group and in a heading, a row
    /// that lights up. The library draws no background then.
    var hasReactions = false
    /// The line is a view of the app's own, with a dot.
    var hasOwnLine = false
    /// A horizontal list in a wide window that runs downward in a narrow one, with no headings.
    var turnsWhenNarrow = false
}

/// Something that happens to the list while an item is held.
nonisolated enum ChangeWhileHeld: Equatable, Sendable {
    /// Between a low and a high one, in turns.
    case height(of: Int)
    case delete(Int)
    case add(after: Int)
}

/// One thing the library must do, with a list to try it on.
nonisolated struct DemoCase: Identifiable, Sendable {
    let id: String
    let title: String
    /// What to do.
    let toTry: String
    /// What must be seen then.
    let toExpect: String
    /// Lines of STANDARDS.md: 2.3 is the third one of section 2.
    let standards: [String]
    /// The issue that makes the library do it.
    let issue: Int
    /// Whether SwiftUI's own `reorderable()` can drag here too.
    var worksWithSystem = true
    var canRecord = false
    let lists: DemoLists
    var look = DemoLook(hasSecondList: false)
    var change: ChangeWhileHeld?

    /// The ways to drag here, the best one last.
    var providers: [ReorderProvider] { ReorderProvider.allCases.filter { $0 != .system || worksWithSystem } }

    var provider: ReorderProvider { providers.last ?? .none }

    var dragDescription: String {
        if !look.isDraggingEnabled { return "The library's drag is turned off here." }
        let isCompared = providers.contains(.system)
        return "Dragged by the library." + (isCompared ? " Pick system below to compare it with SwiftUI's own reorderable()." : "")
    }
}

nonisolated struct DemoCaseSection: Identifiable, Sendable {
    let title: String
    let cases: [DemoCase]
    var id: String { title }
}

extension DemoCase {
    nonisolated static let all = sections.flatMap(\.cases)
    nonisolated static let first = sections[0].cases[0]

    nonisolated static let sections = [
        DemoCaseSection(title: "Lists", cases: [
            DemoCase(
                id: "long-and-short", title: "Long and short",
                toTry: "Drag items in both lists, one right after the other. Turn on Record to see what each drop did.",
                toExpect: "The item is in its new place at once, nothing slides, and the app is told once. A band pulses once around the item and is gone after 0.7 s.",
                standards: ["3.1", "3.2", "3.3", "3.4", "3.6", "4.4"], issue: 2, canRecord: true, lists: .sample(), look: DemoLook()
            ),
            DemoCase(
                id: "ten-thousand", title: "10,000 items",
                toTry: "Drag an item, scroll far down, and drag another one.",
                toExpect: "The number of built items below follows the height of the window, not the length of the list. A drop does not scroll the list.",
                standards: ["1.1", "1.2", "3.5"], issue: 2, lists: .one(rows(0..<10_000))
            ),
            DemoCase(
                id: "heights", title: "Very different heights",
                toTry: "Drag low items past high ones, and the other way round. Item 4 is higher than the window.",
                toExpect: "No other item moves while one is held. The line is right between two items: before the one whose upper half is under the pointer, after it over the lower half.",
                standards: ["2.6", "2.7", "6.1", "6.2"], issue: 2,
                lists: .one(rows(0..<200) { $0 == 4 ? 1_600 : DemoHeights.mixed.height(of: $0) })
            ),
            DemoCase(
                id: "single", title: "A single item",
                toTry: "Drag the item and drop it in its own list.",
                toExpect: "The item stays where it is, and the app is not told of a move.",
                standards: ["2.5"], issue: 2, lists: .one(rows(0..<1))
            ),
            DemoCase(
                id: "own-picture", title: "Own picture",
                toTry: "Drag an item.",
                toExpect: "The picture at the pointer is the one the app gives, not the row.",
                standards: ["2.1"], issue: 2, worksWithSystem: false, lists: .one(rows(0..<20)),
                look: DemoLook(hasSecondList: false, hasOwnPicture: true)
            ),
            DemoCase(
                id: "decorated-picture", title: "A shadow on the picture",
                toTry: "Drag items of the left list, also to the one on the right. Take one at its left end, and another one at its right end.",
                toExpect: "The picture is the row, a little larger and a little clear, with a shadow that is cut off nowhere. It is held at the point where you took it.",
                standards: ["2.1", "5.2"], issue: 44, worksWithSystem: false,
                lists: DemoLists(firstList: [rows(0..<20)], secondList: [rows(100..<120, group: 1)]), look: DemoLook(hasDecoratedPicture: true)
            ),
            DemoCase(
                id: "own-look", title: "Another look",
                toTry: "Drag items of the left list, over its rows, into its empty group and to the list on the right. Drop them.",
                toExpect: "The line is thick and orange, green over the right list, and the row left behind is hardly seen. The empty group turns blue with round corners. The pulse is orange with square corners, as the rows are.",
                standards: ["2.6", "3.6", "5.1"], issue: 43, worksWithSystem: false,
                lists: DemoLists(firstList: [rows(0..<5, group: 0), rows(5..<5, group: 1), rows(5..<10, group: 2)], secondList: [rows(100..<110, group: 3)]),
                look: DemoLook(hasEmptyText: true, hasOwnLook: true)
            ),
            DemoCase(
                id: "no-pulse", title: "No pulse",
                toTry: "Drop an item. Then turn on Reduce Motion in System Settings and do the same in another case.",
                toExpect: "The item is in its place at once, with no pulse. Clicks work as always.",
                standards: ["3.6", "4.7"], issue: 2, worksWithSystem: false, lists: .one(rows(0..<20)),
                look: DemoLook(hasSecondList: false, hasPulse: false)
            ),
        ]),
        DemoCaseSection(title: "Changes While Held", cases: [
            DemoCase(
                id: "height-changes", title: "A height changes",
                toTry: "Hold an item for more than a second. Item 3 gets higher or lower.",
                toExpect: "The others move with no jump, and the line is still right between two items.",
                standards: ["6.2", "6.3"], issue: 2, lists: .one(rows(0..<30)), change: .height(of: 3)
            ),
            DemoCase(
                id: "item-deleted", title: "An item is deleted",
                toTry: "Hold an item for more than a second. Item 3 goes away. Start over, and hold Item 3 itself.",
                toExpect: "The item lands where the line was. Item 3 does not come back, also when it was the one held.",
                standards: ["3.1"], issue: 2, lists: .one(rows(0..<30)), change: .delete(3)
            ),
            DemoCase(
                id: "new-neighbor", title: "A new neighbor",
                toTry: "Hold Item 3 for more than a second, and let go near it. A new item comes in after it.",
                toExpect: "The line follows the new order, and the item lands where the line was.",
                standards: ["3.1", "6.2"], issue: 2, lists: .one(rows(0..<30)), change: .add(after: 3)
            ),
        ]),
        DemoCaseSection(title: "Beyond the Screen", cases: [
            DemoCase(
                id: "edges", title: "Past the edges",
                toTry: "Hold an item near the bottom edge, then near the top one. Use the wheel while it is held, too.",
                toExpect: "The list scrolls to its very start and end, and the item stays with the pointer.",
                standards: ["1.3", "2.2"], issue: 3, lists: .one(rows(0..<300))
            ),
        ]),
        DemoCaseSection(title: "Cancel", cases: [
            DemoCase(
                id: "escape", title: "Esc",
                toTry: "Drag an item and press Esc before letting go. Then switch to another app during a drag.",
                toExpect: "The picture and the line are gone at once, no item moves, and the app is not told of a move.",
                standards: ["2.4"], issue: 4, lists: .one(rows(0..<30))
            ),
            DemoCase(
                id: "outside", title: "A drop outside",
                toTry: "Let go of an item over the sidebar, and outside the window.",
                toExpect: "No item moves, and the app is not told of a move.",
                standards: ["2.4"], issue: 4, lists: .one(rows(0..<30))
            ),
            DemoCase(
                id: "own-place", title: "A drop on its own place",
                toTry: "Drag an item away and back, and let go over its own row.",
                toExpect: "No item moves, and the app is not told of a move.",
                standards: ["2.5"], issue: 4, lists: .one(rows(0..<30))
            ),
        ]),
        DemoCaseSection(title: "Clicks", cases: [
            DemoCase(
                id: "controls", title: "Button, field and menu",
                toTry: "Click the button and the name, also with a slightly shaky hand. Type in the field. Right-click the row. Then drag an item by its name past others.",
                toExpect: "The button and the row count each click, the field takes the text, and the menu opens, with no drag. The row under the pointer is lighter, but during a drag no other row gets lighter or flickers.",
                standards: ["2.3"], issue: 5, lists: .one(rows(0..<30)), look: DemoLook(rows: .controls, hasSecondList: false)
            ),
        ]),
        DemoCaseSection(title: "Groups", cases: [
            DemoCase(
                id: "empty-first", title: "First group empty",
                toTry: "Drop an item into Group 1, then drag it out again.",
                toExpect: "The empty group changes its background while the item is over it, and takes it.",
                standards: ["5.1", "5.3"], issue: 6,
                lists: .one(rows(0..<0, group: 0), rows(0..<5, group: 1), rows(5..<10, group: 2))
            ),
            DemoCase(
                id: "empty-last", title: "Last group empty",
                toTry: "Drop an item into Group 3. Drop others just above and just below the heading of Group 2.",
                toExpect: "The empty group takes the item. Beside a heading it is clear which group gets it.",
                standards: ["5.1", "5.3"], issue: 6,
                lists: .one(rows(0..<5, group: 0), rows(5..<10, group: 1), rows(10..<10, group: 2)),
                look: DemoLook(hasSecondList: false, hasEmptyText: true)
            ),
            DemoCase(
                id: "empty-in-a-row", title: "Two empty in a row",
                toTry: "Drop an item into Group 2, and another one into Group 3.",
                toExpect: "Only the group under the pointer changes its background, and that one gets the item.",
                standards: ["5.1", "5.3"], issue: 6,
                lists: .one(rows(0..<5, group: 0), rows(5..<5, group: 1), rows(5..<5, group: 2), rows(5..<10, group: 3))
            ),
            DemoCase(
                id: "pinned-headings", title: "Headings that stay in view",
                toTry: "Scroll until a heading lies over rows. Press on it and move. Then drag an item from further down and drop it on the heading.",
                toExpect: "The press on the heading takes nothing. The line is right below the heading, and the item lands there, where it is seen.",
                standards: ["3.5", "5.3"], issue: 13, worksWithSystem: false,
                lists: .one(rows(0..<30, group: 0), rows(30..<60, group: 1), rows(60..<90, group: 2)),
                look: DemoLook(hasSecondList: false, hasPinnedHeadings: true)
            ),
            DemoCase(
                id: "closed-groups", title: "Closed groups",
                toTry: "Drop an item on the heading of Group 2. Hold another one on the heading of Group 4 until it opens, and drop it between two rows. Click a heading to open or close its group.",
                toExpect: "The heading changes its background, the item goes to the end of the group, which stays closed, and a band pulses around the heading. A group that opened for the drag is closed again after it.",
                standards: ["3.6", "5.1"], issue: 30, worksWithSystem: false,
                lists: .one(rows(0..<3, group: 0), rows(3..<200, group: 1, isOpen: false), rows(200..<203, group: 2), rows(203..<208, group: 3, isOpen: false)),
                look: DemoLook(hasSecondList: false, foldsGroups: true)
            ),
            DemoCase(
                id: "empty-headings", title: "Empty groups with only a heading",
                toTry: "Drop an item on the heading of Group 2. Then hold one on the heading of Group 3, and drop it in the space that opens.",
                toExpect: "An empty group has no space of its own. Its heading takes the item and changes its background. Held on it, a space opens that takes the item too.",
                standards: ["5.1", "5.3"], issue: 30, worksWithSystem: false,
                lists: .one(rows(0..<5, group: 0), rows(5..<5, group: 1), rows(5..<5, group: 2), rows(5..<10, group: 3)),
                look: DemoLook(hasSecondList: false, foldsGroups: true)
            ),
        ]),
        DemoCaseSection(title: "Between Lists", cases: [
            DemoCase(
                id: "widths", title: "Different widths",
                toTry: "Drag items from the wide list to the narrow one and back. Scroll one of them first.",
                toExpect: "The picture is drawn above both lists and never cut off. Only the list under the pointer has a line.",
                standards: ["5.2"], issue: 7,
                lists: DemoLists(firstList: [rows(0..<100)], secondList: [rows(100..<200, group: 1)]), look: DemoLook(secondWidth: 180)
            ),
            DemoCase(
                id: "empty-list", title: "An empty list",
                toTry: "Drop an item into the empty list on the right.",
                toExpect: "All of the empty list changes its background while the item is over it, and it takes the item.",
                standards: ["5.2"], issue: 7,
                lists: DemoLists(firstList: [rows(0..<20)], secondList: [rows(20..<20, group: 1)]), look: DemoLook(hasSecondHeadings: false)
            ),
            DemoCase(
                id: "refusing-list", title: "A list that refuses",
                toTry: "Drop an item on the list on the right, which takes none.",
                toExpect: "That list shows no line, no item moves, and the app is not told of a move.",
                standards: ["2.4", "5.2"], issue: 7, worksWithSystem: false,
                lists: DemoLists(firstList: [rows(0..<20)], secondList: [rows(100..<105, group: 1, name: "Takes no items", takesItems: false)]), look: DemoLook()
            ),
            DemoCase(
                id: "told-of-the-drag", title: "What the app is told",
                toTry: "Hold an item over its list, over the empty group, over the list that takes none and outside the window. Let go there, or press Esc.",
                toExpect: "The line under the lists says where the item is held, and after the drag how it ended.",
                standards: ["3.4", "7.3"], issue: 45, worksWithSystem: false,
                lists: DemoLists(firstList: [rows(0..<8), rows(8..<8, group: 1)], secondList: [rows(100..<105, group: 2, name: "Takes no items", takesItems: false)]), look: DemoLook()
            ),
        ]),
        DemoCaseSection(title: "Without Dragging", cases: [
            DemoCase(
                id: "menu", title: "A menu moves an item",
                toTry: "Right-click a row and pick Move Up, Move Down, Move to Top or another group. Then drag an item.",
                toExpect: "The item moves as the menu says, and Up and Down stop at the ends of its group. The app is told of it below, as of a drop.",
                standards: ["2.3", "3.4"], issue: 47, worksWithSystem: false,
                lists: .one(rows(0..<5, group: 0), rows(5..<10, group: 1), rows(10..<10, group: 2)),
                look: DemoLook(rows: .menu, hasSecondList: false)
            ),
        ]),
        DemoCaseSection(title: "Rules of the App", cases: [
            DemoCase(
                id: "rules-of-the-app", title: "Rules that depend on each other",
                toTry: "Take two items from To do into Doing, then one back. Drag an item with a pin below one without.",
                toExpect: "No line shows where a rule says no, and nothing moves there: back to an earlier group, into Doing once it has three, a pinned item below another one or another one above it.",
                standards: ["7.4"], issue: 52, worksWithSystem: false,
                lists: .one(
                    rows(0..<4, group: 0, name: "To do"), rows(4..<6, group: 1, name: "Doing, 3 at most", itemLimit: 3, pinned: [4]),
                    rows(6..<8, group: 2, name: "Done", pinned: [6])
                ),
                look: DemoLook(hasSecondList: false, hasMoveRules: true)
            ),
        ]),
        DemoCaseSection(title: "Views of the App", cases: [
            DemoCase(
                id: "reactions", title: "Views that answer a held item",
                toTry: "Hold an item over its own group, over the empty Group 2, on the heading of Group 3 and over the list on the right, which takes none. Drop it, or press Esc.",
                toExpect: "The list the item is over has a border, red where the group under the pointer refuses it. The row beside the line lights up, red where the item is refused. The line is the app's own, with a dot. The empty group says so in words, the heading of a closed group by its color, and the library draws no background. All of it is gone at once after the drop.",
                standards: ["2.6", "5.1", "5.2"], issue: 50, worksWithSystem: false,
                lists: DemoLists(
                    firstList: [rows(0..<5, group: 0), rows(5..<5, group: 1), rows(5..<10, group: 2, isOpen: false)],
                    secondList: [rows(100..<105, group: 3, name: "Takes no items", takesItems: false)]
                ),
                look: DemoLook(foldsGroups: true, hasReactions: true, hasOwnLine: true)
            ),
        ]),
        DemoCaseSection(title: "Locks and Handles", cases: [
            DemoCase(
                id: "locked", title: "Locked items",
                toTry: "Drag an item with a lock. Then drag another one past it.",
                toExpect: "The locked item can't be dragged. Others move past it.",
                standards: ["7.1"], issue: 8, worksWithSystem: false,
                lists: .one(rows(0..<30, locked: [2, 5, 6]))
            ),
            DemoCase(
                id: "handle", title: "A handle",
                toTry: "Drag an item by its handle, then by its text.",
                toExpect: "Only the handle starts a drag.",
                standards: ["7.2"], issue: 8, worksWithSystem: false,
                lists: .one(rows(0..<30)), look: DemoLook(rows: .handle, hasSecondList: false)
            ),
            DemoCase(
                id: "dragging-off", title: "Dragging turned off",
                toTry: "Drag any item. Click a button and right-click a row.",
                toExpect: "No drag starts. Clicks and menus work.",
                standards: ["2.3"], issue: 8,
                lists: .one(rows(0..<30)), look: DemoLook(rows: .controls, hasSecondList: false, isDraggingEnabled: false)
            ),
        ]),
        DemoCaseSection(title: "Vertical and Horizontal Lists", cases: [
            DemoCase(
                id: "tray-and-list", title: "A tray above a list",
                toTry: "Drag cards of the tray into the list below it, and rows into the tray, also into its empty space after the last card. Hold one near the end of each.",
                toExpect: "The line lies between two rows of the list and stands between two cards of the tray. Each one scrolls by itself along its own axis. The item is in its new place at once.",
                standards: ["2.2", "2.6", "3.1", "5.2"], issue: 82, worksWithSystem: false,
                lists: DemoLists(firstList: [rows(0..<6, height: cardWidth), rows(6..<6, group: 1)], secondList: [rows(100..<200, group: 2)]),
                look: DemoLook(hasTray: true)
            ),
        ]),
        DemoCaseSection(title: "Horizontal Lists", cases: [
            DemoCase(
                id: "horizontal-short-and-long", title: "Two rows of cards",
                toTry: "Drag cards of the short list into the long one below it, and back. Hold one between the two, and near an end of the long one.",
                toExpect: "The picture is cut off nowhere, the line stands upright between two cards, and the long list scrolls by itself. The card is in its new place at once.",
                standards: ["2.2", "2.6", "3.1", "5.2"], issue: 78, worksWithSystem: false,
                lists: DemoLists(firstList: [rows(0..<6, height: cardWidth)], secondList: [rows(100..<300, group: 1, height: cardWidth)]),
                look: DemoLook(listAxis: .horizontal)
            ),
            DemoCase(
                id: "horizontal-ten-thousand", title: "10,000 cards",
                toTry: "Hold a card near the right end until the list has scrolled far, and drop it. Then drag one back to the left end.",
                toExpect: "The list scrolls to its very ends. The number of built items below follows the width of the window, not the length of the list.",
                standards: ["1.1", "1.2", "1.3", "2.2"], issue: 78, worksWithSystem: false,
                lists: .one(rows(0..<10_000, height: cardWidth)), look: DemoLook(listAxis: .horizontal, hasSecondList: false)
            ),
            DemoCase(
                id: "horizontal-headings", title: "Groups with headings",
                toTry: "Scroll, and drag cards between the groups: onto the heading of the empty Group 2, and onto that of the closed Group 3.",
                toExpect: "A heading stays in view while its cards scroll under it. The headings of the empty group and of the closed one change their background and take the card.",
                standards: ["5.1", "5.3"], issue: 78, worksWithSystem: false,
                lists: .one(
                    rows(0..<4, group: 0, height: cardWidth), rows(4..<4, group: 1), rows(4..<10, group: 2, isOpen: false, height: cardWidth),
                    rows(10..<40, group: 3, height: cardWidth)
                ),
                look: DemoLook(listAxis: .horizontal, hasSecondList: false, hasPinnedHeadings: true, foldsGroups: true)
            ),
            DemoCase(
                id: "horizontal-widths", title: "Very different widths",
                toTry: "Drag narrow cards past wide ones, and the other way round. Item 4 is wider than the window.",
                toExpect: "No other card moves while one is held. The line is right between two cards: before the one whose left half is under the pointer, after it over the right half.",
                standards: ["2.6", "2.7", "6.1", "6.2"], issue: 78, worksWithSystem: false,
                lists: .one(rows(0..<100) { $0 == 4 ? 2_000 : [48, 96, 64, 200, 120, 56, 320, 80][$0 % 8] }),
                look: DemoLook(listAxis: .horizontal, hasSecondList: false)
            ),
            DemoCase(
                id: "horizontal-right-to-left", title: "From right to left",
                toTry: "Drag cards, also near both ends. The list starts at the right.",
                toExpect: "Over the right half of a card the line is before it, over the left half after it. The list scrolls by itself at both ends.",
                standards: ["2.2", "2.6", "2.7"], issue: 78, worksWithSystem: false,
                // As wide as the heading: from right to left SwiftUI gets lost among views of different widths.
                lists: .one(rows(0..<100) { _ in DemoGroup.headingWidth }), look: DemoLook(listAxis: .horizontal, isRightToLeft: true, hasSecondList: false)
            ),
            DemoCase(
                id: "horizontal-narrow-window", title: "Cards that turn into rows",
                toTry: "Drag cards. Make the window narrow, so that they turn into rows, and drag them again. Then make it wide again.",
                toExpect: "A row of cards in a wide window, a list of rows in a narrow one. The items can be dragged after each change, and the line is where they land.",
                standards: ["2.2", "2.6", "3.1"], issue: 86, worksWithSystem: false,
                lists: .one(rows(0..<30, height: cardWidth)), look: DemoLook(listAxis: .horizontal, hasSecondList: false, turnsWhenNarrow: true)
            ),
        ]),
    ]

    /// Wide enough for the title of a card, in one line.
    nonisolated private static func cardWidth(_ id: Int) -> CGFloat { 96 }

    /// A group of rows, plain ones if no height is given.
    private nonisolated static func rows(
        _ ids: Range<Int>, group: Int = 0, name: String? = nil, takesItems: Bool = true, isOpen: Bool = true, locked: Set<Int> = [],
        itemLimit: Int? = nil, pinned: Set<Int> = [], height: (Int) -> CGFloat = { DemoHeights.same.height(of: $0) }
    ) -> DemoGroup {
        DemoGroup(id: group, name: name ?? "Group \(group + 1)", items: ids.map { id in
            DemoItem(id: id, height: height(id), hue: DemoItem.hue(of: id), isLocked: locked.contains(id), isPinned: pinned.contains(id))
        }, takesItems: takesItems, isOpen: isOpen, itemLimit: itemLimit)
    }
}

extension DemoLists {
    /// Only the first list has something in it.
    fileprivate nonisolated static func one(_ groups: DemoGroup...) -> DemoLists { DemoLists(firstList: groups, secondList: []) }
}
