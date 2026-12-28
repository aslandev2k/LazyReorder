import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What the app's own line was evaluated with.
private final class LineLog {
    var evaluated: [LazyReorderDropLineState<Int>] = []
}

/// Two lists side by side, 200 and 100 wide, one group in each, with a heading of 36 and rows of 40. The line of the app
/// is a green bar 6 high, so that it shows apart from the library's, which is 2 high.
private struct Lists: View {
    let model: ListModel, state: DragState<Int, Int>, log: LineLog
    var hasOwnLine = true
    /// A picture of the app that covers where the line is.
    var hasPreview = false
    /// The app animates every change around the container.
    var animates = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(model.groups) { group in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        Color.white.frame(height: 36)
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    }
                }
                .scrollIndicators(.never)
                .frame(width: group.id == 0 ? 200 : 100)
            }
        }
        .modifier(Container(model: model, state: state, log: log, hasOwnLine: hasOwnLine, hasPreview: hasPreview))
        .transaction { if animates { $0.animation = .linear(duration: 2) } }
        .tint(Color(red: 1, green: 0, blue: 1))
    }
}

private struct Container: ViewModifier {
    let model: ListModel, state: DragState<Int, Int>, log: LineLog
    let hasOwnLine: Bool, hasPreview: Bool

    func body(content: Content) -> some View {
        let preview: ((Item) -> Color)? = hasPreview ? { _ in Color.black } : nil
        if hasOwnLine {
            content.modifier(ReorderContainerWithDropLine(state: state, dropLine: line) { state in
                ReorderContainer<Item, Int, Color>(
                    groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: preview,
                    state: state, appDrawsLine: true
                )
            })
        } else {
            content.modifier(ReorderContainer<Item, Int, Color>(
                groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: preview, state: state
            ))
        }
    }

    private func line(_ line: LazyReorderDropLineState<Int>) -> some View {
        let _ = log.evaluated.append(line)
        return Rectangle().fill(Color(red: 0, green: 1, blue: 0)).frame(width: line.length, height: 6)
    }
}

/// As an app writes it, by the public form. The line of the app is a green bar at the start only, so that the library's,
/// which has the color of the tint, would show beside it.
private struct PublicList: View {
    let hasOwnLine: Bool
    private let items = (0..<8).map { Item(id: $0) }

    var body: some View {
        Group {
            if hasOwnLine {
                list.lazyReorderContainer(for: Item.self, in: [0], showsDropPulse: false, move: { _ in }, dropLine: { _ in Color(red: 0, green: 1, blue: 0).frame(width: 10, height: 6) })
            } else {
                list.lazyReorderContainer(for: Item.self, in: [0], showsDropPulse: false, move: { _ in })
            }
        }
        .tint(Color(red: 1, green: 0, blue: 1))
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                LazyReorderForEach(items, in: 0) { item in Text("Item \(item.id)").frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40).background(.white) }
            }
        }
        .scrollIndicators(.never)
    }
}

/// Item 0 of the first group is taken at its middle.
private let press = CGPoint(x: 40, y: 56)

extension HiddenWindowListTests {
    @Suite(.serialized) struct OwnDropLineTests {
        private func makeList(_ log: LineLog, _ configure: (inout Lists) -> Void = { _ in }) -> HiddenWindowList {
            let model = ListModel([ItemGroup(id: 0, items: (0..<20).map { Item(id: $0) }), ItemGroup(id: 1, items: (100..<120).map { Item(id: $0) })])
            return HiddenWindowList(model) { model, state in
                var lists = Lists(model: model, state: state, log: log)
                configure(&lists)
                return lists
            }
        }

        private func holdAndWait(_ point: CGPoint, in list: HiddenWindowList) {
            list.hold(from: press, at: point)
            list.waitUntilStill()
        }

        /// The rows of pixels that are green in a column, the line's. No row and no picture of one is green.
        private func green(_ x: Int, in list: HiddenWindowList) -> ClosedRange<Int>? { list.pixelRows(of: .green, x: x) }

        @Test func theAppsLineStandsWhereTheLibrarysDoes() throws {
            let log = LineLog(), list = makeList(log)
            defer { list.close() }
            // The upper half of row 5, at 236 to 276: the line is between rows 4 and 5.
            holdAndWait(CGPoint(x: 40, y: 246), in: list)
            let line = try #require(list.state.line)
            #expect(line.midY == 236 && green(100, in: list) == 233...238, "\(line) \(String(describing: green(100, in: list)))")
            // As wide as the row, and at its left edge.
            #expect(green(0, in: list) != nil && green(199, in: list) != nil && green(201, in: list) == nil)
            holdAndWait(CGPoint(x: -40, y: 100), in: list)
            #expect(green(100, in: list) == nil)
        }

