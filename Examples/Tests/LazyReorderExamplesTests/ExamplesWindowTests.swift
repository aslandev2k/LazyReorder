import AppKit
import SwiftUI
import Testing
@testable import LazyReorderExamples

/// Stands for a page: it counts what was done on it, and undoes with Command-Z.
private struct CountingPage: View {
    let page: ExamplePage
    @State private var count = 0

    var body: some View {
        VStack {
            Button("Add on \(page.rawValue)") { count += 1 }
            Button("Take back on \(page.rawValue)") { count -= 1 }.keyboardShortcut("z", modifiers: .command)
            Text("\(page.rawValue) counts \(count)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct SchemeName: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(colorScheme == .dark ? "dark here" : "light here")
    }
}

extension HiddenWindowPageTests {
    struct ExamplesWindowTests {
        private func window(hasTitleBar: Bool = false) async throws -> HiddenPageWindow {
            try await HiddenPageWindow(ExamplesWindow { CountingPage(page: $0) }, hasTitleBar: hasTitleBar)
        }

        /// The row of the sidebar is selected as a click would: a click in a list waits for the next event in a loop of
        /// its own.
        private func open(_ page: ExamplePage, in window: HiddenPageWindow) async throws {
            func table(in view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first }
            let sidebar = try #require(table(in: window.host))
            let index = try #require(ExamplePage.allCases.firstIndex(of: page))
            sidebar.selectRowIndexes([index], byExtendingSelection: false)
            try await window.waitUntilStill()
        }

        @Test func theSidebarNamesTheFivePagesInTheirOrder() async throws {
            let window = try await window()
            defer { window.close() }
            let titles = ["Kanban board", "Sprint planning", "Support desk", "Form builder", "Trip planner"]
            let places = try titles.map { try window.frame(of: $0) }
            #expect(places.map(\.minY) == places.map(\.minY).sorted() && places.allSatisfy { $0.maxX < 300 })
            #expect(ExamplePage.allCases.map(\.title) == titles)
            // The thumbnails and the rows as they are, to look at.
            try await window.writePicture(named: "window")
        }

        @Test func aSidebarWithNothingSelectedStillShowsThePage() async throws {
            let window = try await window()
            defer { window.close() }
            try await open(.form, in: window)
            func table(in view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first }
            try #require(table(in: window.host)).deselectAll(nil)
            try await window.waitUntilStill()
            let isShown = window.isShown("form counts 0")
            #expect(isShown)
        }

        @Test func aPageKeepsWhatWasDoneOnItAndIsDeafWhileAnotherIsShown() async throws {
            let window = try await window()
            defer { window.close() }
            try await window.click("Add on kanban")
            try await window.click("Add on kanban")

            try await open(.sprint, in: window)
            let showsKanban = window.isShown("kanban counts")
            #expect(!showsKanban)
            try await window.click("Add on sprint")
            try await window.pressKey("z", modifiers: .command)
            try await window.waitUntil("Command-Z reached the shown page") { window.isShown("sprint counts 0") }

            try await open(.kanban, in: window)
            let isAsItWas = window.isShown("kanban counts 2")
            #expect(isAsItWas, "the page kept its state, and the Command-Z of the other one did not reach it")
        }

        @Test func aPageHasTheWindowUpToItsTopEdgeUnderTheTitleBar() async throws {
            let marker = Color.clear.frame(height: 20).accessibilityElement().accessibilityLabel("top of the page")
                .frame(maxHeight: .infinity, alignment: .top)
            // Without the sidebar's window a view starts below the title bar: there is something to reach up into.
            let plain = try await HiddenPageWindow(marker, hasTitleBar: true)
            defer { plain.close() }
            let plainTop = try plain.frame(of: "top of the page").minY
            #expect(plainTop > 0)

            let page = try await HiddenPageWindow(ExamplesWindow { _ in marker }, hasTitleBar: true)
            defer { page.close() }
            let top = try page.frame(of: "top of the page").minY
            #expect(top == 0)
        }

        @Test func theAppIsDarkAlsoOnAMacSetToLight() async throws {
            let plain = try await HiddenPageWindow(SchemeName(), appearance: .aqua)
            defer { plain.close() }
            try await plain.waitUntil("a view of its own follows the window") { plain.isShown("light here") }

            let window = try await HiddenPageWindow(ExamplesWindow { _ in SchemeName() }, appearance: .aqua)
            defer { window.close() }
            try await window.waitUntil("the app is dark") { window.isShown("dark here") }
        }

        /// Each page brings its own lists into the window, and those of the other pages lie under them.
        @Test func aDragWorksOnAPageOpenedLaterAndOnTheOneBeforeIt() async throws {
            let window = try await HiddenPageWindow(ExamplesWindow { _ in SampleBoard() })
            defer { window.close() }
            /// Whether card 1 is above card 2, in the same column as it.
            func isFirstAboveSecond() throws -> Bool {
                let first = try window.frame(of: "Card 1"), second = try window.frame(of: "Card 2")
                return first.minY < second.minY && abs(first.minX - second.minX) < 1
            }
            for page in [ExamplePage.sprint, .kanban] {
                try await open(page, in: window)
                #expect(try isFirstAboveSecond(), "as at the start")
                try await window.dragAndDrop("Card 1", to: try window.point(in: "Card 5", y: 0.25))
                #expect(try !isFirstAboveSecond(), "moved on \(page.rawValue)")
                let isSaid = window.isShown("Moved Card 1 to Done")
                #expect(isSaid)
            }
        }

        @Test func theWindowIsNoSmallerThan1100By720() {
            let smallest = NSHostingController(rootView: ExamplesWindow { CountingPage(page: $0) }).sizeThatFits(in: .zero)
            #expect(smallest.width >= 1_100 && smallest.height >= 720, "\(smallest)")
        }
    }
}
