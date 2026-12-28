import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What the views of an app were told, in order.
final class ToldNames { var names: [String] = [] }

/// A list in a window of 300 by 400 that lies beside every screen, with mouse events.
final class MouseDrivenWindow {
    let state: DragState<Int, Int>
    let host: NSView
    private let window: NSWindow

    init(_ state: DragState<Int, Int>, @ViewBuilder content: () -> some View) {
        self.state = state
        let host = NSHostingView(rootView: content())
        host.sizingOptions = []
        self.host = host
        window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        #expect(window.screen == nil)
    }

    func close() {
        window.contentView = nil
        window.orderOut(nil)
    }

    func waitUntilStill() async throws {
        try await sleepUntil(
            "the rows are there", stillTurns: 5, snapshot: { DragSnapshot(state) },
            condition: { state.overlay != nil && !state.rowRecords.isEmpty && state.rowRecords.values.allSatisfy { $0.row != nil } }, turn: host.layoutSubtreeIfNeeded
        )
    }

    /// A list tells nothing of a click that no view takes, so what is expected is waited for, and then a few turns more.
    func wait(_ what: Comment, until condition: () -> Bool) async throws {
        try await sleepUntil(what, snapshot: { DragSnapshot(state) }, condition: condition, turn: host.layoutSubtreeIfNeeded)
        try await waitUntilStill()
    }

    var scrollView: NSScrollView? {
        func first(in view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(first).first }
        return first(in: host)
    }

    func scroll(to y: CGFloat) async throws {
        let list = try #require(scrollView)
        list.contentView.scroll(to: CGPoint(x: 0, y: y))
        list.reflectScrolledClipView(list.contentView)
        try await waitUntilStill()
    }

    private func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
        try #require(NSEvent.mouseEvent(
            with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
        )).withItsButton()
    }

    func send(_ type: NSEvent.EventType, _ point: CGPoint) async throws {
        NSApplication.shared.sendEvent(try event(type, point))
        try await waitUntilStill()
    }

    func click(_ point: CGPoint) async throws {
        try await send(.leftMouseDown, point)
        try await send(.leftMouseUp, point)
    }

    /// The titles of the menu AppKit would open. To open it here would wait for a click.
    func menu(at point: CGPoint) throws -> [String]? {
        let event = try event(.rightMouseDown, point)
        var view = host.superview?.hitTest(event.locationInWindow)
        while let here = view {
            if let menu = here.menu(for: event) { return menu.items.map(\.title) }
            view = here.superview
        }
        return nil
    }

    /// Whether a press there would go to a text field.
    func isField(at point: CGPoint) -> Bool {
        var view = host.superview?.hitTest(CGPoint(x: point.x, y: 400 - point.y))
        while let here = view {
            if here is NSTextField { return true }
            view = here.superview
        }
        return false
    }

    /// The scroll view a turn of the wheel would reach. A window that is not on screen scrolls for no wheel.
    func scrollViewUnderTheWheel(at point: CGPoint) -> NSScrollView? {
        let hit = host.superview?.hitTest(CGPoint(x: point.x, y: 400 - point.y))
        return hit as? NSScrollView ?? hit?.enclosingScrollView
    }
}

/// Rows of 40, each with a text field from 60 to 80, a button from 100 to 160, a click of its own and a menu. The heading is 200 wide and 36 high, and
/// paints nothing between its title, up to 60, and its button, from 160 on.
private struct ClearHeadingList: View {
    let told: ToldNames, state: DragState<Int, Int>
    /// Above the heading. With it the heading scrolls with the list, and does not stay in view.
    var spaceAbove: CGFloat = 0
    var listTakesClicks = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: spaceAbove == 0 ? .sectionHeaders : []) {
                if spaceAbove > 0 { Color.clear.frame(height: spaceAbove) }
                Section {
                    LazyReorderForEach((0..<30).map { Item(id: $0) }, in: 0) { row($0.id) }
                } header: {
                    LazyReorderHeading(of: 0) { heading }
                }
            }
            .background { Color.white.onTapGesture { told.names.append("behind the rows") } }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in told.names.append("move") }, preview: nil, state: state))
        .gesture(TapGesture().onEnded { told.names.append("list") }, isEnabled: listTakesClicks)
    }

    private func row(_ id: Int) -> some View {
        HStack(spacing: 0) {
            TextField("", text: .constant("")).frame(width: 20).padding(.leading, 60).padding(.trailing, 20)
            Button { told.names.append("button of \(id)") } label: { Color.gray.frame(width: 60) }.buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .frame(height: 40)
        .contentShape(.rect)
        .onTapGesture { told.names.append("row \(id)") }
        .contextMenu { Button("Menu of \(id)") {} }
    }

    private var heading: some View {
        HStack(spacing: 0) {
            Color.blue.frame(width: 60).onTapGesture { told.names.append("title") }.contextMenu { Button("Menu of the title") {} }
            Spacer(minLength: 0)
            Button { told.names.append("button of the heading") } label: { Color.gray.frame(width: 40) }.buttonStyle(.plain)
        }
        .frame(width: 200, height: 36)
    }
}

