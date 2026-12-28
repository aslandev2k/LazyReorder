import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// - Parameter area: of the root, whose y axis runs down.
private func expectSame(_ ours: CGImage, area: CGRect, root: CALayer) throws {
    let width = Int(area.width) * 2, height = Int(area.height) * 2
    let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    ))
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: 2, y: -2)
    context.translateBy(x: -area.minX, y: -area.minY)
    root.render(in: context)
    let a = NSBitmapImageRep(cgImage: ours), b = NSBitmapImageRep(cgImage: try #require(context.makeImage()))
    #expect(a.pixelsWide == width && a.pixelsHigh == height)
    var different = 0, colors: Set<Int> = []
    for y in 0..<height { for x in stride(from: y % 2, to: width, by: 2) {
        guard let p = a.colorAt(x: x, y: y), let q = b.colorAt(x: x, y: y) else { different += 1; continue }
        func levels(_ color: NSColor) -> [CGFloat] { [color.redComponent * color.alphaComponent, color.greenComponent * color.alphaComponent, color.blueComponent * color.alphaComponent, color.alphaComponent] }
        if zip(levels(p), levels(q)).contains(where: { abs($0 - $1) > 0.02 }) { different += 1 }
        colors.insert(levels(q).reduce(0) { $0 * 10 + Int($1 * 9) })
    } }
    #expect(different == 0, "of \(width * height / 2) pixels")
    #expect(colors.count > 1, "there is something to see")
}

struct LayerPictureTests {
    private func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: CGColor?) -> CALayer {
        let layer = CALayer()
        layer.frame = CGRect(x: x, y: y, width: width, height: height)
        layer.backgroundColor = color
        return layer
    }

    private let red = CGColor(red: 1, green: 0, blue: 0, alpha: 1), blue = CGColor(red: 0, green: 0, blue: 1, alpha: 1), gray = CGColor(gray: 0.5, alpha: 1)

    /// Everything a layer can do that drawing it apart from the others could get wrong.
    @Test(arguments: ["plain", "opacity", "blend", "mask", "round", "clip", "clip turned", "copies", "turned", "shadow", "hidden", "shape"])
    func looksTheSameAsAllAtOnce(kind: String) throws {
        let root = box(0, 0, 100, 100, nil), holder = box(10, 10, 80, 80, nil), one = box(0, 0, 60, 60, red), two = box(30, 30, 60, 60, blue)
        root.addSublayer(holder)
        holder.addSublayer(one)
        holder.addSublayer(two)
        switch kind {
        case "opacity": two.opacity = 0.5; holder.opacity = 0.7
        case "blend": two.backgroundColor = gray; two.compositingFilter = "multiplyBlendMode"
        case "mask": holder.mask = box(20, 20, 30, 30, red)
        case "round": holder.cornerRadius = 30; holder.masksToBounds = true
        case "clip": holder.masksToBounds = true; two.frame.size = CGSize(width: 200, height: 200)
        case "clip turned": holder.masksToBounds = true; holder.setAffineTransform(CGAffineTransform(rotationAngle: 0.3)); two.frame.size = CGSize(width: 200, height: 200)
        case "copies":
            let copies = CAReplicatorLayer()
            copies.frame = CGRect(x: 0, y: 60, width: 80, height: 20)
            copies.instanceCount = 3
            copies.instanceTransform = CATransform3DMakeTranslation(20, 0, 0)
            copies.addSublayer(box(0, 0, 8, 8, red))
            holder.addSublayer(copies)
        case "turned": two.setAffineTransform(CGAffineTransform(rotationAngle: 0.4))
        case "shadow": two.shadowOpacity = 0.8; two.shadowRadius = 6; one.isHidden = true
        case "hidden": two.isHidden = true
        case "shape":
            let line = CAShapeLayer()
            line.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: 50, height: 50), transform: nil)
            line.strokeColor = blue
            line.fillColor = nil
            line.lineWidth = 8
            line.position = CGPoint(x: 20, y: 20)
            holder.addSublayer(line)
        default: break
        }
        for area in [CGRect(x: 0, y: 0, width: 100, height: 100), CGRect(x: 30, y: 45, width: 50, height: 30)] {
            try expectSame(try #require(LayerPicture.render(area, in: root, isFlipped: true, scale: 2, colorSpace: nil)), area: area, root: root)
        }
    }

    /// As on screen. `render(in:)` alone does not look at the height of a layer.
    @Test func theHigherLayerIsOnTop() throws {
        let root = box(0, 0, 20, 20, nil), high = box(0, 0, 20, 20, red)
        high.zPosition = 2
        root.addSublayer(high)
        root.addSublayer(box(0, 0, 20, 20, blue))
        let image = try #require(LayerPicture.render(root.bounds, in: root, isFlipped: true, scale: 1, colorSpace: nil))
        let color = try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 10, y: 10))
        #expect(color.redComponent > 0.9)
    }

    @Test func aLayerThatShowsSomethingIsNoHolder() {
        #expect(LayerPicture.onlyHoldsSublayers(box(0, 0, 10, 10, nil)))
        #expect(!LayerPicture.onlyHoldsSublayers(box(0, 0, 10, 10, red)) && !LayerPicture.onlyHoldsSublayers(CAShapeLayer()) && !LayerPicture.onlyHoldsSublayers(CAGradientLayer()))
    }
}

/// Real lists in a window that is never shown. Item 5 stands at 236 to 275: a heading of 36, then rows of 40.
@Suite(.serialized) struct HiddenWindowListTests {
    private let pointInItem5 = CGPoint(x: 40, y: 250)

