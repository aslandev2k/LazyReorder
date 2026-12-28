import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What an app may put on a row to hear of a press.
enum RowGesture: Sendable {
    case tap, longPress, longPressWithoutEnd, drag, dragFromThePress, simultaneousDrag, buttonStyle
}

private struct NotingButtonStyle: ButtonStyle {
    let told: ToldNames

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed) { if $1 { told.names.append("pressed") } }
    }
}

private struct GestureRow: View {
    let gesture: RowGesture, told: ToldNames

    var body: some View {
        let row = Color.white.frame(height: 40), note = { told.names.append($0) } as (String) -> Void
        switch gesture {
        case .tap: row.onTapGesture { note("click") }
        case .longPress: row.onLongPressGesture { note("long press") } onPressingChanged: { if $0 { note("pressed") } }
        case .longPressWithoutEnd: row.onTapGesture { note("click") }.onLongPressGesture(minimumDuration: .infinity) {} onPressingChanged: { if $0 { note("pressed") } }
        case .drag: row.gesture(DragGesture().onEnded { _ in note("end") })
        case .dragFromThePress: row.gesture(DragGesture(minimumDistance: 0).onEnded { _ in note("end") })
        case .simultaneousDrag: row.simultaneousGesture(DragGesture(minimumDistance: 0).onEnded { _ in note("end") })
        case .buttonStyle: Button { note("click") } label: { row }.buttonStyle(NotingButtonStyle(told: told))
        }
    }
}

/// What an app lays over its rows.
enum Cover: Sendable { case paint, tap, drag }

@Observable private final class CoverSetting { var isShown = true }

private struct CoveredList<Row: View>: View {
    let state: DragState<Int, Int>, told: ToldNames
    var cover: Cover?, setting = CoverSetting()
    @ViewBuilder let row: (Int) -> Row

    var body: some View {
        ScrollView { LazyVStack(spacing: 0) { LazyReorderForEach((0..<30).map { Item(id: $0) }, in: 0) { row($0.id) } } }
            .overlay(alignment: .top) {
                if let cover, setting.isShown {
                    let view = Color.yellow.frame(height: 200)
                    switch cover {
                    case .paint: view
                    case .tap: view.onTapGesture {}
                    case .drag: view.gesture(DragGesture(minimumDistance: 0))
                    }
                }
            }
            .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in told.names.append("move") }, preview: nil, state: state))
    }
}

extension HiddenWindowListTests.ClickTests {
    private static let press = CGPoint(x: 200, y: 90)

    /// From Item 2 to the lower half of Item 6.
    private func dragAndDrop(in list: MouseDrivenWindow, waitingBeforehand wait: Duration = .zero) async throws -> Set<Int?> {
        var held: Set<Int?> = []
        try await list.send(.leftMouseDown, Self.press)
        // How long the hand rests is what is tried here.
        try await Task.sleep(for: wait)
        for y in [100, 140, 200, 270] as [CGFloat] {
            try await list.send(.leftMouseDragged, CGPoint(x: 200, y: y))
            held.insert(list.state.heldItemID)
        }
        try await list.send(.leftMouseUp, CGPoint(x: 200, y: 270))
        return held
    }

    /// README names them.
    @Test(arguments: [(.tap, true), (.longPress, true), (.longPressWithoutEnd, true), (.drag, false), (.dragFromThePress, false), (.simultaneousDrag, false), (.buttonStyle, false)] as [(RowGesture, Bool)])
    func aGestureOnARowLetsTheRowBeDraggedOrNot(gesture: RowGesture, canBeDragged: Bool) async throws {
        let told = ToldNames(), state = DragState<Int, Int>()
        let list = MouseDrivenWindow(state) { CoveredList(state: state, told: told) { _ in GestureRow(gesture: gesture, told: told) } }
        defer { list.close() }
        try await list.waitUntilStill()
        let held = try await dragAndDrop(in: list)
        if canBeDragged { try await list.wait("the app is told of a move") { told.names.contains("move") } }
        #expect(held.contains(2) == canBeDragged && told.names.contains("move") == canBeDragged, "\(held), \(told.names)")
    }

