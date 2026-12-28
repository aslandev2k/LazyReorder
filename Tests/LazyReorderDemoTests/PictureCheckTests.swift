import AppKit
import SwiftUI
import Testing
@testable import LazyReorder
@testable import LazyReorderDemo

/// A held picture with the line over one of its ends. No window is needed for it.
struct PictureRuleTests {
    /// A picture of 40 held at 330, so it belongs at 310 to 349, as it is read with a line around `line`: the rows
    /// of pixels the line covers, also in part, are not the picture's.
    /// - Parameters:
    ///   - picture: the pixels that count as its own.
    ///   - pale: the ones that hold too little of it to count.
    private func isRight(_ picture: ClosedRange<Int>, pale: [Int] = [], line: CGFloat?, at pointer: CGFloat = 330) -> Bool {
        let covered = line.map { Int(($0 - 1).rounded(.down))..<Int(($0 + 1).rounded(.up)) }
        var parts: [PixelRange] = []
        for y in picture where covered?.contains(y) != true {
            if let last = parts.last, last.bottom == y - 1 { parts[parts.count - 1] = PixelRange(top: last.top, bottom: y) } else { parts.append(PixelRange(top: y, bottom: y)) }
        }
        var snapshot = DemoListWindow.WindowSnapshot(scrollOffset: 0, line: line, marked: parts, dimmed: [], builtRows: 0)
        snapshot.faint = pale.filter { covered?.contains($0) != true }.map { PixelRange(top: $0, bottom: $0) }
        return DemoListWindow.isPicture(snapshot, at: CGPoint(x: 40, y: pointer))
    }

    /// Everywhere a line can be, on the whole and half points around the picture and far from it.
    private static let lines: [CGFloat?] = [nil] + stride(from: 296.0, through: 364, by: 0.5).map { CGFloat($0) }

    /// On a half point the pixel at either end can be too pale to count.
    @Test(arguments: [
        (310...349, []), (311...349, [310]), (310...348, [349]), (311...350, [310]), (309...348, [349]), (311...349, [310, 350]), (310...348, [309, 349]),
        (309...349, []), (310...350, []),
    ] as [(ClosedRange<Int>, [Int])])
    func aPictureInItsPlaceIsRightWhereverTheLineIs(picture: ClosedRange<Int>, pale: [Int]) {
        let wrong = Self.lines.filter { !isRight(picture, pale: pale, line: $0) }
        #expect(wrong.isEmpty, "with the line at \(wrong)")
    }

    @Test(arguments: [-4, 4]) func aPictureFourPointsOffIsNotWithAnyLine(off: Int) {
        let passed = Self.lines.filter { isRight(310 + off...349 + off, line: $0) }
        #expect(passed.isEmpty, "with the line at \(passed)")
    }

    @Test(arguments: [314...349, 310...345] as [ClosedRange<Int>]) func anEndFourPointsShortIsNotWithAnyLine(picture: ClosedRange<Int>) {
        let passed = Self.lines.filter { isRight(picture, line: $0) }
        #expect(passed.isEmpty, "with the line at \(passed)")
    }

    /// At the top and at the bottom of the window only one end of the picture is its own.
    @Test func aPictureCutOffByTheWindowAndFourPointsOffIsNot() {
        // Held at 4 it belongs at 0 to 23, at 636 from 616 to 639.
        #expect(isRight(0...23, line: 21.5, at: 4) && !isRight(0...19, line: 21.5, at: 4))
        #expect(isRight(616...639, line: 618.5, at: 636) && !isRight(620...639, line: 618.5, at: 636))
    }

    /// Only the line hides points: without it there, an end that is a point short is found, and one that is two out.
    @Test func anEndIsRightToAPointWhereNoLineIs() {
        for picture in [311...349, 310...348, 308...349, 310...351] {
            #expect(!isRight(picture, line: nil) && !isRight(picture, line: 330), "\(picture)")
        }
        // Over the other end it says nothing about this one.
        #expect(!isRight(313...349, line: 349) && !isRight(310...346, line: 310))
        #expect(isRight(310...349, line: 349) && isRight(310...349, line: 310))
    }
}