extension HiddenWindowListTests.ClickTests {
    private struct Place { let name: String, point: CGPoint, told: [String], menu: [String]? }

    /// In a list scrolled by 200 item 4 stands at -4 to 36, under the heading, and item 5 right below it.
    @Test(arguments: [false, true]) func aClickOnAHeadingOverRowsReachesNoRow(listTakesClicks: Bool) async throws {
        let told = ToldNames(), state = DragState<Int, Int>()
        let list = MouseDrivenWindow(state) { ClearHeadingList(told: told, state: state, listTakesClicks: listTakesClicks) }
        defer { list.close() }
        try await list.waitUntilStill()
        try await list.scroll(to: 200)
        #expect(state.rowRecords[4]?.row?.frame.minY == -4, "item 4 lies under the heading")
        // What is around the list is told as it is by any part of a list with no row.
        let nobody = listTakesClicks ? ["list"] : []
        for place in [
            Place(name: "over a row", point: CGPoint(x: 90, y: 12), told: nobody, menu: nil),
            Place(name: "over the button of a row", point: CGPoint(x: 130, y: 12), told: nobody, menu: nil),
            Place(name: "the title", point: CGPoint(x: 30, y: 12), told: ["title"], menu: ["Menu of the title"]),
            Place(name: "the button of the heading", point: CGPoint(x: 180, y: 12), told: ["button of the heading"], menu: nil),
            Place(name: "beside the heading", point: CGPoint(x: 250, y: 12), told: ["row 4"], menu: ["Menu of 4"]),
            Place(name: "below it", point: CGPoint(x: 90, y: 60), told: ["row 5"], menu: ["Menu of 5"]),
            Place(name: "a button below it", point: CGPoint(x: 130, y: 60), told: ["button of 5"], menu: ["Menu of 5"]),
        ] {
            told.names = []
            try await list.click(place.point)
            if !place.told.isEmpty { try await list.wait("a click on \(place.name) is told") { !told.names.isEmpty } }
            #expect(told.names == place.told, "a click on \(place.name)")
            #expect(try list.menu(at: place.point) == place.menu, "a right click on \(place.name)")
            #expect(list.scrollView != nil && list.scrollViewUnderTheWheel(at: place.point) === list.scrollView, "the wheel on \(place.name)")
        }
    }

    /// Its own, since a field takes a press by itself and tells nobody.
    @Test func aFieldUnderAHeadingTakesNoPress() async throws {
        let state = DragState<Int, Int>()
        let list = MouseDrivenWindow(state) { ClearHeadingList(told: ToldNames(), state: state) }
        defer { list.close() }
        try await list.waitUntilStill()
        try await list.scroll(to: 210)
        // Item 5 has its middle at 10, and item 6 at 50, which is below the heading.
        #expect(list.isField(at: CGPoint(x: 70, y: 50)))
        #expect(!list.isField(at: CGPoint(x: 70, y: 10)))
    }

    /// No row lies under it, so what the app has behind the rows is still clicked through it.
    @Test func aHeadingInMidViewLetsClicksThrough() async throws {
        let told = ToldNames(), state = DragState<Int, Int>()
        let list = MouseDrivenWindow(state) { ClearHeadingList(told: told, state: state, spaceAbove: 100) }
        defer { list.close() }
        try await list.waitUntilStill()
        for (x, name) in [(80, "behind the rows"), (30, "title"), (180, "button of the heading")] as [(CGFloat, String)] {
            told.names = []
            try await list.click(CGPoint(x: x, y: 112))
            try await list.wait("\(name) is clicked") { !told.names.isEmpty }
            #expect(told.names == [name])
        }
    }
}
