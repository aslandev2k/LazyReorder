import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

struct DemoCasesTests {
    private func ids(_ lists: DemoLists) -> [Int] { (lists.firstList + lists.secondList).flatMap(\.items).map(\.id) }

    private func demoCase(_ id: String) throws -> DemoCase { try #require(DemoCase.all.first { $0.id == id }) }

    /// 2.3 is the third bullet or table row of section 2.
    private func standards() throws -> Set<String> {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../STANDARDS.md")
        var found: Set<String> = [], section = "", count = 0, rows = 0
        for line in try String(contentsOf: file, encoding: .utf8).split(separator: "\n") {
            if line.hasPrefix("## ") {
                section = line.dropFirst(3).prefix { $0.isNumber }.description
                (count, rows) = (0, 0)
            } else if !section.isEmpty, line.hasPrefix("- ") || line.hasPrefix("|") {
                if line.hasPrefix("|") {
                    rows += 1
                    // The heading of the table and the rule under it.
                    if rows <= 2 { continue }
                }
                count += 1
                found.insert("\(section).\(count)")
            }
        }
        return found
    }

    @Test func noIdIsUsedTwice() {
        #expect(Set(DemoCase.all.map(\.id)).count == DemoCase.all.count)
        #expect(Set(DemoCase.sections.map(\.id)).count == DemoCase.sections.count)
        for demoCase in DemoCase.all {
            let items = ids(demoCase.lists), groups = (demoCase.lists.firstList + demoCase.lists.secondList).map(\.id)
            #expect(Set(items).count == items.count, "\(demoCase.id)")
            #expect(Set(groups).count == groups.count, "\(demoCase.id)")
        }
    }

    @Test func eachSaysWhatToTryAndWhatToExpect() throws {
        let known = try standards()
        #expect(known.count == 34)
        for demoCase in DemoCase.all {
            #expect(!demoCase.title.isEmpty && !demoCase.toTry.isEmpty && !demoCase.toExpect.isEmpty, "\(demoCase.id)")
            #expect(!demoCase.standards.isEmpty && known.isSuperset(of: demoCase.standards), "\(demoCase.id)")
            #expect(demoCase.look.hasSecondList == !demoCase.lists.secondList.isEmpty, "\(demoCase.id)")
        }
        // These can't be seen by hand: a run measures them, or a unit test proves them.
        #expect(known.subtracting(DemoCase.all.flatMap(\.standards)) == ["4.1", "4.2", "4.3", "4.5", "4.6", "6.4"])
    }

    /// The table of issue 11.
    @Test func everyCaseOfTheIssueIsThere() {
        let byIssue = Dictionary(grouping: DemoCase.all, by: \.issue).mapValues { $0.map(\.id) }
        #expect(byIssue == [
            2: ["long-and-short", "ten-thousand", "heights", "single", "own-picture", "no-pulse", "height-changes", "item-deleted", "new-neighbor"],
            3: ["edges"], 4: ["escape", "outside", "own-place"], 5: ["controls"],
            6: ["empty-first", "empty-last", "empty-in-a-row"], 7: ["widths", "empty-list", "refusing-list"],
            8: ["locked", "handle", "dragging-off"], 13: ["pinned-headings"], 30: ["closed-groups", "empty-headings"], 43: ["own-look"], 44: ["decorated-picture"], 45: ["told-of-the-drag"], 47: ["menu"], 50: ["reactions"], 52: ["rules-of-the-app"],
            78: ["horizontal-short-and-long", "horizontal-ten-thousand", "horizontal-headings", "horizontal-widths", "horizontal-right-to-left"],
            82: ["tray-and-list"],
            86: ["horizontal-narrow-window"],
        ])
    }

    @Test func theListsAreWhatTheTitlesSay() throws {
        func filled(_ id: String) throws -> [Bool] { try demoCase(id).lists.firstList.map { !$0.items.isEmpty } }
        #expect(try demoCase("ten-thousand").lists.itemCount == 10_000)
        #expect(try demoCase("single").lists.itemCount == 1)
        #expect(try demoCase("heights").lists.firstList[0].items[4].height > 1_200)
        #expect(try filled("empty-first") == [false, true, true])
        #expect(try filled("empty-last") == [true, true, false])
        #expect(try filled("empty-in-a-row") == [true, false, false, true])
        #expect(try demoCase("empty-list").lists.secondList.flatMap(\.items).isEmpty)
        #expect(try demoCase("closed-groups").lists.firstList.map(\.isOpen) == [true, false, true, false])
        #expect(try filled("empty-headings") == [true, false, false, true])
        #expect(try demoCase("locked").lists.firstList[0].items.filter(\.isLocked).map(\.id) == [2, 5, 6])
        #expect(try filled("own-look") == [true, false, true] && !demoCase("own-look").lists.secondList.isEmpty)
        #expect(DemoCase.all.filter(\.look.hasOwnLook).map(\.id) == ["own-look"])
        #expect(DemoCase.all.filter(\.look.hasDecoratedPicture).map(\.id) == ["decorated-picture"])
        #expect(DemoCase.all.filter(\.look.hasReactions).map(\.id) == ["reactions"])
        #expect(DemoCase.all.filter(\.look.hasOwnLine).map(\.id) == ["reactions"])
        // The tray says its own axis, the container keeps that of the list.
        #expect(DemoCase.all.filter(\.look.hasTray).map(\.id) == ["tray-and-list"])
        #expect(try filled("tray-and-list") == [true, false] && demoCase("tray-and-list").look.listAxis == .vertical)
    }

    /// A drag by hand can be compared with one of `--measure --heights mixed`.
    @Test func theFirstCaseHasTheListsOfAMeasuringRun() {
        #expect(DemoCase.first.lists == .sample() && DemoCase.first.look == DemoLook())
        #expect(DemoCase.all.filter(\.canRecord).map(\.id) == [DemoCase.first.id])
    }

    @Test func everyCaseIsDraggedByTheLibrary() throws {
        for demoCase in DemoCase.all {
            #expect(demoCase.provider == .library && demoCase.providers.contains(.system) == demoCase.worksWithSystem, "\(demoCase.id)")
        }
        // To compare with, where the system can do it.
        #expect(DemoCase.first.providers == [.none, .system, .library] && DemoCase.first.dragDescription.contains("compare"))
        let own = try demoCase("own-picture"), quiet = try demoCase("no-pulse")
        #expect(own.providers == [.none, .library] && own.dragDescription == "Dragged by the library.")
        #expect(own.look.hasOwnPicture && own.look.hasPulse && !quiet.look.hasPulse && !quiet.look.hasOwnPicture)
        #expect(try demoCase("dragging-off").dragDescription.contains("turned off"))
    }

    @Test func aChangeIsMadeToOneItem() {
        let start = DemoLists(firstList: DemoGroup.sample(items: 4, groups: 1, heights: .same), secondList: [])
        var lists = start
        var changed = lists.apply(.height(of: 1))
        #expect(changed && lists.firstList[0].items.map(\.height) == [40, 120, 40, 40])
        changed = lists.apply(.height(of: 1))
        #expect(changed && lists == start)
        changed = lists.apply(.add(after: 1))
        #expect(changed && ids(lists) == [0, 1, 4, 2, 3])
        changed = lists.apply(.delete(1))
        #expect(changed && ids(lists) == [0, 4, 2, 3])
        let after = lists
        for change in [ChangeWhileHeld.delete(1), .height(of: 1), .add(after: 1)] {
            changed = lists.apply(change)
            #expect(!changed && lists == after)
        }
    }

    @Test func theAppSaysWhatItWasTold() {
        let model = DemoModel(DemoCase.first)
        model.move(0, toGroup: 1, before: nil)
        model.move(0, toGroup: 1, before: 0)
        #expect(model.moveHistory.map(model.words) == ["Item 0 into Group 2, at the end", "Item 0 into Group 2, before Item 0 (nothing changed)"])
        // The recorder forgets the moves since the reset at each press. The window does not.
        model.movesSinceReset = []
        #expect(model.moveHistory.count == 2)
    }

    @Test func theMenuOfARowMovesItsItemAndTheAppIsToldAsOfADrop() async throws {
        let menuCase = try demoCase("menu")
        #expect(menuCase.look.rows == .menu && menuCase.lists.firstList.map(\.items.count) == [5, 5, 0])
        let model = DemoModel(menuCase)
        func ids() -> [[Int]] { model.lists.firstList.map { $0.items.map(\.id) } }
        // From the top of the menu, for an item of Group 1.
        let moveUp = 0, moveDown = 1, moveToTop = 2, moveToGroup2 = 3, moveToGroup3 = 4

        try await press(moveUp, of: DemoMoveMenu(model: model, itemID: 2))
        #expect(ids() == [[0, 2, 1, 3, 4], [5, 6, 7, 8, 9], []])
        try await press(moveDown, of: DemoMoveMenu(model: model, itemID: 2))
        #expect(ids() == [[0, 1, 2, 3, 4], [5, 6, 7, 8, 9], []])
        try await press(moveToTop, of: DemoMoveMenu(model: model, itemID: 2))
        #expect(ids() == [[2, 0, 1, 3, 4], [5, 6, 7, 8, 9], []])
        try await press(moveToGroup2, of: DemoMoveMenu(model: model, itemID: 2))
        #expect(ids() == [[0, 1, 3, 4], [5, 6, 7, 8, 9, 2], []])
        try await press(moveToGroup3, of: DemoMoveMenu(model: model, itemID: 0))
        #expect(ids() == [[1, 3, 4], [5, 6, 7, 8, 9, 2], [0]])
        #expect(model.moveHistory.count == 5 && model.moveHistory.allSatisfy { $0.didChangeOrder && $0.source != nil && $0.destination != nil })

        // The first one has nowhere to go up to: the app is not told of a move.
        try await press(moveUp, of: DemoMoveMenu(model: model, itemID: 1))
        #expect(model.moveHistory.count == 5 && ids() == [[1, 3, 4], [5, 6, 7, 8, 9, 2], [0]])
    }

    /// Presses a button of a menu with five entries, counted from the top. The buttons are shown in a window that is never
    /// put on screen: a context menu can't be opened without a pointer.
    private func press(_ entry: Int, of menu: some View) async throws {
        let buttons = MenuButtons(), frame = CGRect(x: 0, y: 0, width: 200, height: 300)
        let view = NSHostingView(rootView: VStack { menu }.buttonStyle(CollectedButtonStyle(buttons: buttons)))
        view.frame = frame
        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.contentView = nil }
        try await RunApp.wait("the buttons of the menu are shown", limit: 2) {
            view.layoutSubtreeIfNeeded()
            return buttons.pressByTop.count == 5
        }
        buttons.pressByTop.sorted { $0.key < $1.key }[entry].value()
    }

    @Test func aClickOnAHeadingOpensAndClosesItsGroup() throws {
        let model = DemoModel(try demoCase("closed-groups"))
        model.toggle(1)
        #expect(model.lists.firstList.map(\.isOpen) == [true, true, true, false])
        model.toggle(1)
        #expect(model.lists == (try demoCase("closed-groups")).lists)
    }

    @Test func startingOverPutsEverythingBack() throws {
        let session = DemoSession(try demoCase("empty-first"))
        let old = session.model
        old.move(0, toGroup: 0, before: nil)
        #expect(old.lists != session.current.lists)
        session.startOver()
        #expect(session.model !== old && session.model.lists == session.current.lists && session.model.moveHistory.isEmpty)
        session.open(try demoCase("locked"))
        #expect(session.current.id == "locked" && session.model.lists == session.current.lists && session.model.provider == .library)
    }
}