        /// By the form an app calls, with mouse events: it draws one line, the app's, or the library's when the app has none.
        @Test(arguments: [true, false]) func thePublicFormDrawsOneLine(hasOwnLine: Bool) async throws {
            let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: PublicList(hasOwnLine: hasOwnLine))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            func renderedImage() throws -> NSBitmapImageRep {
                let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: picture)
                return picture
            }
            func waitUntilStill(_ turns: Int = 5) async throws { try await sleepUntil(stillTurns: turns, snapshot: { try? renderedImage().tiffRepresentation }, turn: view.layoutSubtreeIfNeeded) }
            func send(_ type: NSEvent.EventType, _ y: CGFloat) async throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                try await waitUntilStill()
            }
            try await waitUntilStill(30)
            // Item 0, to the upper half of row 5: the line is at 200.
            try await send(.leftMouseDown, 20)
            for y in [60, 210] as [CGFloat] { try await send(.leftMouseDragged, y) }
            let image = try renderedImage(), scale = image.pixelsHigh / 400
            func rows(x: Int, _ isColor: (NSColor) -> Bool) -> [Int] {
                (0..<400).filter { y in image.colorAt(x: x * scale, y: y * scale).map(isColor) == true }
            }
            let library = rows(x: 250) { $0.redComponent > 0.6 && $0.blueComponent > 0.6 && $0.greenComponent < 0.5 }
            let own = rows(x: 5) { $0.greenComponent > 0.6 && $0.redComponent < 0.5 && $0.blueComponent < 0.5 }
            #expect(hasOwnLine ? library.isEmpty && own.contains(200) : !library.isEmpty && own.isEmpty, "the library's \(library), the app's \(own)")
            try await send(.leftMouseUp, 210)
        }

        @Test func itNeverSlidesAndLiesAboveThePicture() throws {
            let log = LineLog(), list = makeList(log) { ($0.hasPreview, $0.animates) = (true, true) }
            defer { list.close() }
            // So the app's view is what is drawn at the pointer.
            list.hold(from: press, at: CGPoint(x: 40, y: 246), takesPicture: false)
            list.waitUntilStill()
            // The black picture of the app lies around the pointer, and so where the line is.
            #expect(list.renderedImage().colorAt(x: 40, y: 250)?.greenComponent ?? 1 < 0.1, "the picture is not under the pointer")
            #expect(green(40, in: list) == 233...238, "\(String(describing: green(40, in: list)))")
            for row in [8, 3, 6] {
                list.state.drag(from: press, to: CGPoint(x: 40, y: 36 + 40 * CGFloat(row) + 10), takesPicture: true)
                list.turn()
                let top = 36 + 40 * row
                #expect(green(100, in: list) == (top - 3)...(top + 2), "row \(row): \(String(describing: green(100, in: list)))")
            }
            list.drop(CGPoint(x: 40, y: 246))
            list.turn()
            #expect(green(100, in: list) == nil)
        }

        @Test func itIsToldItsLengthAndGroup() throws {
            let log = LineLog(), list = makeList(log)
            defer { list.close() }
            holdAndWait(CGPoint(x: 40, y: 246), in: list)
            #expect(log.evaluated.last.map { ($0.length == 200, $0.groupID == 0) } ?? (false, false) == (true, true), "\(log.evaluated)")
            holdAndWait(CGPoint(x: 240, y: 246), in: list)
            #expect(log.evaluated.last.map { ($0.length == 100, $0.groupID == 1) } ?? (false, false) == (true, true), "\(log.evaluated)")
            // Offered that length, and at the start of the row.
            #expect(green(201, in: list) != nil && green(299, in: list) != nil && green(199, in: list) == nil)
        }

        @Test func aLineThatOnlyMovesEvaluatesNothingOfTheApp() throws {
            let log = LineLog(), list = makeList(log)
            defer { list.close() }
            holdAndWait(CGPoint(x: 40, y: 246), in: list)
            #expect(!log.evaluated.isEmpty)
            log.evaluated = []
            for row in [6, 8, 2, 7] { holdAndWait(CGPoint(x: 40, y: 36 + 40 * CGFloat(row) + 10), in: list) }
            #expect(log.evaluated.isEmpty && green(100, in: list) == 313...318, "\(log.evaluated) \(String(describing: green(100, in: list)))")
            // Another length and group: once.
            holdAndWait(CGPoint(x: 240, y: 246), in: list)
            #expect(log.evaluated.count == 1, "\(log.evaluated)")
        }
    }
}