    @Test func buildsOnlyRowsNearTheVisibleArea() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        #expect((9...14).contains(list.state.rowRecords.count))
        for y in stride(from: 0.0, through: 40_000, by: 400) { list.scroll(to: y) }
        list.waitUntilStill()
        #expect((9...14).contains(list.state.rowRecords.count))
        // The frames are those of the rows on screen.
        #expect(list.state.rowRecords.values.allSatisfy { ($0.row?.frame.maxY ?? -999) > -60 && ($0.row?.frame.minY ?? 999) < 460 })
        #expect(list.state.rowRecords.values.first?.row?.viewport == CGRect(origin: .zero, size: HiddenWindowList.size))
    }

    /// While held: the picture at the pointer, the row dimmed in its place, the line above the picture, all others as before.
    @Test func whileHeldNothingMoves() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        let before = list.state.rowRecords.compactMapValues(\.row?.frame)
        #expect(list.pixelRows(of: .red) == 236...275)
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 255))
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 100))
        list.waitUntilStill()
        #expect(list.state.rowRecords.compactMapValues(\.row?.frame) == before)
        #expect(list.model.groups == ListModel.twentyGroupsOf500().groups && list.model.moves.isEmpty)
        // Taken 14 below its top: it is at 86 to 125. The line at 116 is seen through it.
        let column = list.colors(inPixelColumn: 200)
        #expect(column[87] == .red && column[124] == .red && column[126] != .red && column[84] != .red)
        #expect(column[115] == .green && column[116] == .green && column.count { $0 == .green } == 2)
        // Its own row at 40 % over nothing.
        let own = list.renderedImage().colorAt(x: 290, y: 255)
        #expect(abs((own?.alphaComponent ?? 0) - 0.4) < 0.03)
    }

    /// The picture after one turn, 20 times: nothing of the drag is left, and the item is in its new place. 20 drops
    /// of two inputs, and no fewer: a picture is never judged by one drop, and each starts from what the last one left.
    @Test func theFirstPictureAfterADropIsRight() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        for number in 0..<20 {
            let from = number % 2 == 0 ? 5 : 2, to = number % 2 == 0 ? 2 : 5
            let start = CGPoint(x: 40, y: 36 + CGFloat(from) * 40 + 14)
            // Into the upper half when moving up, the lower half when moving down.
            let end = CGPoint(x: 40, y: 36 + CGFloat(to) * 40 + (to < from ? 10 : 30))
            list.hold(from: start, at: end)
            list.waitUntilStill(2)
            #expect(list.colors(inPixelColumn: 200).contains(.green) && list.colors(inPixelColumn: 290).contains(.dimmedRed), "drawn before drop \(number)")
            list.drop(end)
            list.turn()
            let column = list.colors(inPixelColumn: 290), top = 36 + to * 40
            #expect(column.count { $0 == .red } == 40 && column[top] == .red && column[top + 39] == .red, "drop \(number)")
            #expect(!list.colors(inPixelColumn: 200).contains(.green) && !column.contains(.dimmedRed))
            #expect(list.model.moves.count == number + 1)
        }
    }

    /// The app animates its move, or its list. Neither makes a dropped item slide.
    @Test(arguments: [true, false], [false, true]) func anAnimationOfTheAppDoesNotSlideTheDrop(isOurs: Bool, isOtherGroup: Bool) throws {
        // To another group: item 1 has one of its own then, so that the way is the same.
        let list = HiddenWindowList(isOtherGroup ? ListModel([ItemGroup(id: 0, items: [Item(id: 0)]), ItemGroup(id: 1, items: [1, 2, 3].map { Item(id: $0) }), ItemGroup(id: 2, items: [Item(id: 5)])]) : .twentyGroupsOf500())
        defer { list.close() }
        // Item 5 stands at 268 there, and goes to 112, before item 1. In one group it goes from 236 to 76.
        let five = isOtherGroup ? CGPoint(x: 40, y: 282) : pointInItem5, top = isOtherGroup ? 112 : 76
        list.model.onMove = { model, move in _ = withAnimation(.linear(duration: 2)) { move.apply(to: &model.groups, items: \.items) } }
        if isOurs {
            list.hold(from: five, at: CGPoint(x: 40, y: top + 4))
            list.waitUntilStill(2)
            list.drop(CGPoint(x: 40, y: top + 4))
        } else {
            // The control: with no drag the same change does slide, so this test can see it.
            list.model.onMove(list.model, try #require(MoveEnd(itemID: 5, groupID: isOtherGroup ? 1 : 0, nextItemID: 1).move(in: list.model.groups, items: \.items)))
        }
        // Turns, not a wait for the list to stand: a row that slides would be there at the end.
        list.turn()
        list.turn()
        #expect((list.pixelRows(of: .red) == top...top + 39) == isOurs)
        #expect(!isOurs || list.model.moves.map(\.destination.groupID) == [isOtherGroup ? 1 : 0])
        #expect(list.pixelRows(of: .green) == nil, "the line is gone, not on its way out")
        // Later changes are the app's own again.
        list.waitUntilStill()
        #expect(!list.state.areAnimationsDisabled)
    }

    @Test func aDropEvaluatesNoRowAgain() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.model.rowEvaluationCount = 0
        list.state.rowEvaluationCount = 0
        list.hold(from: pointInItem5, at: pointInItem5)
        list.waitUntilStill()
        #expect(list.state.rowEvaluationCount == 1, "the held row's wrapper, to dim it")
        for y in 0..<50 { list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 250 - CGFloat(y) * 4)); list.waitUntilStill(1) }
        #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 1)
        list.drop(CGPoint(x: 40, y: 60))
        list.waitUntilStill()
        #expect(list.model.moves.count == 1 && list.model.rowEvaluationCount <= 1 && list.state.rowEvaluationCount == 2)
    }

    @Test(arguments: [false, true]) func theScrollPlaceAndTheRowsOwnStateStay(isOtherGroup: Bool) throws {
        // To another group: item 9 at the end of the first one, item 5 before it, and then the heading.
        let groups = [[0, 1, 2, 3, 4, 5], Array(6..<200)].enumerated().map { ItemGroup(id: $0, items: $1.map { Item(id: $0) }) }
        let list = HiddenWindowList(isOtherGroup ? ListModel(groups) : .twentyGroupsOf500())
        defer { list.close() }
        list.scroll(to: 120)
        list.waitUntilStill()
        // How wide the black mark is, which each row keeps in its own state.
        func mark(_ top: Int) -> Int {
            let picture = list.renderedImage()
            return (0..<60).count { (picture.colorAt(x: $0, y: top + 20)?.redComponent ?? 1) < 0.2 && (picture.colorAt(x: $0, y: top + 20)?.alphaComponent ?? 0) > 0.8 }
        }
        let before = mark(116)
        #expect(before > 0)
        list.hold(from: CGPoint(x: 40, y: 130), at: CGPoint(x: 40, y: 270))
        list.drop(CGPoint(x: 40, y: 270))
        list.waitUntilStill()
        let top = isOtherGroup ? 232 : 236
        #expect(list.pixelRows(of: .red) == top...top + 39)
        #expect(mark(top) == before && list.model.moves.map(\.destination.groupID) == [isOtherGroup ? 1 : 0])
        #expect(list.scrollView?.contentView.bounds.minY == 120)
    }

    @Test(arguments: [0.0, 12]) func theLineIsBetweenRowsOfAnyHeight(spacing: CGFloat) throws {
        let heights: [CGFloat] = [28, 160, 30, 60, 90, 44, 700]
        let list = HiddenWindowList(.twentyGroupsOf500 { heights[$0 % heights.count] }, spacing: spacing)
        defer { list.close() }
        let rows = list.state.rowRecords.values.compactMap(\.row).sorted { $0.frame.minY < $1.frame.minY }
        #expect(rows.count >= 4)
        for row in rows where row.frame.midY > 0 && row.frame.maxY < 400 {
            for (y, edge) in [(row.frame.midY - 3, row.frame.minY - spacing / 2), (row.frame.midY + 3, row.frame.maxY + spacing / 2)] {
                list.hold(from: CGPoint(x: 40, y: rows[0].frame.midY), at: CGPoint(x: 40, y: y))
                let line = try #require(list.state.line)
                // Before the first row there is no gap to be in the middle of.
                let isFirst = row.id == 0 && y < row.frame.midY
                #expect(abs(line.midY - (isFirst ? row.frame.minY : edge)) < 0.6, "row \(row.id) at \(y)")
            }
        }
        list.drop(.zero)
    }

    @Test func aHeightThatChangesWhileHeldMovesTheLine() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 110))
        #expect(list.state.line?.midY == 116)
        list.model.groups[0].items[0].height = 80
        list.wait("row 1 has gone down with the higher one above it") { list.state.rowRecords[1]?.row?.frame.minY == 116 }
        // Row 1 stands at 116 to 155 now, row 0 at 36 to 115: the pointer is over its lower half.
        #expect(list.state.line?.midY == 116 && list.state.heldItemID == 5)
        list.drop(CGPoint(x: 40, y: 110))
        #expect(list.model.moves.first?.destination.nextItemID == 1)
    }

    @Test func aRefusedMoveLeavesTheItemWhereItWas() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.model.onMove = { _, _ in }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.waitUntilStill(2)
        #expect(list.pixelRows(of: .dimmedRed) == 236...275, "dimmed before the drop")
        list.drop(CGPoint(x: 40, y: 80))
        list.turn()
        #expect(list.pixelRows(of: .red) == 236...275 && list.pixelRows(of: .dimmedRed) == nil && list.model.moves.count == 1)
    }

    @Test func aDeletedItemLeavesNothingBehind() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.waitUntilStill(2)
        #expect(list.state.heldItemID == 5 && list.state.line != nil && list.pixelRows(of: .red) != nil && list.pixelRows(of: .green) != nil)
        list.model.groups[0].items.removeAll { $0.id == 5 }
        list.waitUntilStill()
        #expect(list.state.heldItemID == nil && list.state.heldPicture == nil && list.state.line == nil)
        #expect(list.pixelRows(of: .red) == nil && list.pixelRows(of: .green) == nil)
    }

    @Test func aRowThatIsTakenDownIsStillHeld() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
        list.waitUntilStill(2)
        #expect(list.pixelRows(of: .dimmedRed) != nil, "dimmed before it is scrolled away")
        list.scroll(to: 2_000)
        list.waitUntilStill()
        #expect(list.state.rowRecords[5] == nil && list.state.heldItemID == 5 && list.pixelRows(of: .red) != nil)
        list.drop(CGPoint(x: 40, y: 200))
        list.waitUntilStill()
        #expect(list.model.moves.count == 1 && list.model.groups[0].items[5].id != 5)
        // Scrolled back, nothing is dimmed.
        list.scroll(to: 0)
        list.waitUntilStill()
        #expect(list.pixelRows(of: .dimmedRed) == nil)
    }

    /// SwiftUI tells nobody that a whole group is gone, the ids do. The release must leave nothing behind and change nothing.
    @Test func aGroupDeletedWhileItsItemIsHeldDoesNoHarm() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
        list.waitUntilStill(2)
        #expect(list.state.heldItemID == 5 && list.pixelRows(of: .red) != nil && list.pixelRows(of: .dimmedRed) != nil)
        list.model.groups.removeFirst()
        list.waitUntilStill()
        let groups = list.model.groups
        list.drop(CGPoint(x: 40, y: 200))
        list.waitUntilStill()
        #expect(list.model.groups == groups && list.model.moves.isEmpty)
        #expect(list.state.heldItemID == nil && list.pixelRows(of: .red) == nil && list.pixelRows(of: .green) == nil && list.pixelRows(of: .dimmedRed) == nil)
        // The next drag, in the group that is first now, works.
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        #expect(list.model.moves.last?.itemID == 505 && list.model.groups[0].items[1].id == 505)
    }

    @Test func anItemDeletedOutOfSightIsLetGo() async throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
        list.scroll(to: 2_000)
        list.waitUntilStill()
        #expect(list.state.heldItemID == 5)
        list.model.groups[0].items.removeAll { $0.id == 5 }
        list.waitUntilStill()
        try await list.waitForDelayedWork("the deleted item is let go") { list.state.heldItemID == nil }
        #expect(list.state.heldItemID == nil && list.state.heldPicture == nil && list.state.line == nil)
    }

    /// Scrolled far away, over other groups: the item is still there, and so is what is known of its group.
    @Test func anItemIsHeldAcrossOtherGroups() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
        for y in stride(from: 0.0, through: 64_000, by: 400) { list.scroll(to: y) }
        list.waitUntilStill()
        #expect(list.state.heldItemID == 5)
        list.drop(CGPoint(x: 40, y: 200))
        #expect(list.model.moves.first.map { $0.itemID == 5 && $0.destination.groupID == 3 } == true)
    }

    /// Scrolled away and back to exactly where it was, a row is known again.
    @Test func aRowThatComesBackCanBeDragged() {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        // Three times, each from what the drag before it left: a row that was away, came back and was dragged.
        for _ in 0..<3 {
            list.scroll(to: 2_000)
            list.waitUntilStill()
            list.scroll(to: 0)
            list.waitUntilStill()
            #expect(list.state.rowRecords.values.allSatisfy { $0.row != nil })
            list.hold(from: pointInItem5, at: pointInItem5)
            #expect(list.state.heldItemID == 5)
            list.drop(pointInItem5)
        }
    }

    /// The row of the held item may be made ready just outside the view when the button goes up.
    @Test func aRowNearTheViewIsNotLeftDimmed() {
        for near in stride(from: 270.0, through: 480, by: 30) {
            let list = HiddenWindowList(.twentyGroupsOf500())
            defer { list.close() }
            list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 200))
            list.waitUntilStill(2)
            #expect(list.pixelRows(of: .dimmedRed) != nil, "dimmed at first, from \(near)")
            list.scroll(to: 2_000)
            list.waitUntilStill()
            list.scroll(to: near)
            list.drop(.init(x: -1, y: -1))
            list.waitUntilStill()
            list.scroll(to: 0)
            list.waitUntilStill()
            #expect(list.pixelRows(of: .dimmedRed) == nil && list.pixelRows(of: .red) == 236...275, "from \(near)")
        }
    }

    @Test func theFocusStaysInTheDroppedRow() async throws {
        let focusLock = try await KeyboardFocusLock.acquire()
        defer { focusLock.release() }
        let model = ListModel.twentyGroupsOf500()
        model.groups[0].items[5].hasField = true
        let list = HiddenWindowList(model)
        defer { list.close() }
        func firstTextField(in view: NSView) -> NSTextField? { (view as? NSTextField) ?? view.subviews.lazy.compactMap(firstTextField).first }
        let before = try #require(firstTextField(in: list.view))
        #expect(list.window.makeFirstResponder(before))
        func focused() -> NSView? { (list.window.firstResponder as? NSTextView)?.delegate as? NSView }
        #expect(focused() === before)
        list.hold(from: pointInItem5, at: CGPoint(x: 200, y: 80))
        list.waitUntilStill(2)
        list.drop(CGPoint(x: 200, y: 80))
        list.waitUntilStill()
        #expect(list.pixelRows(of: .red) == 76...115 && focused() === before)
    }

    /// The same in another group. A row that the app chooses with `if` or `switch`, as many are, gets a new field there
    /// when nothing is told of the row itself (macOS 27.3). One that is not chosen keeps it all the same.
    @Test(arguments: [false, true]) func theFocusStaysInARowThatGoesToAnotherGroup(isChosen: Bool) async throws {
        let focusLock = try await KeyboardFocusLock.acquire()
        defer { focusLock.release() }
        let model = ListModel([[0, 1, 2], [3, 4]].enumerated().map { ItemGroup(id: $0, items: $1.map { Item(id: $0, hasField: $0 == 1) }) }), state = DragState<Int, Int>()
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: HiddenWindowList.size), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let view = NSHostingView(rootView: ChoiceList(model: model, state: state, isChosen: isChosen))
        view.sizingOptions = []
        window.contentView = view
        defer { window.contentView = nil }
        func waitUntilStill() {
            turnUntil("the rows are there", stillTurns: 10, snapshot: { DragSnapshot(state) }, condition: { !state.rowRecords.isEmpty }) { view.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }
        }
        waitUntilStill()
        func textFields(in view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(textFields) }
        let field = try #require(textFields(in: view).first)
        #expect(window.makeFirstResponder(field))
        // Over the upper half of Item 4.
        let point = CGPoint(x: 200, y: 240)
        for _ in 0..<2 { state.drag(from: CGPoint(x: 40, y: 90), to: point, takesPicture: true) }
        waitUntilStill()
        state.drop(at: point) { $0.apply(to: &model.groups, items: \.items) }
        waitUntilStill()
        #expect(model.groups.map { $0.items.map(\.id) } == [[0, 2], [3, 1, 4]])
        #expect((window.firstResponder as? NSTextView)?.delegate === field)
        // It is the one that is seen in the row, from 192 to 231.
        #expect(view.convert(field.bounds, from: field).midY == 212 && !field.isHiddenOrHasHiddenAncestor)
    }

    // MARK: The picture

    /// Rows wider than the list must not shift what is drawn above it.
    @Test func aWideRowDoesNotShiftThePicture() {
        let model = ListModel([ItemGroup(id: 0, items: (0..<8).map { Item(id: $0, width: 500) })])
        let list = HiddenWindowList(model)
        defer { list.close() }
        list.hold(from: CGPoint(x: 100, y: 250), at: CGPoint(x: 160, y: 100))
        list.waitUntilStill(2)
        let picture = list.renderedImage(), y = 95
        // Taken from its left edge that is seen, 60 to the right.
        #expect(list.colors(inPixelColumn: 56, of: picture)[y] != .red && list.colors(inPixelColumn: 64, of: picture)[y] == .red && list.colors(inPixelColumn: 290, of: picture)[y] == .red)
        #expect(list.colors(inPixelColumn: 5, of: picture)[116] == .green && list.colors(inPixelColumn: 295, of: picture)[116] == .green)
        list.drop(.zero)
    }

    @Test func thePictureIsWhatWasSeen() throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.hold(from: pointInItem5, at: pointInItem5)
        let held = try #require(list.state.heldPicture), image = try #require(list.state.overlay?.shownPicture)
        let picture = NSBitmapImageRep(cgImage: image), scale = image.width / 300
        #expect(scale >= 1 && image.height == 40 * scale && held.size == CGSize(width: 300, height: 40) && held.grabPoint == CGPoint(x: 40, y: 14))
        // Taken before the row was dimmed: full red, and its own mark.
        #expect(picture.colorAt(x: 200 * scale, y: 20 * scale)?.alphaComponent == 1)
        #expect((picture.colorAt(x: 200 * scale, y: 20 * scale)?.redComponent ?? 0) > 0.9)
        list.drop(pointInItem5)
    }

    /// Real rows: the same pixels as when Core Animation draws the whole window.
    @Test(arguments: [CGRect(x: 0, y: 236, width: 300, height: 40), CGRect(x: 0, y: 110, width: 300, height: 100), CGRect(x: 10, y: 200, width: 120, height: 70)])
    func leavingOutWhatLiesElsewhereChangesNothing(area: CGRect) throws {
        // The third area goes down to the red row, which starts at 256. Above it are two white rows and a bar as wide as a
        // number that all tests count up together: that alone was sometimes too narrow to be in the area, with one color left.
        let list = HiddenWindowList(ListModel.twentyGroupsOf500 { [40, 40, 60, 40, 40][$0 % 5] })
        defer { list.close() }
        let root = try #require(list.view.layer), ours = try #require(LayerPicture.render(area, in: root, isFlipped: true, scale: 2, colorSpace: nil))
        try expectSame(ours, area: area, root: root)
        let stages = try #require(list.state.overlay?.renderPicture(of: area))
        #expect(stages.width >= Int(area.width) && stages.width * Int(area.height) == stages.height * Int(area.width))
    }

    /// Rows as in an app, with text, a symbol and controls, that look different upside down and mirrored.
    /// AppKit's own picture of the window is right about them.
    @Test(arguments: [Inside.contentView, .plainView, .viewWithLayer], [false, true]) func thePictureIsTheRowTheRightWayUp(inside: Inside, isMaterial: Bool) throws {
        let state = DragState<Int, Int>(), items = (0..<40).map { Item(id: $0) }
        let host = NSHostingView(rootView: ScrollView {
            LazyVStack(spacing: 0) {
                LazyReorderForEach(items, in: 0) { item in
                    HStack {
                        Image(systemName: "arrow.up.left")
                        Text("Row \(item.id) FL")
                        Spacer()
                        Toggle("", isOn: .constant(true)).labelsHidden()
                    }
                    .foregroundStyle(.black).padding(.horizontal, 8).frame(height: 40)
                    .background(isMaterial ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Color(red: 1, green: 0.9, blue: 0.6)))
                    .environment(\.colorScheme, .light)
                }
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: [0], showsDropPulse: false, move: { _ in }, preview: nil, state: state)))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 340, height: 440), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil }
        if inside == .contentView { window.contentView = host } else {
            let content = NSView(frame: CGRect(x: 0, y: 0, width: 340, height: 440))
            content.wantsLayer = inside == .viewWithLayer
            window.contentView = content
            host.frame = CGRect(x: 20, y: 15, width: 300, height: 400)
            content.addSubview(host)
        }
        turnUntil("row 3 is placed", stillTurns: 20, snapshot: { DragSnapshot(state) }, condition: { state.rowRecords[3]?.row != nil && state.overlay != nil }) {
            host.layoutSubtreeIfNeeded()
            CFRunLoopRunInMode(.defaultMode, 0.003, false)
        }

        let row = try #require(state.rowRecords[3]?.row?.frame), stage = try #require(state.overlay)
        let ours = NSBitmapImageRep(cgImage: try #require(stage.renderPicture(of: row)))
        let rowArea = host.convert(row, from: stage), theirs = try #require(host.bitmapImageRepForCachingDisplay(in: rowArea))
        host.cacheDisplay(in: rowArea, to: theirs)
        #expect(ours.pixelsWide == theirs.pixelsWide && ours.pixelsHigh == theirs.pixelsHigh)
        var different = 0, dark = 0
        // Left of the toggle: that one is drawn by the system in its own way.
        for y in 0..<ours.pixelsHigh { for x in 0..<ours.pixelsWide * 3 / 4 {
            guard let a = ours.colorAt(x: x, y: y), let b = theirs.colorAt(x: x, y: y) else { different += 1; continue }
            if abs(a.redComponent - b.redComponent) + abs(a.greenComponent - b.greenComponent) + abs(a.blueComponent - b.blueComponent) > 0.15 { different += 1 }
            if b.redComponent < 0.5 { dark += 1 }
        } }
        #expect(dark > 50, "the text and the symbol are there")
        #expect(different * 20 < dark, "\(different) pixels differ, \(dark) are text")
    }

    enum Inside { case contentView, plainView, viewWithLayer }

    @Test func thePictureNeverAnimates() throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        // Layers animate only in a window that is shown: here beside every screen.
        list.window.styleMask = [.borderless]
        list.window.setFrameOrigin(CGPoint(x: -20_000, y: -20_000))
        list.window.orderFrontRegardless()
        defer { list.window.orderOut(nil) }
        #expect(list.window.screen == nil)
        list.waitUntilStill()
        list.state.drag(from: CGPoint(x: 150, y: 250), to: CGPoint(x: 150, y: 90), takesPicture: true)
        let layer = try #require(list.state.overlay?.shownPictureLayer)
        // The control: a layer of no view that is moved there does get an animation.
        let plain = CALayer()
        layer.superlayer?.addSublayer(plain)
        defer { plain.removeFromSuperlayer() }
        CATransaction.flush()
        plain.position = CGPoint(x: 90, y: 90)
        #expect(plain.animationKeys() != nil, "this window animates no layer, so the next line says nothing")
        list.state.drag(from: CGPoint(x: 150, y: 250), to: CGPoint(x: 150, y: 210.3), takesPicture: true)
        #expect(layer.animationKeys() == nil)
        // On whole pixels: a picture in between is blurred.
        let y = layer.frame.minY * list.window.backingScaleFactor
        #expect(abs(y - y.rounded()) < 0.001)
    }

    /// The system's own drawing puts the background of a text field down twice, the screen once.
    @Test func aTextFieldIsDrawnOnce() throws {
        let model = ListModel.twentyGroupsOf500()
        model.groups[0].items[2].hasField = true
        let list = HiddenWindowList(model)
        defer { list.close() }
        func fill(_ layer: CALayer) -> CGColor? { layer.backgroundColor ?? (layer.sublayers ?? []).lazy.compactMap(fill).first }
        func firstTextField(in view: NSView) -> NSView? { view is NSTextField ? view : view.subviews.lazy.compactMap(firstTextField).first }
        let shown = try #require(firstTextField(in: list.view)), root = try #require(list.view.layer)
        let own = try #require(shown.layer), space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let color = try #require(own.sublayers?.lazy.compactMap(fill).first)
        let area = shown.convert(shown.bounds, to: list.view)
        let image = try #require(LayerPicture.render(area, in: root, isFlipped: true, scale: 2, colorSpace: nil))
        let picture = NSBitmapImageRep(cgImage: image)
        // Right of the text. The row behind it is white.
        let seen = try #require(picture.colorAt(x: picture.pixelsWide - 20, y: picture.pixelsHigh / 2))
        let parts = try #require(color.converted(to: space, intent: .defaultIntent, options: nil)?.components)
        #expect(abs(seen.redComponent - (parts[0] * color.alpha + 1 - color.alpha)) < 0.02)
    }

    @Test func aRowThatIsHalfOutsideGivesItsSeenPart() throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        list.scroll(to: 256)
        list.waitUntilStill()
        list.hold(from: CGPoint(x: 40, y: 10), at: CGPoint(x: 40, y: 20))
        let held = try #require(list.state.heldPicture)
        #expect(list.state.heldItemID == 5 && held.size.height == 20 && held.grabPoint.y == 10)
        list.drop(.zero)
    }

    @Test func thePictureIsAtThePointerFromRightToLeftToo() {
        let list = HiddenWindowList(.twentyGroupsOf500(), direction: .rightToLeft)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 60, y: 100))
        list.waitUntilStill(2)
        let picture = list.renderedImage()
        // 20 to the right of where it was taken: the first 20 points are free.
        #expect(list.colors(inPixelColumn: 10, of: picture)[100] != .red && list.colors(inPixelColumn: 25, of: picture)[100] == .red)
        #expect(list.colors(inPixelColumn: 10, of: picture)[116] == .green)
        list.drop(.zero)
    }

    @Test func theAppsOwnPictureIsHeldAtTheSamePartOfIt() {
        let list = HiddenWindowList(.twentyGroupsOf500(), preview: { item in Color(red: 1, green: 0, blue: 0).frame(width: CGFloat(item.id) * 12, height: 20) })
        defer { list.close() }
        // The middle of the row, so the middle of the picture: 60 by 20.
        list.hold(from: CGPoint(x: 150, y: 256), at: CGPoint(x: 150, y: 100), takesPicture: false)
        list.waitUntilStill(2)
        let picture = list.renderedImage()
        #expect(list.colors(inPixelColumn: 150, of: picture).prefix(200).firstIndex(of: .red) == 90)
        #expect(list.colors(inPixelColumn: 122, of: picture)[95] == .red && list.colors(inPixelColumn: 118, of: picture)[95] != .red && list.colors(inPixelColumn: 182, of: picture)[95] != .red)
        list.drop(.zero)
    }

    // MARK: The pulse

    private func pulses(_ list: HiddenWindowList) -> Int { list.state.overlay?.startedPulses.count ?? -1 }

    @Test func thePulseStartsAFrameAfterTheDrop() async throws {
        let list = HiddenWindowList(.twentyGroupsOf500(), showsDropPulse: true)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        #expect(pulses(list) == 0 && list.model.moves.count == 1, "the new order does not wait for it")
        // The next drag can start with the next event.
        list.turn()
        list.hold(from: CGPoint(x: 40, y: 90), at: CGPoint(x: 40, y: 95))
        #expect(list.state.heldItemID == 5)
        // It waits twice for the main thread, which other tests may keep busy.
        try await list.waitForDelayedWork("the pulse is shown") { pulses(list) > 0 }
        #expect(pulses(list) == 1)
        list.drop(.zero)
    }

    /// The pulse as it was just started. Looked at before it is drawn: a window that is not shown throws its
    /// animations away.
    private func withStartedPulse(around row: CGRect, in area: CGRect? = CGRect(x: 0, y: 20, width: 300, height: 300), since release: CFTimeInterval = CACurrentMediaTime(),
                      _ check: (_ stage: DragOverlayView, _ clip: CALayer, _ band: CALayer, _ pulse: CAAnimationGroup) throws -> Void) throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        let stage = try #require(list.state.overlay)
        CATransaction.begin()
        defer { CATransaction.commit() }
        stage.startPulse(around: row, in: area, since: release)
        let clip = try #require(stage.layer?.sublayers?.first), band = try #require(clip.sublayers?.first)
        #expect(stage.layer?.sublayers?.count == 1 && clip.sublayers?.count == 1 && band.sublayers == nil, "one band and nothing else")
        try check(stage, clip, band, try #require(band.animation(forKey: "pulse") as? CAAnimationGroup))
    }

    /// What a value of the band is at first and at the end.
    private func ends<Value>(_ key: String, of pulse: CAAnimationGroup, as type: Value.Type = CGFloat.self) throws -> (first: Value, last: Value) {
        let one = try #require(pulse.animations?.lazy.compactMap { $0 as? CABasicAnimation }.first { $0.keyPath == key }, "\(key)")
        // Each for as long as the group, and as fast.
        #expect(one.beginTime == 0 && (one.duration == 0 || one.duration == pulse.duration) && one.timingFunction == nil)
        return (try #require(one.fromValue as? Value), try #require(one.toValue as? Value))
    }

    @Test func thePulseTakesNoClickAndLeavesNothing() throws {
        try withStartedPulse(around: CGRect(x: 10, y: 76, width: 280, height: 40)) { stage, _, band, pulse in
            #expect(stage.hitTest(CGPoint(x: 40, y: 80)) == nil && stage.hitTest(CGPoint(x: 40, y: 70)) == nil)
            // Not seen by itself when the animation is gone.
            #expect(band.opacity == 0 && pulse.isRemovedOnCompletion && pulse.fillMode == .removed)
        }
    }

    /// A band outside of the row's border, 2 points wide and in the end 12, that fades away.
    @Test(arguments: [CGRect(x: 10, y: 76, width: 280, height: 40), CGRect(x: 0, y: -100, width: 300, height: 900), CGRect(x: 40, y: 80, width: 100, height: 4)])
    func thePulseGrowsFromTheBorderOfTheRow(row: CGRect) throws {
        try withStartedPulse(around: row) { stage, clip, band, pulse in
            /// Where the band's outer edge is in the container with these bounds.
            @MainActor func outerFrame(_ bounds: CGRect) -> CGRect {
                band.bounds = bounds
                return stage.convertFromLayer(clip.convert(band.convert(band.bounds, to: clip), to: stage.layer))
            }
            let bounds = try ends("bounds", of: pulse, as: CGRect.self), width = try ends("borderWidth", of: pulse), corner = try ends("cornerRadius", of: pulse), opacity = try ends("opacity", of: pulse, as: Double.self)
            #expect(outerFrame(bounds.first) == row.insetBy(dx: -2, dy: -2) && outerFrame(bounds.last) == row.insetBy(dx: -12, dy: -12))
            #expect(width == (2, 12) && opacity == (0.75, 0))
            // 6 at the row, as far as there is room for it.
            let own = min(6, row.height / 2)
            #expect(corner == (own + 2, own + 12))
            // Its inner edge is the row's border at every moment: all of it grows by the same, and as fast.
            for part in stride(from: 0.0, through: 1, by: 0.1) {
                func now(_ ends: (first: CGFloat, last: CGFloat)) -> CGFloat { ends.first + (ends.last - ends.first) * part }
                let outer = CGRect(x: 0, y: 0, width: now((bounds.first.width, bounds.last.width)), height: now((bounds.first.height, bounds.last.height)))
                let inner = outerFrame(outer).insetBy(dx: now(width), dy: now(width))
                #expect(abs(inner.minX - row.minX) < 0.001 && abs(inner.minY - row.minY) < 0.001 && abs(inner.maxX - row.maxX) < 0.001 && abs(inner.maxY - row.maxY) < 0.001, "\(part): \(inner)")
                #expect(abs(now(corner) - now(width) - own) < 0.001)
            }
        }
    }

    /// Drawn: at no moment is anything of it over the row, but for the row's four corners: the band's are round.
    @Test(arguments: [0.0, 0.3, 0.9]) func onlyTheRoundCornersOfThePulseTouchTheRow(part: CGFloat) throws {
        let row = CGRect(x: 30, y: 80, width: 240, height: 40)
        try withStartedPulse(around: row, in: CGRect(x: 0, y: 0, width: 300, height: 300)) { _, clip, band, pulse in
            let bounds = try ends("bounds", of: pulse, as: CGRect.self), width = try ends("borderWidth", of: pulse), corner = try ends("cornerRadius", of: pulse)
            band.bounds.size = CGSize(width: bounds.first.width + (bounds.last.width - bounds.first.width) * part, height: bounds.first.height + (bounds.last.height - bounds.first.height) * part)
            band.borderWidth = width.first + (width.last - width.first) * part
            band.cornerRadius = corner.first + (corner.last - corner.first) * part
            band.opacity = 1
            // The container's points, with 12 more on the left.
            let drawn = try #require(CGContext(data: nil, width: 324, height: 300, bitsPerComponent: 8, bytesPerRow: 324 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            clip.render(in: drawn)
            let pixels = try #require(drawn.data).bindMemory(to: UInt8.self, capacity: 324 * 300 * 4)
            /// From the top or from the bottom, it is as high above the row as below it.
            func isPainted(_ x: Int, _ y: Int) -> Bool { pixels[(y * 324 + x + 12) * 4 + 3] > 0 }
            var over = 0, corners = 0, around = 0
            let isFlipped = !isPainted(150, 79)
            for y in 0..<300 { for x in 0..<300 where isPainted(x, isFlipped ? 299 - y : y) {
                if !row.contains(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)) { around += 1 }
                else if min(x - 30, 269 - x) < 6, min(y - 80, 119 - y) < 6 { corners += 1 } else { over += 1 }
            } }
            #expect(over == 0 && corners <= 4 * 14 && around >= 2 * 2 * (240 + 40) - 16, "over the row \(over), at its corners \(corners), around it \(around)")
        }
    }

    /// Beside a row as wide as the list there is room for it only past the list. Above and below the list cuts it off.
    @Test func thePulseIsCutOffAtTheTopAndBottomOfTheList() throws {
        try withStartedPulse(around: CGRect(x: 0, y: 300, width: 300, height: 40)) { stage, clip, _, _ in
            #expect(clip.masksToBounds && stage.convertFromLayer(clip.frame) == CGRect(x: -12, y: 20, width: 324, height: 300))
        }
        // A list that does not scroll: all of the container.
        try withStartedPulse(around: CGRect(x: 0, y: 300, width: 300, height: 40), in: nil) { _, clip, _, _ in
            #expect(clip.frame == CGRect(x: -12, y: 0, width: 324, height: 400))
        }
    }

    /// It is started some time after the release: seen from the border on, but over in time also when that was late.
    @Test(arguments: [0.0, 0.03, 0.14, 0.3]) func thePulseBeginsWhenItIsStarted(late: Double) throws {
        #expect(DragOverlayView.pulseDuration == 0.55 && DragOverlayView.pulseLimit == 0.7)
        let before = CACurrentMediaTime(), release = before - late
        try withStartedPulse(around: CGRect(x: 0, y: 76, width: 300, height: 40), since: release) { _, clip, _, pulse in
            let begin = clip.convertTime(pulse.beginTime, to: nil), after = CACurrentMediaTime()
            #expect(pulse.duration == 0.55 && pulse.timingFunction == CAMediaTimingFunction(name: .easeOut))
            #expect(begin + pulse.duration <= release + 0.7 + 0.0001)
            let latest = release + 0.15
            #expect(begin >= min(before, latest) - 0.0001 && begin <= min(after, latest) + 0.0001, "\(begin - release) s after the release")
        }
    }

    /// As the lists have it, light or dark, at the time of the drop.
    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua]) func thePulseIsInTheAccentColorOfItsView(name: NSAppearance.Name) throws {
        let appearance = try #require(NSAppearance(named: name)), list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        let stage = try #require(list.state.overlay)
        var asked: NSAppearance.Name?, wanted: CGColor?
        let color = NSColor(name: nil) { asked = $0.name; return .controlAccentColor }
        appearance.performAsCurrentDrawingAppearance { wanted = NSColor.controlAccentColor.cgColor }
        stage.appearance = appearance
        CATransaction.begin()
        defer { CATransaction.commit() }
        #expect(stage.color(color) == wanted && asked == name)
        stage.startPulse(around: CGRect(x: 0, y: 76, width: 300, height: 40), in: nil)
        #expect(stage.layer?.sublayers?.first?.sublayers?.first?.borderColor == wanted)
    }

    /// The time counts from the release, whatever the app does in its move.
    @Test func aSlowMoveDoesNotMakeThePulseEndLater() async throws {
        let model = ListModel.twentyGroupsOf500()
        var moved = 0.0
        model.onMove = { model, move in
            moved = CACurrentMediaTime()
            // Not a wait: a move that takes this long is what is tried.
            Thread.sleep(forTimeInterval: 0.05)
            move.apply(to: &model.groups, items: \.items)
        }
        let list = HiddenWindowList(model, showsDropPulse: true)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        let before = CACurrentMediaTime()
        list.drop(CGPoint(x: 40, y: 80))
        #expect(CACurrentMediaTime() - moved >= 0.05)
        let pulse = try #require(try await startedPulse(list))
        #expect(pulse.release >= before && pulse.release <= moved, "\(pulse.release - before) s after it")
    }

    /// Lets the main thread draw as after a drop, until the pulse was started.
    private func startedPulse(_ list: HiddenWindowList) async throws -> (row: CGRect, area: CGRect, release: CFTimeInterval)? {
        list.turn()
        try await list.waitForDelayedWork("the pulse of the drop is shown") { pulses(list) > 0 }
        #expect(pulses(list) == 1)
        return list.state.overlay?.startedPulses.first
    }

    /// Held at its left or right end, high or low in the row: the pulse is always around the row in its new place.
    @Test(arguments: [CGPoint(x: 3, y: 238), CGPoint(x: 150, y: 256), CGPoint(x: 297, y: 274)]) func thePulseIsAroundTheRowWhereverItWasHeld(start: CGPoint) async throws {
        for (y, top) in [(80.0, 76.0), (110, 116)] {
            let list = HiddenWindowList(.twentyGroupsOf500(), showsDropPulse: true)
            defer { list.close() }
            list.hold(from: start, at: CGPoint(x: start.x, y: y))
            list.drop(CGPoint(x: start.x, y: y))
            let pulse = try #require(try await startedPulse(list))
            #expect(pulse.row == CGRect(x: 0, y: top, width: 300, height: 40) && pulse.area == CGRect(origin: .zero, size: HiddenWindowList.size))
        }
    }

    /// The app shows the item taller from the drop on.
    @Test func thePulseIsAroundTheRowAsHighAsItIsNow() async throws {
        let model = ListModel.twentyGroupsOf500()
        model.onMove = { model, move in
            var groups = model.groups
            move.apply(to: &groups, items: \.items)
            for item in groups[0].items.indices where groups[0].items[item].id == 5 { groups[0].items[item].height = 120 }
            model.groups = groups
        }
        let list = HiddenWindowList(model, showsDropPulse: true)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        #expect(try await startedPulse(list)?.row == CGRect(x: 0, y: 76, width: 300, height: 120))
    }

    /// The list goes back a little for a drop at its lower edge, and the pulse is where the row stands after that.
    @Test func thePulseOfADropAtAnEdgeIsWhereTheRowIsSeen() async throws {
        var back = 0
        for frames in stride(from: 100, through: 150, by: 10) {
            let list = HiddenWindowList(ListModel([ItemGroup(id: 0, items: (0..<60).map { Item(id: $0) })]), showsDropPulse: true)
            defer { list.close() }
            let atLowerEdge = CGPoint(x: 40, y: 397)
            func scrollOffset() -> CGFloat { list.scrollView?.contentView.bounds.minY ?? -1 }
            list.hold(from: pointInItem5, at: atLowerEdge)
            let edges = try #require(list.state.overlay).edgeScroller
            for _ in 0..<frames where edges.isRunning { edges.step(seconds: 1 / 120); list.turn() }
            #expect(list.state.rowRecords[5] == nil && scrollOffset() > 280)
            list.hold(from: pointInItem5, at: atLowerEdge)
            list.drop(atLowerEdge)
            // As SwiftUI has it, before the list goes back.
            list.view.layoutSubtreeIfNeeded()
            let before = scrollOffset()
            let pulse = try #require(try await startedPulse(list)), seen = try #require(list.pixelRows(of: .red))
            if scrollOffset() > before + 1 { back += 1 }
            #expect(pulse.row.height == 40 && pulse.row == list.state.rowRecords[5]?.row?.frame)
            // Of a place that is cut in two by the edge only a part is seen. The pulse is around all of it.
            #expect(abs(pulse.row.minY - CGFloat(seen.lowerBound)) <= 1 && abs(min(pulse.row.maxY, 400) - CGFloat(seen.upperBound + 1)) <= 1, "\(pulse.row), drawn at \(seen)")
        }
        #expect(back > 0, "the list went back for some of them")
    }

    /// The next drop, of another item, does show one. It is put off after that of the first, which would be there by then.
    private func expectOnlyThePulseOfTheNextDrop(_ list: HiddenWindowList) async throws {
        list.turn()
        list.waitUntilStill()
        // Item 1 from 76 to 115, before item 3.
        list.hold(from: CGPoint(x: 40, y: 90), at: CGPoint(x: 40, y: 160))
        list.drop(CGPoint(x: 40, y: 160))
        let pulse = try #require(try await startedPulse(list))
        #expect(pulse.row == list.state.rowRecords[1]?.row?.frame && list.model.moves.map(\.itemID) == [5, 1])
    }

    @Test func noPulseWhenTheAppDeletesTheItem() async throws {
        let model = ListModel.twentyGroupsOf500()
        model.onMove = { model, move in
            if move.itemID == 5 { model.groups[0].items.remove(at: 5) } else { move.apply(to: &model.groups, items: \.items) }
        }
        let list = HiddenWindowList(model, showsDropPulse: true)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        #expect(!list.model.groups[0].items.contains { $0.id == 5 })
        try await expectOnlyThePulseOfTheNextDrop(list)
    }

    /// Sooner than the first one is over, or even than it has started.
    @Test(arguments: [false, true]) func twoDropsShowTwoPulses(isAtOnce: Bool) async throws {
        let list = HiddenWindowList(.twentyGroupsOf500(), showsDropPulse: true)
        defer { list.close() }
        // 5 before 1, then 8 before 6.
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        if isAtOnce { list.turn() } else { _ = try await startedPulse(list) }
        #expect(pulses(list) == (isAtOnce ? 0 : 1))
        let from = try #require(list.state.rowRecords[8]?.row?.frame), to = try #require(list.state.rowRecords[6]?.row?.frame)
        list.hold(from: CGPoint(x: 40, y: from.midY), at: CGPoint(x: 40, y: to.minY + 4))
        list.drop(CGPoint(x: 40, y: to.minY + 4))
        list.turn()
        try await list.waitForDelayedWork("both pulses are shown") { pulses(list) >= 2 }
        // In any order: both may be due by the time the main thread is free.
        let rows = (list.state.overlay?.startedPulses.map(\.row) ?? []).sorted { $0.minY < $1.minY }
        #expect(rows == [CGRect(x: 0, y: 76, width: 300, height: 40), to], "\(rows)")
        #expect(list.state.rowRecords[5]?.row?.frame == rows.first && list.state.rowRecords[8]?.row?.frame == rows.last)
        // The second one takes nothing of the first away.
        let stage = try #require(list.state.overlay)
        CATransaction.begin()
        defer { CATransaction.commit() }
        let before = stage.layer?.sublayers?.count ?? 0
        for row in rows { stage.startPulse(around: row, in: nil) }
        #expect((stage.layer?.sublayers?.count ?? 0) == before + 2)
    }

    /// A pulse around each of these items that runs until the end of `act`: held back from the window server, which
    /// throws away the animations of a window that is not shown.
    private func whilePulsing(_ items: [Int], in list: HiddenWindowList, _ act: () throws -> Void) throws {
        CATransaction.begin()
        defer { CATransaction.commit() }
        for item in items { list.state.startPulse(around: item, since: CACurrentMediaTime()) }
        #expect(list.state.pulses.count == items.count && layers(list) == items.count)
        try act()
    }

    private func layers(_ list: HiddenWindowList) -> Int { list.state.overlay?.layer?.sublayers?.count ?? 0 }

    /// Where the middle of an item's pulse is in the container, and the part of it that it is cut off at.
    private func pulse(of item: Int, in list: HiddenWindowList) throws -> (middle: CGPoint, clip: CGRect) {
        let stage = try #require(list.state.overlay), clip = try #require(list.state.pulses[item]?.band.clipLayer), band = try #require(clip.sublayers?.first)
        #expect(band.animation(forKey: "pulse") != nil)
        return (stage.convertFromLayer(CGRect(origin: clip.convert(band.position, to: stage.layer), size: .zero)).origin, stage.convertFromLayer(clip.frame))
    }

    private func isAroundItsRow(_ item: Int, in list: HiddenWindowList) throws -> Bool {
        let row = try #require(list.state.rowRecords[item]?.row?.frame), pulse = try pulse(of: item, in: list)
        return abs(pulse.middle.x - row.midX) < 0.01 && abs(pulse.middle.y - row.midY) < 0.01 && pulse.clip == CGRect(x: -12, y: 0, width: 324, height: 400)
    }

    /// Each goes with its own row, and the list's part of the window stays what cuts them off.
    @Test func pulsesGoWithTheirRowsWhenTheListScrolls() throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        try whilePulsing([5, 7], in: list) { () throws -> Void in
            for y in [15, 30, 4] as [CGFloat] {
                list.scroll(to: y)
                for item in [5, 7] {
                    #expect(list.state.rowRecords[item]?.row?.frame.minY == 36 + 40 * CGFloat(item) - y)
                    #expect(try isAroundItsRow(item, in: list), "\(item) at \(y)")
                }
            }
            #expect(layers(list) == 2)
            // Out of sight.
            list.scroll(to: 4000)
            #expect(list.state.pulses.isEmpty && layers(list) == 0)
        }
    }

    /// From below the item to above it, so that it goes down by a row, also when that one was right below it.
    @Test(arguments: [6, 8]) func thePulseGoesWithItsRowWhenAnotherItemIsDroppedAbove(other: Int) throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        try whilePulsing([5], in: list) { () throws -> Void in
            list.hold(from: CGPoint(x: 40, y: 56 + 40 * CGFloat(other)), at: CGPoint(x: 40, y: 80))
            list.drop(CGPoint(x: 40, y: 80))
            list.waitUntilStill(2)
            #expect(list.model.moves == [MoveEnd(itemID: other, groupID: 0, nextItemID: 1)] && list.state.rowRecords[5]?.row?.frame.minY == 276)
            #expect(try isAroundItsRow(5, in: list) && layers(list) == 1)
        }
    }

    /// A row above that gets higher moves the item. The item's own height is another matter.
    @Test func thePulseEndsWhenItsRowGetsAnotherHeight() throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        try whilePulsing([5], in: list) { () throws -> Void in
            list.model.groups[0].items[2].height = 70
            list.waitUntilStill(2)
            #expect(try list.state.rowRecords[5]?.row?.frame.minY == 266 && isAroundItsRow(5, in: list))
            list.model.groups[0].items[5].height = 80
            list.waitUntilStill(2)
            #expect(list.state.rowRecords[5]?.row?.frame.height == 80 && list.state.pulses.isEmpty && layers(list) == 0)
        }
    }

    @Test func thePulseEndsWhenItsItemIsDeletedOrInAnotherGroup() throws {
        for isDeleted in [true, false] {
            let list = HiddenWindowList(ListModel([ItemGroup(id: 0, items: (0..<6).map { Item(id: $0) }), ItemGroup(id: 1, items: [Item(id: 6)])]))
            defer { list.close() }
            try whilePulsing([5, 3], in: list) {
                let item = list.model.groups[0].items.remove(at: 5)
                if !isDeleted { list.model.groups[1].items.append(item) }
                list.waitUntilStill(4)
                #expect(Set(list.state.pulses.keys) == [3] && layers(list) == 1, "deleted: \(isDeleted)")
            }
        }
    }

    /// Dropped again it is in another place, and only that one is shown.
    @Test func theItemsNextDropEndsItsPulse() throws {
        let list = HiddenWindowList(.twentyGroupsOf500(), showsDropPulse: true)
        defer { list.close() }
        try whilePulsing([5], in: list) { () throws -> Void in
            let first = list.state.pulses[5]?.band
            list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
            #expect(first?.clipLayer.superlayer != nil, "not yet: it may stay")
            list.drop(CGPoint(x: 40, y: 80))
            #expect(first?.clipLayer.superlayer == nil && list.state.pulses.isEmpty)
        }
    }

    /// Nothing is kept of it, whether it ran to its end or its window threw it away.
    @Test func nothingIsKeptOfAPulseThatIsOver() async throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        try whilePulsing([5, 7], in: list) {}
        try await list.waitForDelayedWork("the pulses that are over are let go") { list.state.pulses.isEmpty }
        #expect(list.state.pulses.isEmpty && layers(list) == 0)
    }

    @Test func thePulseInAnEmptyGroupIsAroundTheRow() async throws {
        let list = HiddenWindowList(ListModel([ItemGroup(id: 0, items: [Item(id: 5), Item(id: 1)]), ItemGroup(id: 1, items: []), ItemGroup(id: 2, items: [Item(id: 2)])]), showsDropPulse: true)
        defer { list.close() }
        // The headings are 36 high, the empty group from 152 on 32: the row is not as high as that was.
        list.hold(from: CGPoint(x: 40, y: 50), at: CGPoint(x: 40, y: 170))
        #expect(list.state.highlight?.minY == 152 && list.state.highlight?.height == 32)
        list.drop(CGPoint(x: 40, y: 170))
        let pulse = try #require(try await startedPulse(list))
        #expect(list.model.groups[1].items.map(\.id) == [5] && pulse.row == CGRect(x: 0, y: 112, width: 300, height: 40))
    }

    /// The app sorts its list by itself, and the item goes far out of sight.
    @Test func noPulseAroundARowThatIsNotSeen() async throws {
        let model = ListModel.twentyGroupsOf500()
        model.onMove = { model, move in
            guard move.itemID == 5 else { _ = move.apply(to: &model.groups, items: \.items); return }
            let item = model.groups[0].items.remove(at: 5)
            model.groups[0].items.append(item)
        }
        let list = HiddenWindowList(model, showsDropPulse: true)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        #expect(list.model.groups[0].items.last?.id == 5)
        try await expectOnlyThePulseOfTheNextDrop(list)
    }

    /// Something green in the stage stands for a pulse that still runs.
    @Test func thePulseIsNotInTheNextPicture() throws {
        let list = HiddenWindowList(.twentyGroupsOf500())
        defer { list.close() }
        let stage = try #require(list.state.overlay), green = CALayer()
        green.backgroundColor = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        green.frame = CGRect(x: 100, y: 240, width: 100, height: 10)
        stage.layer?.addSublayer(green)
        list.waitUntilStill()
        #expect(list.pixelRows(of: .green, x: 150) == 240...249, "it is seen, and counted from the top")
        list.hold(from: pointInItem5, at: pointInItem5)
        let picture = NSBitmapImageRep(cgImage: try #require(list.state.overlay?.shownPicture)), scale = picture.pixelsWide / 300
        #expect((picture.colorAt(x: 150 * scale, y: 8 * scale)?.redComponent ?? 0) > 0.9)
        #expect(!stage.isHidden)
        list.drop(.zero)
    }

    @Test(arguments: [(false, false), (true, true)]) func noPulseWhenTurnedOffOrWithReduceMotion(isOn: Bool, isMotionReduced: Bool) async throws {
        let list = HiddenWindowList(.twentyGroupsOf500(), showsDropPulse: isOn, isMotionReduced: isMotionReduced)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        list.turn()
        // The control: the same drop in a list with the pulse does show it. It is put off after that of the list above,
        // which would be there by then.
        let other = HiddenWindowList(.twentyGroupsOf500(), showsDropPulse: true)
        defer { other.close() }
        other.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        other.drop(CGPoint(x: 40, y: 80))
        _ = try await startedPulse(other)
        #expect(pulses(list) == 0 && list.model.moves.count == 1)
    }

    @Test func noPulseWithoutAMove() async throws {
        let list = HiddenWindowList(.twentyGroupsOf500(), showsDropPulse: true)
        defer { list.close() }
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 245))
        list.drop(CGPoint(x: 40, y: 245))
        list.turn()
        try await list.runDelayedWork()
        #expect(pulses(list) == 0 && list.model.moves.isEmpty)
        // The control: the next drop, which moves the item, does show it in the same list.
        list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        _ = try await startedPulse(list)
        #expect(list.model.moves.count == 1)
    }

    // MARK: Mouse events

    @Observable final class Switch { var isOff = false }

    /// The whole way from the mouse, in a window that lies beside every screen: one that never was in front gets no events.
    /// - Parameter isEndless: the list is turned off while the item is held, so no release is ever told.
    @Test(arguments: [false, true]) func aDragWithTheMouseLeavesNothingBehind(isEndless: Bool) async throws {
        struct Turned<Content: View>: View {
            let off: Switch
            let content: Content
            var body: some View { content.disabled(off.isOff) }
        }
        let state = DragState<Int, Int>(), off = Switch(), model = ListModel.twentyGroupsOf500()
        let list = TestList<EmptyView>(model: model, state: state, preview: nil)
        let host = NSHostingView(rootView: Turned(off: off, content: list))
        let window = NSWindow(contentRect: CGRect(x: -20000, y: -20000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        host.sizingOptions = []
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.orderOut(nil) }
        #expect(window.screen == nil)
        // An event tells of no end of its work, and after some nothing is to happen: these turns are its time.
        func waitUntilStill() async throws { try await sleepUntil(stillTurns: 5, snapshot: { DragSnapshot(state) }, turn: host.layoutSubtreeIfNeeded) }
        func mouse(_ type: NSEvent.EventType, _ y: CGFloat) async throws {
            let made = NSEvent.mouseEvent(
                with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
            )
            window.sendEvent(try #require(made))
            try await waitUntilStill()
        }
        try await waitUntilStill()
        for y in [250, 240, 200, 81] as [CGFloat] { try await mouse(y == 250 ? .leftMouseDown : .leftMouseDragged, y) }
        #expect(state.heldItemID == 5 && state.line != nil && state.overlay?.shownPictureLayer != nil)
        if isEndless {
            off.isOff = true
            try await waitUntilStill()
        } else {
            try await mouse(.leftMouseUp, 81)
        }
        #expect(state.heldItemID == nil && state.line == nil && state.heldPicture == nil && state.overlay?.shownPictureLayer == nil)
        #expect(model.moves.count == (isEndless ? 0 : 1))
        if isEndless {
            try await mouse(.leftMouseUp, 81)
            off.isOff = false
            try await waitUntilStill()
        }
        // The next drag holds again.
        for y in [90, 100, 200] as [CGFloat] { try await mouse(y == 90 ? .leftMouseDown : .leftMouseDragged, y) }
        #expect(state.heldItemID == (isEndless ? 1 : 5))
        try await mouse(.leftMouseUp, 200)
        #expect(state.heldItemID == nil && model.moves.count == (isEndless ? 1 : 2))
    }

    // MARK: Without a container

    @Test func rowsShowWithoutAContainer() {
        let model = ListModel([ItemGroup(id: 0, items: [Item(id: 5), Item(id: 6)])])
        let view = NSHostingView(rootView: LazyVStack(spacing: 0) { LazyReorderForEach(model.groups[0].items) { TestRow(item: $0, model: model) } })
        view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        view.layoutSubtreeIfNeeded()
        #expect(model.rowEvaluationCount >= 2)
    }
}

/// Rows that the app chooses, or the same ones as they are.
private struct ChoiceList: View {
    let model: ListModel
    let state: DragState<Int, Int>
    let isChosen: Bool

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    Color.white.frame(height: 36)
                    if isChosen {
                        LazyReorderForEach(group.items, in: group.id) { if $0.isLocked { Color.gray } else { TestRow(item: $0, model: model) } }
                    } else {
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    }
                }
            }
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { _ in }, preview: nil, state: state))
    }
}