private final class MenuButtons { var pressByTop: [CGFloat: () -> Void] = [:] }

/// Keeps what each button does, by where it stands.
private struct CollectedButtonStyle: PrimitiveButtonStyle {
    let buttons: MenuButtons

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
            buttons.pressByTop[top] = { configuration.trigger() }
        }
    }
}

extension MainThreadTests {
    /// Waits for things that happen on the main thread. The tests of whole pages keep that busy for seconds, so
    /// never at the same time as they.
    @Suite(.serialized) struct ChangeWhileHeldTests {
        @Test func theListChangesOnlyWhileAnItemIsHeld() async throws {
            let lists = DemoLists(firstList: DemoGroup.sample(items: 4, groups: 1), secondList: [])
            let model = DemoModel(lists: lists, change: .delete(1), changeDelay: .milliseconds(20))
            model.note(.initial)
            model.note(.active)
            #expect(model.lists == lists)
            try await RunApp.wait("the item is deleted", limit: 2) { model.lists.itemCount == 3 }

            let releasedEarly = DemoModel(lists: lists, change: .delete(1), changeDelay: .milliseconds(20))
            /// Waits for the change of one that is held on: it starts now and its delay is longer, so when it has its
            /// change, the time of those that were let go before is over too.
            func waitForAHeldOne() async throws {
                let held = DemoModel(lists: lists, change: .delete(1), changeDelay: .milliseconds(40))
                held.note(.active)
                try await RunApp.wait("the item of the one held on is deleted", limit: 2) { held.lists.itemCount == 3 }
            }
            releasedEarly.note(.active)
            releasedEarly.note(.ended(.cancel))
            try await waitForAHeldOne()
            #expect(releasedEarly.lists == lists)

            // Let go when the time is over, before the change could run.
            let late = DemoModel(lists: lists, change: .delete(1), changeDelay: .zero)
            late.note(.active)
            late.note(.ended(.cancel))
            try await waitForAHeldOne()
            #expect(late.lists == lists)
        }
    }