extension MainThreadTests {
    /// What the library draws where the line lies over the held picture, in a window beside every screen.
    @Suite(.serialized) struct PictureCheckTests {
        /// The marked item, the second of a list of 60, is taken at 86 and held at 470. A row between them grows, so
        /// that the line, at an edge of the row under the pointer, comes to each of `lines`.
        /// - Parameter scrollOffset: how far the list is scrolled. The marked row is at 76 less this.
        private func hold(scrollOffset: CGFloat, lines: [CGFloat], lower: Bool = false, _ inspect: (CGFloat, DemoListWindow.WindowSnapshot, CGRect?) -> Void) async throws {
            let model = DemoModel(lists: DemoLists(firstList: DemoGroup.sample(items: 60, groups: 1, heights: .same), secondList: []), provider: .library, markedItem: 1, look: DemoLook(hasSecondList: false, hasPulse: false))
            model.showsScrollers = false
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20_000, y: -20_000), size: DemoListWindow.size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoListWindow.content(model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            #expect(window.screen == nil)
            let list = DemoListWindow(model: model, window: window, view: view)
            defer { list.close() }
            try await RunApp.wait("the rows are built", limit: 2) { view.layoutSubtreeIfNeeded(); return model.built.inList.now >= 16 }
            func mouse(_ type: NSEvent.EventType, _ y: CGFloat) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: 40, y: DemoListWindow.size.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
                view.layoutSubtreeIfNeeded()
            }
            let scrollView = try #require(list.scrollView)
            scrollView.contentView.scroll(to: CGPoint(x: 0, y: scrollOffset))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            view.layoutSubtreeIfNeeded()
            _ = try await list.snapshotAfterNextTurn()
            for (type, y) in [(.leftMouseDown, 86), (.leftMouseDragged, 200), (.leftMouseDragged, 400), (.leftMouseDragged, 470)] as [(NSEvent.EventType, CGFloat)] { try mouse(type, y) }
            _ = try await list.snapshot(heldAt: CGPoint(x: 40, y: 470))
            func find(_ view: NSView) -> DragOverlayView? { view as? DragOverlayView ?? view.subviews.lazy.compactMap(find).first }
            let dragOverlay = try #require(find(view))
            for line in lines {
                // The row under the pointer starts at 436 less the scroll offset, and ends 40 further down.
                #expect(model.setHeight(40 + line - (lower ? 476 : 436) + scrollOffset, of: 4))
                var now = try await list.snapshotAfterNextTurn()
                for _ in 0..<100 where now.line != line {
                    view.layoutSubtreeIfNeeded()
                    try await Task.sleep(for: .milliseconds(10))
                    now = try await list.snapshotAfterNextTurn()
                }
                #expect(now.line == line, "waited 1 s in vain for the line at \(line), at last \(now)")
                inspect(line, now, dragOverlay.shownPictureLayer?.frame)
            }
            try mouse(.leftMouseUp, -50)
        }

        private func words(_ snapshot: DemoListWindow.WindowSnapshot) -> [String] { snapshot.marked.filter { !snapshot.dimmed.contains($0) }.map { "\($0.top) to \($0.bottom)" } }

        /// The picture stays where it was taken, and only the points under the line are gone, also in part.
        @Test(arguments: [
            (false, [450.5, 451, 451.5, 452, 452.5, 453], [
                ["452 to 489"], ["452 to 489"], ["453 to 489"], ["450 to 450", "453 to 489"], ["450 to 450", "454 to 489"], ["450 to 451", "454 to 489"],
            ]),
            (true, [488.5, 489, 489.5, 490], [["450 to 486"], ["450 to 487"], ["450 to 487"], ["450 to 488"]]),
        ] as [(Bool, [CGFloat], [[String]])])
        func theLineAloneHidesPointsOfThePicture(lower: Bool, lines: [CGFloat], wanted: [[String]]) async throws {
            var seen: [[String]] = []
            try await hold(scrollOffset: 10, lines: lines, lower: lower) { line, snapshot, picture in
                seen.append(words(snapshot))
                #expect(snapshot.line == line && picture == CGRect(x: 0, y: 450, width: 400, height: 40), "\(line): \(snapshot.line as Any), \(picture as Any)")
                #expect(DemoListWindow.isPicture(snapshot, at: CGPoint(x: 40, y: 470)), "\(line): \(words(snapshot))")
            }
            #expect(seen == wanted)
        }

        /// A row on a half point, and the picture with it: its first pixel is too pale to count, and the line hides
        /// the three below.
        @Test func aPictureOnAHalfPointUnderTheLineIsInItsPlace() async throws {
            var count = 0
            try await hold(scrollOffset: 9.5, lines: [452.5]) { line, snapshot, picture in
                count += 1
                #expect(snapshot.line == line && picture == CGRect(x: 0, y: 450.5, width: 400, height: 40), "\(snapshot.line as Any), \(picture as Any)")
                #expect(words(snapshot) == ["454 to 489"] && snapshot.dimmed == [PixelRange(top: 67, bottom: 105)], "\(words(snapshot)), \(snapshot.dimmed)")
                #expect(snapshot.faint.contains { $0.top == 450 }, "\(snapshot.faint)")
                #expect(DemoListWindow.isPicture(snapshot, at: CGPoint(x: 40, y: 470)))
            }
            #expect(count == 1)
        }
    }
}