    /// A long press that has had its time is over, and the rest of that press with it. One that has no end never is.
    @Test(arguments: [(.longPress, false), (.longPressWithoutEnd, true)] as [(RowGesture, Bool)])
    func aRowWithALongPressIsDraggedAfterARestOnlyIfThePressNeverEnds(gesture: RowGesture, canBeDragged: Bool) async throws {
        let told = ToldNames(), state = DragState<Int, Int>()
        let list = MouseDrivenWindow(state) { CoveredList(state: state, told: told) { _ in GestureRow(gesture: gesture, told: told) } }
        defer { list.close() }
        try await list.waitUntilStill()
        // SwiftUI's own time is half a second.
        let held = try await dragAndDrop(in: list, waitingBeforehand: .milliseconds(800))
        if canBeDragged { try await list.wait("the app is told of a move") { told.names.contains("move") } }
        #expect(held.contains(2) == canBeDragged)
        #expect(told.names == (canBeDragged ? ["pressed", "move"] : ["pressed", "long press"]))
    }

    /// The row of the guide with a pressed look, white behind it: gray while it is pressed.
    @Test func thePressedRowOfTheReadmeIsClickedAndDragged() async throws {
        let told = ToldNames(), state = DragState<Int, Int>()
        let list = MouseDrivenWindow(state) {
            CoveredList(state: state, told: told) { Readme.More.PressedRow(item: Readme.More.Item(id: $0)) { told.names.append("click") } }.background(.white)
        }
        defer { list.close() }
        try await list.waitUntilStill()
        func brightness(at point: CGPoint) throws -> CGFloat {
            let picture = try #require(list.host.bitmapImageRepForCachingDisplay(in: list.host.bounds))
            list.host.cacheDisplay(in: list.host.bounds, to: picture)
            let scale = CGFloat(picture.pixelsWide) / 300
            return try #require(picture.colorAt(x: Int(point.x * scale), y: Int(point.y * scale))?.usingColorSpace(.deviceRGB)).redComponent
        }
        let row = try #require(state.rowRecords.first { $0.value.row?.frame.contains(Self.press) == true }), id = row.key
        #expect(try brightness(at: Self.press) > 0.98)
        try await list.send(.leftMouseDown, Self.press)
        try await list.wait("the row looks pressed") { (try? brightness(at: Self.press)) ?? 1 < 0.95 }
        try await list.send(.leftMouseUp, Self.press)
        try await list.wait("it is as before") { (try? brightness(at: Self.press)) ?? 0 > 0.98 }
        #expect(told.names == ["click"])

        try await list.send(.leftMouseDown, Self.press)
        for y in [100, 200, 300] as [CGFloat] { try await list.send(.leftMouseDragged, CGPoint(x: 200, y: y)) }
        #expect(state.heldItemID == id)
        // The picture has the look too.
        let held = NSBitmapImageRep(cgImage: try #require(state.overlay?.shownPicture))
        let color = try #require(held.colorAt(x: held.pixelsWide * 2 / 3, y: held.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
        #expect(color.alphaComponent == 1 && color.redComponent < 0.95, "\(color)")
        try await list.send(.leftMouseUp, CGPoint(x: 200, y: 300))
        try await list.wait("the app is told of a move") { told.names == ["click", "move"] }
        // This app leaves its data as they were, so the row that was held is still the one there.
        #expect(state.rowRecords[id]?.row?.frame.contains(Self.press) == true)
        try await list.wait("the row no longer looks pressed") { (try? brightness(at: Self.press)) ?? 0 > 0.98 }
    }

    /// A row is found by its place, also under a view of the app that lies over it: README says it.
    @Test(arguments: [(.paint, true), (.tap, true), (.drag, false)] as [(Cover, Bool)])
    func aRowUnderAViewIsDraggedUnlessThatViewTakesDrags(cover: Cover, canBeDragged: Bool) async throws {
        let told = ToldNames(), state = DragState<Int, Int>(), setting = CoverSetting()
        let list = MouseDrivenWindow(state) { CoveredList(state: state, told: told, cover: cover, setting: setting) { _ in Color.white.frame(height: 40) } }
        defer { list.close() }
        try await list.waitUntilStill()
        let held = try await dragAndDrop(in: list)
        #expect(held.contains(2) == canBeDragged, "\(held)")
        guard cover == .drag else { return }
        // One that goes away while it is pressed leaves the rest of that press to the list.
        try await list.send(.leftMouseDown, Self.press)
        setting.isShown = false
        try await list.waitUntilStill()
        for y in [100, 200] as [CGFloat] { try await list.send(.leftMouseDragged, CGPoint(x: 200, y: y)) }
        #expect(state.heldItemID == 2)
        try await list.send(.leftMouseUp, CGPoint(x: 200, y: 200))
    }
}