    /// The page of each case in a window that is never put on screen.
    @Suite(.serialized) struct CasePageTests {
        /// The words above the lists must not make the page higher than the window.
        @Test func everyCaseFitsTheWindow() async throws {
            func parts(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(parts) }
            let session = DemoSession(), size = CGSize(width: 1_040, height: 760)
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoWindow(session: session))
            view.sizingOptions = []
            window.contentView = view
            for demoCase in DemoCase.all {
                session.open(demoCase)
                view.layoutSubtreeIfNeeded()
                try await RunApp.wait("the page of \(demoCase.id) is open", limit: 2) { window.title == demoCase.title }
                let built = session.model.built
                #expect((min(demoCase.lists.itemCount, 5)...60).contains(built.inList.now), "\(demoCase.id)")
                let scrollViews = parts(view).filter { $0 is NSScrollView }.map { $0.convert($0.bounds, to: nil) }
                // The sidebar and the lists.
                #expect(scrollViews.count == (demoCase.look.hasSecondList ? 3 : 2), "\(demoCase.id)")
                // The sidebar and a vertical list are high. A horizontal one, a tray too, is as high as its cards.
                let heights = demoCase.look.listAxis == .vertical && !demoCase.look.hasTray ? [] : [DemoItem.cardHeight]
                #expect(scrollViews.allSatisfy { CGRect(origin: .zero, size: size).contains($0) && ($0.height > 300 || heights.contains($0.height)) }, "\(demoCase.id): \(scrollViews)")
            }
            #expect(!window.isVisible)
            window.contentView = nil
        }

