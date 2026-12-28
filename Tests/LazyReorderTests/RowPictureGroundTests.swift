import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What an app paints behind rows that have no background.
private enum Ground: CaseIterable, Sendable { case nothing, behindRows, behindList, behindContainer }

/// Rows of 40 with a word at the left and nothing else.
private struct BareRows: View {
    let state: DragState<Int, Int>, ground: Ground
    private static let red = Color(red: 1, green: 0, blue: 0)

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                LazyReorderForEach((0..<10).map { Item(id: $0) }, in: 0) { _ in
                    Color.black.frame(width: 100, height: 20).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                }
            }
            .background(ground == .behindRows ? Self.red : .clear)
        }
        .background(ground == .behindList ? Self.red : .clear)
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil, state: state))
        .background(ground == .behindContainer ? Self.red : .clear)
    }
}

/// White rows of 40 with round corners on a red ground. In their picture the ground is in the corners.
private struct RoundRows: View {
    let state: DragState<Int, Int>, isClipped: Bool

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                LazyReorderForEach((0..<10).map { Item(id: $0) }, in: 0) { _ in Color.white.frame(height: 40).clipShape(.rect(cornerRadius: 12)) }
            }
        }
        .modifier(ReorderContainer<Item, Int, AnyView>(
            groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil,
            previewWithRowPicture: { _, rowPicture in isClipped ? AnyView(rowPicture.clipShape(.rect(cornerRadius: 12))) : AnyView(rowPicture) }, state: state
        ))
        .background(Color(red: 1, green: 0, blue: 0))
    }
}

extension HiddenWindowListTests.DecoratedPictureTests {
    /// A picture is what the window shows at the row, but for the color of the window itself: README says it.
    @Test(arguments: Ground.allCases, [false, true])
    fileprivate func theGroundBehindARowWithNoBackgroundIsInItsPicture(ground: Ground, isInAnotherView: Bool) throws {
        let state = DragState<Int, Int>(), host = NSHostingView(rootView: BareRows(state: state, ground: ground))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 400), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .green
        defer { window.contentView = nil }
        if isInAnotherView {
            window.contentView = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
            host.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
            window.contentView?.addSubview(host)
        } else {
            window.contentView = host
        }
        turnUntil("row 3 is placed", stillTurns: 20, snapshot: { DragSnapshot(state) }, condition: { state.rowRecords[3]?.row != nil && state.overlay != nil }) {
            host.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, 0.003, false)
        }
        // AppKit's own picture of the view, which is the library's second way to make one.
        let area = try #require(state.rowRecords[3]?.row?.frame), byAppKit = try #require(host.bitmapImageRepForCachingDisplay(in: area))
        host.cacheDisplay(in: area, to: byAppKit)
        for _ in 0..<2 { state.drag(from: CGPoint(x: 150, y: 140), to: CGPoint(x: 150, y: 150), takesPicture: true) }
        for picture in [NSBitmapImageRep(cgImage: try #require(state.overlay?.shownPicture)), byAppKit] {
            func color(_ part: Double) throws -> NSColor { try #require(picture.colorAt(x: Int(Double(picture.pixelsWide) * part), y: picture.pixelsHigh / 2)) }
            #expect(try color(0.1).alphaComponent == 1 && color(0.1).redComponent < 0.1, "the word")
            let beside = try color(0.8)
            if ground == .nothing { #expect(beside.alphaComponent == 0, "\(beside)") } else { #expect(beside.alphaComponent == 1 && beside.redComponent > 0.8 && beside.greenComponent < 0.4, "\(beside)") }
        }
        state.cancel()
    }

    @Test(arguments: [false, true]) func aShapeAroundThePictureTakesTheGroundOutOfItsCorners(isClipped: Bool) throws {
        let list = HiddenWindowList(ListModel([])) { RoundRows(state: $1, isClipped: isClipped) }
        defer { list.close() }
        // Item 3 from 120 to 160 is held at 60 to 100: its upper corners lie on the middle of item 1, which is white.
        for _ in 0..<2 { list.state.drag(from: CGPoint(x: 150, y: 140), to: CGPoint(x: 150, y: 80), takesPicture: true, appDrawsPreview: true) }
        list.waitUntilStill(3)
        let picture = list.renderedImage(), corner = try #require(picture.colorAt(x: 1, y: 61)), top = try #require(picture.colorAt(x: 150, y: 61))
        #expect(top.greenComponent > 0.9, "\(top)")
        #expect((corner.greenComponent > 0.9) == isClipped, "\(corner)")
        list.state.cancel()
    }
}
