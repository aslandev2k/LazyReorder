import AppKit
// Not @testable: what an app can write, as the README shows it.
import LazyReorder
import SwiftUI
import Testing

private struct MinimalExample: View {
    @State private var items = [Item(id: 1), Item(id: 2)]

    var body: some View {
        ScrollView {
            LazyVStack {
                LazyReorderForEach(items) { item in Text("Item \(item.id)") }
            }
        }
        .lazyReorderContainer(for: Item.self) { move in move.apply(to: &items) }
    }
}

private struct AllOptionsExample: View {
    @State private var groups = [ItemGroup(id: 1, items: [Item(id: 1)]), ItemGroup(id: 2, items: [])]

    var body: some View {
        HStack {
            list.lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
                move.apply(to: &groups, items: \.items)
            }
            list.lazyReorderContainer(for: Item.self, in: groups.map(\.id), showsDropPulse: false) { move in
                move.apply(to: &groups, items: \.items)
            } preview: { item in Text("Item \(item.id)") }
            ScrollView { LazyVStack { LazyReorderForEach(groups[0].items) { Text("Item \($0.id)") } } }
                .lazyReorderContainer(for: Item.self, showsDropPulse: false) { move in
                    if move.destination.nextItemID == nil { move.apply(to: &groups[0].items) }
                } preview: { item in Text("Item \(item.id)") }
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack {
                ForEach(groups) { group in
                    LazyReorderForEach(group.items, in: group.id) { item in Text("Item \(item.id)") } empty: {
                        Text("No items").frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

/// Every form that takes a line of the app's own.
private struct OwnLineFormsExample: View {
    @State private var items = [Item(id: 1), Item(id: 2)]

    var body: some View {
        HStack {
            list.lazyReorderContainer(for: Item.self, move: { move in move.apply(to: &items) }, dropLine: { line in bar(line.length) })
            list.lazyReorderContainer(for: Item.self, move: { move in move.apply(to: &items) }, preview: { item in Text("Item \(item.id)") }, dropLine: { line in bar(line.length) })
            list.lazyReorderContainer(for: Item.self, move: { move in move.apply(to: &items) }, preview: { _, row in row }, dropLine: { line in bar(line.length) })
            list.lazyReorderContainer(for: Item.self, in: [1], move: { _ in }, dropLine: { line in bar(line.length) })
            list.lazyReorderContainer(for: Item.self, in: [1], move: { _ in }, preview: { item in Text("Item \(item.id)") }, dropLine: { line in bar(line.length) })
            list.lazyReorderContainer(for: Item.self, in: [1], move: { _ in }, preview: { _, row in row }, dropLine: { line in bar(line.length) })
        }
    }

    private var list: some View {
        ScrollView { LazyVStack { LazyReorderForEach(items) { item in Text("Item \(item.id)") } } }
    }

    private func bar(_ length: CGFloat) -> some View { Capsule().frame(width: length, height: 4) }
}

/// What an app that places the item of a heading itself, and sets the times, can write.
private struct HeadingTimesExample: View {
    @State private var groups = [ItemGroup(id: 1, items: [Item(id: 1)]), ItemGroup(id: 2, items: [])]

    var body: some View {
        ScrollView {
            LazyVStack {
                ForEach(groups) { group in
                    LazyReorderHeading(of: group.id) { (heading: LazyReorderHeadingState) in
                        Text(heading.isTargeted ? "Drop" : "Group \(group.id)")
                    }
                    LazyReorderForEach(group.items, in: group.id, isOpen: false) { item in Text("Item \(item.id)") }
                }
            }
        }
        .lazyReorderHeadingBehavior(opensGroupAfter: nil, closesGroup: .afterPointerLeaves(.seconds(1)), acceptsDrop: false)
        .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in
            if !move.wasDroppedOnHeading { move.apply(to: &groups, items: \.items) }
        }
        .lazyReorderHeadingBehavior(closesGroup: LazyReorderGroupClosing.whenPointerLeaves)
    }
}

struct PublicAPITests {
    @Test func theExamplesOfTheReadmeShow() {
        for view in [
            NSHostingView(rootView: MinimalExample()), NSHostingView(rootView: AllOptionsExample()), NSHostingView(rootView: Readme.ItemList()), NSHostingView(rootView: Readme.StoreList()), NSHostingView(rootView: Readme.CardList()),
            NSHostingView(rootView: Readme.More.Groups()), NSHostingView(rootView: Readme.More.Columns()), NSHostingView(rootView: Readme.More.Locks()),
            NSHostingView(rootView: Readme.More.OwnPicture()), NSHostingView(rootView: Readme.More.FocusAcross()),
            NSHostingView(rootView: Readme.More.PinnedHeadings()), NSHostingView(rootView: Readme.More.PinnedHeading()),
            NSHostingView(rootView: Readme.More.ClosedGroups()), NSHostingView(rootView: Readme.More.SavedList()), NSHostingView(rootView: HeadingTimesExample()),
            NSHostingView(rootView: Readme.More.MenuList(groups: .constant(Readme.More.parts), store: Readme.More.NumberStore())),
            NSHostingView(rootView: Readme.More.MenuListWithoutGroups(items: .constant(Readme.More.parts[0].items))),
            NSHostingView(rootView: Readme.More.ColumnsWithOwnLook()), NSHostingView(rootView: Readme.More.DecoratedPicture()), NSHostingView(rootView: Readme.More.BadgedPicture()),
            NSHostingView(rootView: Readme.More.FollowedColumns()), NSHostingView(rootView: Readme.More.Board()),
            NSHostingView(rootView: Readme.More.MarkedColumns()), NSHostingView(rootView: Readme.More.MarkedList()), NSHostingView(rootView: Readme.More.MarkedHeadings()),
            NSHostingView(rootView: Readme.More.LitRows()), NSHostingView(rootView: Readme.More.DottedLine()), NSHostingView(rootView: OwnLineFormsExample()),
            NSHostingView(rootView: Readme.More.TrayAboveList()),
        ] as [NSView] {
            view.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
            view.layoutSubtreeIfNeeded()
            #expect(view.fittingSize.width > 0)
        }
    }

    /// Nothing in either README that was not compiled. How far a line stands in does not count.
    @Test(arguments: [("README.md", 4), ("Sources/LazyReorder/README.md", 33)])
    func everyExampleOfTheReadmeIsCompiled(path: String, count: Int) throws {
        let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent(), root = here.deletingLastPathComponent().deletingLastPathComponent()
        func lines(_ text: String) -> String {
            text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("import ") }.joined(separator: "\n")
        }
        let compiled = lines(try String(contentsOf: here.appending(path: "ReadmeExamples.swift"), encoding: .utf8))
        let manifest = lines(try String(contentsOf: root.appending(path: "Package.swift"), encoding: .utf8))
        let readme = try String(contentsOf: root.appending(path: path), encoding: .utf8)
        let examples = readme.components(separatedBy: "```swift\n").dropFirst().map { lines($0.components(separatedBy: "\n```")[0]) }
        #expect(examples.count == count)
        for example in examples {
            // Lines for the manifest of an app. The names in them are those of this package.
            if example.hasPrefix(".package(") || example.hasPrefix(".product(") {
                #expect(example.contains("LazyReorder") && manifest.contains(".library(name: \"LazyReorder\""))
            } else if example.hasPrefix("exclude:"), let settings = example.range(of: "swiftSettings:") {
                // A target that has the folder copied into it needs the settings of the library's own.
                #expect(manifest.contains(example[settings.lowerBound...]))
            } else {
                #expect(compiled.contains(example), "\(example)")
            }
        }
    }
}

extension HiddenWindowListTests {
    /// The shortest example of the README, copied into an app: it can be dragged by any part of a row, back and forth.
    @Suite struct ReadmeTests {
        @Test func theShortestExampleWorks() async throws {
            let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: Readme.ItemList())
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            /// An event tells an app of no end of its work: until what is drawn has stood still for some turns.
            func waitUntilStill(_ turns: Int = 5) async throws { try await sleepUntil(stillTurns: turns, snapshot: { try? renderedImageData() }, turn: view.layoutSubtreeIfNeeded) }
            // Without the pulse, which has a layer of its own above the list.
            func renderedImageData() throws -> Data {
                let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: picture)
                return try #require(picture.tiffRepresentation)
            }
            /// - Parameter x: right of the text there is nothing drawn.
            func dragAndDrop(from start: CGFloat, to end: CGFloat, x: CGFloat) async throws {
                let events: [(NSEvent.EventType, CGFloat)] = [(.leftMouseDown, start), (.leftMouseDragged, (start + end) / 2), (.leftMouseDragged, end), (.leftMouseDragged, end), (.leftMouseUp, end)]
                for (type, y) in events {
                    window.sendEvent(try #require(NSEvent.mouseEvent(
                        with: type, location: CGPoint(x: x, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                    )))
                    try await waitUntilStill()
                }
                // The pulse is over. An app is told nothing of it, so this is its time, 0.7 s at most, and more.
                try await Task.sleep(for: .milliseconds(800))
                try await waitUntilStill()
            }
            try await waitUntilStill(30)
            let start = try renderedImageData()
            // Rows of 32 and 8 between them: the fourth one before the second, and back.
            try await dragAndDrop(from: 136, to: 44, x: 280)
            let moved = try renderedImageData()
            #expect(moved != start)
            try await dragAndDrop(from: 56, to: 150, x: 20)
            #expect(try renderedImageData() == start)
        }
    }
}