        /// With mouse events sent to a window that is beside every screen.
        @Test func everyCaseOfTheLibraryCanBeDragged() async throws {
            let size = CGSize(width: 820, height: 640)
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            defer { window.contentView = nil; window.orderOut(nil) }
            // A first group with nothing in it: see GroupCasesTests.
            for demoCase in DemoCase.all where demoCase.provider == .library && !demoCase.lists.firstList[0].items.isEmpty && demoCase.look.isDraggingEnabled && demoCase.look.rows != .handle {
                let model = DemoModel(
                    lists: demoCase.lists, provider: .library, look: demoCase.look, change: demoCase.change, changeDelay: .milliseconds(20)
                )
                let view = NSHostingView(rootView: DemoListsView(model: model))
                view.sizingOptions = []
                window.contentView = view
                window.orderFrontRegardless()
                #expect(window.screen == nil)
                /// An event tells of no end of its work: these turns are its time, as between two frames of a pointer.
                func settle(_ turns: Int = 5) async throws {
                    for _ in 0..<turns { try await Task.sleep(for: .milliseconds(8)); view.layoutSubtreeIfNeeded() }
                }
                // The first list of a case with a tray is the tray: cards side by side, with no heading.
                let isRows = demoCase.look.listAxis == .vertical && !demoCase.look.hasTray
                /// - Parameter along: how far from the start of the first list.
                func mouse(_ type: NSEvent.EventType, _ along: CGFloat) async throws {
                    let point = isRows ? CGPoint(x: 40, y: along) : CGPoint(x: demoCase.look.isRightToLeft ? size.width - along : along, y: DemoItem.cardHeight / 2)
                    window.sendEvent(try #require(NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: point.x, y: size.height - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                    )))
                    try await settle()
                }
                try await RunApp.wait("the rows of \(demoCase.id) are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= min(demoCase.lists.itemCount, 5) }
                try await settle()
                // Item 0, over the lower half of Item 1 when there is one.
                let heading = demoCase.look.hasTray || demoCase.look.turnsWhenNarrow ? 0 : DemoGroup.headingLength(along: demoCase.look.listAxis)
                let start = heading + 10, items = demoCase.lists.firstList[0].items
                let end = items.count > 1 ? heading + items[0].height + items[1].height * 0.75 : start + 20
                try await mouse(.leftMouseDown, start)
                for along in [start + 8, start + 16, end, end] { try await mouse(.leftMouseDragged, along) }
                if demoCase.change != nil {
                    try await RunApp.wait("the list of \(demoCase.id) changes", limit: 2) { model.lists != demoCase.lists }
                }
                #expect(model.moveHistory.isEmpty, "\(demoCase.id)")
                try await mouse(.leftMouseUp, end)
                let first = Array(model.firstList[0].items.map(\.id).prefix(2))
                #expect(model.moveHistory.count == (items.count > 1 ? 1 : 0), "\(demoCase.id)")
                #expect(first == (items.count > 1 ? [1, 0] : [0]), "\(demoCase.id): \(first)")
                #expect(!model.isHeld, "\(demoCase.id)")
            }
        }

        @Test func everyCaseBuildsOnlyWhatIsSeen() async throws {
            let session = DemoSession()
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 820, height: 760), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            for demoCase in DemoCase.all {
                session.open(demoCase)
                let view = NSHostingView(rootView: DemoCasePage(session: session))
                view.sizingOptions = []
                window.contentView = view
                view.layoutSubtreeIfNeeded()
                let count = demoCase.lists.itemCount, built = session.model.built
                try await RunApp.wait("the rows of \(demoCase.id) are built", limit: 2) { built.inList.now >= min(count, 5) }
                #expect(built.inList.highest <= min(count, 60), "\(demoCase.id)")
            }
            #expect(!window.isVisible)
            window.contentView = nil
        }
    }
}
