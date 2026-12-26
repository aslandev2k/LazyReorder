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
            try expectSame(try #require(LayerPicture.take(of: area, in: root, isTopLow: true, scale: 2, space: nil)), area: area, root: root)
        }
    }

    /// As on screen. `render(in:)` alone does not look at the height of a layer.
    @Test func theHigherLayerIsOnTop() throws {
        let root = box(0, 0, 20, 20, nil), high = box(0, 0, 20, 20, red)
        high.zPosition = 2
        root.addSublayer(high)
        root.addSublayer(box(0, 0, 20, 20, blue))
        let image = try #require(LayerPicture.take(of: root.bounds, in: root, isTopLow: true, scale: 1, space: nil))
        let color = try #require(NSBitmapImageRep(cgImage: image).colorAt(x: 10, y: 10))
        #expect(color.redComponent > 0.9)
    }

    @Test func aLayerThatShowsSomethingIsNoHolder() {
        #expect(LayerPicture.isOnlyAHolder(box(0, 0, 10, 10, nil)))
        #expect(!LayerPicture.isOnlyAHolder(box(0, 0, 10, 10, red)) && !LayerPicture.isOnlyAHolder(CAShapeLayer()) && !LayerPicture.isOnlyAHolder(CAGradientLayer()))
    }
}

/// Real lists in a window that is never shown. Item 5 stands at 236 to 275: a heading of 36, then rows of 40.
@Suite(.serialized) struct ShownListTests {
    private let five = CGPoint(x: 40, y: 250)

    @Test func buildsOnlyRowsNearTheVisibleArea() {
        let list = ShownList(.long())
        defer { list.close() }
        #expect((9...14).contains(list.state.links.count))
        for y in stride(from: 0.0, through: 40_000, by: 400) { list.scroll(to: y) }
        list.settle()
        #expect((9...14).contains(list.state.links.count))
        // The frames are those of the rows on screen.
        #expect(list.state.links.values.allSatisfy { ($0.row?.frame.maxY ?? -999) > -60 && ($0.row?.frame.minY ?? 999) < 460 })
        #expect(list.state.links.values.first?.row?.visible == CGRect(origin: .zero, size: ShownList.size))
    }

    /// While held: the picture at the pointer, the row dimmed in its place, the line above the picture, all others as before.
    @Test func whileHeldNothingMoves() {
        let list = ShownList(.long())
        defer { list.close() }
        let before = list.state.links.compactMapValues(\.row?.frame)
        #expect(list.rows(.red) == 236...275)
        list.drag(five, CGPoint(x: 40, y: 255))
        list.drag(five, CGPoint(x: 40, y: 100))
        list.settle()
        #expect(list.state.links.compactMapValues(\.row?.frame) == before)
        #expect(list.model.parts == Model.long().parts && list.model.moves.isEmpty)
        // Taken 14 below its top: it is at 86 to 125. The line at 116 is seen through it.
        let column = list.column(200)
        #expect(column[87] == .red && column[124] == .red && column[126] != .red && column[84] != .red)
        #expect(column[115] == .green && column[116] == .green && column.count { $0 == .green } == 2)
        // Its own row at 40 % over nothing.
        let own = list.picture().colorAt(x: 290, y: 255)
        #expect(abs((own?.alphaComponent ?? 0) - 0.4) < 0.03)
    }

    /// The picture after one turn, 20 times: nothing of the drag is left, and the item is in its new place.
    @Test func theFirstPictureAfterADropIsRight() {
        let list = ShownList(.long())
        defer { list.close() }
        for number in 0..<20 {
            let from = number % 2 == 0 ? 5 : 2, to = number % 2 == 0 ? 2 : 5
            let start = CGPoint(x: 40, y: 36 + CGFloat(from) * 40 + 14)
            // Into the upper half when moving up, the lower half when moving down.
            let end = CGPoint(x: 40, y: 36 + CGFloat(to) * 40 + (to < from ? 10 : 30))
            list.drag(start, end)
            list.settle(2)
            list.drop(end)
            list.turn()
            let column = list.column(290), top = 36 + to * 40
            #expect(column.count { $0 == .red } == 40 && column[top] == .red && column[top + 39] == .red, "drop \(number)")
            #expect(!list.column(200).contains(.green) && !column.contains(.pale))
            #expect(list.model.moves.count == number + 1)
        }
    }

    /// The app animates its move, or its list. Neither makes a dropped item slide.
    @Test(arguments: [true, false], [false, true]) func anAnimationOfTheAppDoesNotSlideTheDrop(isOurs: Bool, isOtherGroup: Bool) {
        // To another group: item 1 has one of its own then, so that the way is the same.
        let list = ShownList(isOtherGroup ? Model([Part(id: 0, items: [Item(id: 0)]), Part(id: 1, items: [1, 2, 3].map { Item(id: $0) }), Part(id: 2, items: [Item(id: 5)])]) : .long())
        defer { list.close() }
        // Item 5 stands at 268 there, and goes to 112, before item 1. In one group it goes from 236 to 76.
        let five = isOtherGroup ? CGPoint(x: 40, y: 282) : five, top = isOtherGroup ? 112 : 76
        list.model.onMove = { model, move in withAnimation(.linear(duration: 2)) { move.apply(to: &model.parts, items: \.items) } }
        if isOurs {
            list.drag(five, CGPoint(x: 40, y: top + 4))
            list.settle(2)
            list.drop(CGPoint(x: 40, y: top + 4))
        } else {
            // The control: with no drag the same change does slide, so this test can see it.
            list.model.onMove(list.model, LazyReorderMove(item: 5, group: isOtherGroup ? 1 : 0, before: 1))
        }
        list.turn()
        list.settle(2)
        #expect((list.rows(.red) == top...top + 39) == isOurs)
        #expect(!isOurs || list.model.moves.map(\.group) == [isOtherGroup ? 1 : 0])
        #expect(list.rows(.green) == nil, "the line is gone, not on its way out")
        // Later changes are the app's own again.
        list.settle()
        #expect(!list.state.isLanding)
    }

    @Test func aDropEvaluatesNoRowAgain() {
        let list = ShownList(.long())
        defer { list.close() }
        list.model.rowsEvaluated = 0
        list.state.rowsChecked = 0
        list.drag(five, five)
        list.settle()
        #expect(list.state.rowsChecked == 1, "the held row's wrapper, to dim it")
        for y in 0..<50 { list.drag(five, CGPoint(x: 40, y: 250 - CGFloat(y) * 4)); list.settle(1) }
        #expect(list.model.rowsEvaluated == 0 && list.state.rowsChecked == 1)
        list.drop(CGPoint(x: 40, y: 60))
        list.settle()
        #expect(list.model.moves.count == 1 && list.model.rowsEvaluated <= 1 && list.state.rowsChecked == 2)
    }

    @Test(arguments: [false, true]) func theScrollPlaceAndTheRowsOwnStateStay(isOtherGroup: Bool) throws {
        // To another group: item 9 at the end of the first one, item 5 before it, and then the heading.
        let parts = [[0, 1, 2, 3, 4, 5], Array(6..<200)].enumerated().map { Part(id: $0, items: $1.map { Item(id: $0) }) }
        let list = ShownList(isOtherGroup ? Model(parts) : .long())
        defer { list.close() }
        list.scroll(to: 120)
        list.settle()
        // How wide the black mark is, which each row keeps in its own state.
        func mark(_ top: Int) -> Int {
            let picture = list.picture()
            return (0..<60).count { (picture.colorAt(x: $0, y: top + 20)?.redComponent ?? 1) < 0.2 && (picture.colorAt(x: $0, y: top + 20)?.alphaComponent ?? 0) > 0.8 }
        }
        let before = mark(116)
        #expect(before > 0)
        list.drag(CGPoint(x: 40, y: 130), CGPoint(x: 40, y: 270))
        list.drop(CGPoint(x: 40, y: 270))
        list.settle()
        let top = isOtherGroup ? 232 : 236
        #expect(list.rows(.red) == top...top + 39)
        #expect(mark(top) == before && list.model.moves.map(\.group) == [isOtherGroup ? 1 : 0])
        #expect(list.scroller?.contentView.bounds.minY == 120)
    }

    @Test(arguments: [0.0, 12]) func theLineIsBetweenRowsOfAnyHeight(spacing: CGFloat) throws {
        let heights: [CGFloat] = [28, 160, 30, 60, 90, 44, 700]
        let list = ShownList(.long { heights[$0 % heights.count] }, spacing: spacing)
        defer { list.close() }
        let rows = list.state.links.values.compactMap(\.row).sorted { $0.frame.minY < $1.frame.minY }
        #expect(rows.count >= 4)
        for row in rows where row.frame.midY > 0 && row.frame.maxY < 400 {
            for (y, edge) in [(row.frame.midY - 3, row.frame.minY - spacing / 2), (row.frame.midY + 3, row.frame.maxY + spacing / 2)] {
                list.drag(CGPoint(x: 40, y: rows[0].frame.midY), CGPoint(x: 40, y: y))
                let line = try #require(list.state.line)
                // Before the first row there is no gap to be in the middle of.
                let isFirst = row.id == 0 && y < row.frame.midY
                #expect(abs(line.midY - (isFirst ? row.frame.minY : edge)) < 0.6, "row \(row.id) at \(y)")
            }
        }
        list.drop(.zero)
    }

    @Test func aHeightThatChangesWhileHeldMovesTheLine() {
        let list = ShownList(.long())
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 110))
        #expect(list.state.line?.midY == 116)
        list.model.parts[0].items[0].height = 80
        list.settle()
        // Row 1 stands at 116 to 155 now, row 0 at 36 to 115: the pointer is over its lower half.
        #expect(list.state.line?.midY == 116 && list.state.held == 5)
        list.drop(CGPoint(x: 40, y: 110))
        #expect(list.model.moves.first?.before == 1)
    }

    @Test func aRefusedMoveLeavesTheItemWhereItWas() {
        let list = ShownList(.long())
        defer { list.close() }
        list.model.onMove = { _, _ in }
        list.drag(five, CGPoint(x: 40, y: 80))
        list.settle(2)
        list.drop(CGPoint(x: 40, y: 80))
        list.turn()
        #expect(list.rows(.red) == 236...275 && list.rows(.pale) == nil && list.model.moves.count == 1)
    }

    @Test func aDeletedItemLeavesNothingBehind() {
        let list = ShownList(.long())
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 80))
        list.settle(2)
        list.model.parts[0].items.removeAll { $0.id == 5 }
        list.settle()
        #expect(list.state.held == nil && list.state.picture == nil && list.state.line == nil)
        #expect(list.rows(.red) == nil && list.rows(.green) == nil)
    }

    @Test func aRowThatIsTakenDownIsStillHeld() {
        let list = ShownList(.long())
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 200))
        list.scroll(to: 2_000)
        list.settle()
        #expect(list.state.links[5] == nil && list.state.held == 5 && list.rows(.red) != nil)
        list.drop(CGPoint(x: 40, y: 200))
        list.settle()
        #expect(list.model.moves.count == 1 && list.model.parts[0].items[5].id != 5)
        // Scrolled back, nothing is dimmed.
        list.scroll(to: 0)
        list.settle()
        #expect(list.rows(.pale) == nil)
    }

    /// SwiftUI tells nobody that a whole group is gone, the ids do. The release must leave nothing behind and change nothing.
    @Test func aGroupDeletedWhileItsItemIsHeldDoesNoHarm() {
        let list = ShownList(.long())
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 200))
        list.settle(2)
        list.model.parts.removeFirst()
        list.settle()
        let parts = list.model.parts
        list.drop(CGPoint(x: 40, y: 200))
        list.settle()
        #expect(list.model.parts == parts && list.model.moves.isEmpty)
        #expect(list.state.held == nil && list.rows(.red) == nil && list.rows(.green) == nil && list.rows(.pale) == nil)
        // The next drag, in the group that is first now, works.
        list.drag(five, CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        #expect(list.model.moves.last?.item == 505 && list.model.parts[0].items[1].id == 505)
    }

    @Test func anItemDeletedOutOfSightIsLetGo() async throws {
        let list = ShownList(.long())
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 200))
        list.scroll(to: 2_000)
        list.settle()
        #expect(list.state.held == 5)
        list.model.parts[0].items.removeAll { $0.id == 5 }
        list.settle()
        try await list.rest()
        #expect(list.state.held == nil && list.state.picture == nil && list.state.line == nil)
    }

    /// Scrolled far away, over other groups: the item is still there, and so is what is known of its group.
    @Test func anItemIsHeldAcrossOtherGroups() {
        let list = ShownList(.long())
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 200))
        for y in stride(from: 0.0, through: 64_000, by: 400) { list.scroll(to: y) }
        list.settle()
        #expect(list.state.held == 5)
        list.drop(CGPoint(x: 40, y: 200))
        #expect(list.model.moves.first.map { $0.item == 5 && $0.group == 3 } == true)
    }

    /// Scrolled away and back to exactly where it was, a row is known again.
    @Test func aRowThatComesBackCanBeDragged() {
        let list = ShownList(.long())
        defer { list.close() }
        for _ in 0..<3 {
            list.scroll(to: 2_000)
            list.settle()
            list.scroll(to: 0)
            list.settle()
            #expect(list.state.links.values.allSatisfy { $0.row != nil })
            list.drag(five, five)
            #expect(list.state.held == 5)
            list.drop(five)
        }
    }

    /// The row of the held item may be made ready just outside the view when the button goes up.
    @Test func aRowNearTheViewIsNotLeftDimmed() {
        for near in stride(from: 270.0, through: 480, by: 30) {
            let list = ShownList(.long())
            defer { list.close() }
            list.drag(five, CGPoint(x: 40, y: 200))
            list.scroll(to: 2_000)
            list.settle()
            list.scroll(to: near)
            list.drop(.init(x: -1, y: -1))
            list.settle()
            list.scroll(to: 0)
            list.settle()
            #expect(list.rows(.pale) == nil && list.rows(.red) == 236...275, "from \(near)")
        }
    }

    @Test func theFocusStaysInTheDroppedRow() throws {
        let model = Model.long()
        model.parts[0].items[5].hasField = true
        let list = ShownList(model)
        defer { list.close() }
        func field(_ view: NSView) -> NSTextField? { (view as? NSTextField) ?? view.subviews.lazy.compactMap(field).first }
        let before = try #require(field(list.view))
        #expect(list.window.makeFirstResponder(before))
        func focused() -> NSView? { (list.window.firstResponder as? NSTextView)?.delegate as? NSView }
        #expect(focused() === before)
        list.drag(five, CGPoint(x: 200, y: 80))
        list.settle(2)
        list.drop(CGPoint(x: 200, y: 80))
        list.settle()
        #expect(list.rows(.red) == 76...115 && focused() === before)
    }

    // MARK: The picture

    /// Rows wider than the list must not shift what is drawn above it.
    @Test func aWideRowDoesNotShiftThePicture() {
        let model = Model([Part(id: 0, items: (0..<8).map { Item(id: $0, width: 500) })])
        let list = ShownList(model)
        defer { list.close() }
        list.drag(CGPoint(x: 100, y: 250), CGPoint(x: 160, y: 100))
        list.settle(2)
        let picture = list.picture(), y = 95
        // Taken from its left edge that is seen, 60 to the right.
        #expect(list.column(56, of: picture)[y] != .red && list.column(64, of: picture)[y] == .red && list.column(290, of: picture)[y] == .red)
        #expect(list.column(5, of: picture)[116] == .green && list.column(295, of: picture)[116] == .green)
        list.drop(.zero)
    }

    @Test func thePictureIsWhatWasSeen() throws {
        let list = ShownList(.long())
        defer { list.close() }
        list.drag(five, five)
        let held = try #require(list.state.picture), image = try #require(list.state.stage?.heldImage)
        let picture = NSBitmapImageRep(cgImage: image), scale = image.width / 300
        #expect(scale >= 1 && image.height == 40 * scale && held.size == CGSize(width: 300, height: 40) && held.grip == CGPoint(x: 40, y: 14))
        // Taken before the row was dimmed: full red, and its own mark.
        #expect(picture.colorAt(x: 200 * scale, y: 20 * scale)?.alphaComponent == 1)
        #expect((picture.colorAt(x: 200 * scale, y: 20 * scale)?.redComponent ?? 0) > 0.9)
        list.drop(five)
    }

    /// Real rows: the same pixels as when Core Animation draws the whole window.
    @Test(arguments: [CGRect(x: 0, y: 236, width: 300, height: 40), CGRect(x: 0, y: 110, width: 300, height: 100), CGRect(x: 10, y: 200, width: 120, height: 70)])
    func leavingOutWhatLiesElsewhereChangesNothing(area: CGRect) throws {
        // The third area goes down to the red row, which starts at 256. Above it are two white rows and a bar as wide as a
        // number that all tests count up together: that alone was sometimes too narrow to be in the area, with one color left.
        let list = ShownList(Model.long { [40, 40, 60, 40, 40][$0 % 5] })
        defer { list.close() }
        let root = try #require(list.view.layer), ours = try #require(LayerPicture.take(of: area, in: root, isTopLow: true, scale: 2, space: nil))
        try expectSame(ours, area: area, root: root)
        let stages = try #require(list.state.stage?.picture(of: area))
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
        .modifier(ReorderContainer<Item, Int, EmptyView>(groups: [0], ripple: false, move: { _ in }, picture: nil, state: state)))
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
        for _ in 0..<20 { host.layoutSubtreeIfNeeded(); CFRunLoopRunInMode(.defaultMode, 0.003, false) }

        let row = try #require(state.links[3]?.row?.frame), stage = try #require(state.stage)
        let ours = NSBitmapImageRep(cgImage: try #require(stage.picture(of: row)))
        let place = host.convert(row, from: stage), theirs = try #require(host.bitmapImageRepForCachingDisplay(in: place))
        host.cacheDisplay(in: place, to: theirs)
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
        let list = ShownList(.long())
        defer { list.close() }
        list.state.drag(from: CGPoint(x: 150, y: 250), to: CGPoint(x: 150, y: 90), takesPicture: true)
        let layer = try #require(list.state.stage?.heldLayer)
        CATransaction.flush()
        list.state.drag(from: CGPoint(x: 150, y: 250), to: CGPoint(x: 150, y: 210.3), takesPicture: true)
        #expect(layer.animationKeys() == nil)
        // On whole pixels: a picture in between is blurred.
        let y = layer.frame.minY * list.window.backingScaleFactor
        #expect(abs(y - y.rounded()) < 0.001)
    }

    /// The system's own drawing puts the background of a text field down twice, the screen once.
    @Test func aTextFieldIsDrawnOnce() throws {
        let model = Model.long()
        model.parts[0].items[2].hasField = true
        let list = ShownList(model)
        defer { list.close() }
        func fill(_ layer: CALayer) -> CGColor? { layer.backgroundColor ?? (layer.sublayers ?? []).lazy.compactMap(fill).first }
        func field(_ view: NSView) -> NSView? { view is NSTextField ? view : view.subviews.lazy.compactMap(field).first }
        let shown = try #require(field(list.view)), root = try #require(list.view.layer)
        let own = try #require(shown.layer), space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let color = try #require(own.sublayers?.lazy.compactMap(fill).first)
        let area = shown.convert(shown.bounds, to: list.view)
        let image = try #require(LayerPicture.take(of: area, in: root, isTopLow: true, scale: 2, space: nil))
        let picture = NSBitmapImageRep(cgImage: image)
        // Right of the text. The row behind it is white.
        let seen = try #require(picture.colorAt(x: picture.pixelsWide - 20, y: picture.pixelsHigh / 2))
        let parts = try #require(color.converted(to: space, intent: .defaultIntent, options: nil)?.components)
        #expect(abs(seen.redComponent - (parts[0] * color.alpha + 1 - color.alpha)) < 0.02)
    }

    @Test func aRowThatIsHalfOutsideGivesItsSeenPart() throws {
        let list = ShownList(.long())
        defer { list.close() }
        list.scroll(to: 256)
        list.settle()
        list.drag(CGPoint(x: 40, y: 10), CGPoint(x: 40, y: 20))
        let held = try #require(list.state.picture)
        #expect(list.state.held == 5 && held.size.height == 20 && held.grip.y == 10)
        list.drop(.zero)
    }

    @Test func thePictureIsAtThePointerFromRightToLeftToo() {
        let list = ShownList(.long(), direction: .rightToLeft)
        defer { list.close() }
        list.drag(five, CGPoint(x: 60, y: 100))
        list.settle(2)
        let picture = list.picture()
        // 20 to the right of where it was taken: the first 20 points are free.
        #expect(list.column(10, of: picture)[100] != .red && list.column(25, of: picture)[100] == .red)
        #expect(list.column(10, of: picture)[116] == .green)
        list.drop(.zero)
    }

    @Test func theAppsOwnPictureIsHeldAtTheSamePartOfIt() {
        let list = ShownList(.long(), picture: { item in Color(red: 1, green: 0, blue: 0).frame(width: CGFloat(item.id) * 12, height: 20) })
        defer { list.close() }
        // The middle of the row, so the middle of the picture: 60 by 20.
        list.drag(CGPoint(x: 150, y: 256), CGPoint(x: 150, y: 100), takesPicture: false)
        list.settle(2)
        let picture = list.picture()
        #expect(list.column(150, of: picture).prefix(200).firstIndex(of: .red) == 90)
        #expect(list.column(122, of: picture)[95] == .red && list.column(118, of: picture)[95] != .red && list.column(182, of: picture)[95] != .red)
        list.drop(.zero)
    }

    // MARK: The ripple

    private func ripples(_ list: ShownList) -> Int { list.state.stage?.ripples ?? -1 }

    @Test func theRippleStartsAFrameAfterTheDrop() async throws {
        let list = ShownList(.long(), ripple: true)
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        #expect(ripples(list) == 0 && list.model.moves.count == 1, "the new order does not wait for it")
        // The next drag can start with the next event.
        list.turn()
        list.drag(CGPoint(x: 40, y: 90), CGPoint(x: 40, y: 95))
        #expect(list.state.held == 5)
        // It waits twice for the main thread, which other tests may keep busy.
        for _ in 0..<200 where ripples(list) == 0 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(ripples(list) == 1)
        list.drop(.zero)
    }

    @Test func theRippleTakesNoClickAndIsOverInTime() throws {
        #expect(StageView.rippleTime <= 0.68)
        let list = ShownList(.long())
        defer { list.close() }
        let stage = try #require(list.state.stage)
        // Looked at before it is drawn: a window that is not shown throws its animations away.
        CATransaction.begin()
        defer { CATransaction.commit() }
        stage.ripple(at: CGPoint(x: 40, y: 80), in: CGRect(origin: .zero, size: ShownList.size))
        #expect(stage.hitTest(CGPoint(x: 40, y: 80)) == nil)
        let water = try #require(stage.layer?.sublayers?.first)
        #expect(water.masksToBounds && water.frame == CGRect(origin: .zero, size: ShownList.size))
        #expect(water.sublayers?.count == 3)
        for ring in water.sublayers ?? [] {
            let ripple = try #require(ring.animation(forKey: "ripple"))
            #expect(ripple.beginTime + ripple.duration - water.convertTime(CACurrentMediaTime(), from: nil) < 0.7)
            #expect(ring.position == CGPoint(x: 40, y: 80))
            // Nothing is left of it when the animation is gone.
            #expect(ring.opacity == 0)
        }
    }

    /// Something green in the stage stands for a ripple that still runs.
    @Test func theRippleIsNotInTheNextPicture() throws {
        let list = ShownList(.long())
        defer { list.close() }
        let stage = try #require(list.state.stage), green = CALayer()
        green.backgroundColor = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        green.frame = CGRect(x: 100, y: 240, width: 100, height: 10)
        stage.layer?.addSublayer(green)
        list.settle()
        #expect(list.rows(.green, x: 150) == 240...249, "it is seen, and counted from the top")
        list.drag(five, five)
        let picture = NSBitmapImageRep(cgImage: try #require(list.state.stage?.heldImage)), scale = picture.pixelsWide / 300
        #expect((picture.colorAt(x: 150 * scale, y: 8 * scale)?.redComponent ?? 0) > 0.9)
        #expect(!stage.isHidden)
        list.drop(.zero)
    }

    @Test(arguments: [(false, false), (true, true)]) func noRippleWhenTurnedOffOrWithReduceMotion(isOn: Bool, isMotionReduced: Bool) async throws {
        let list = ShownList(.long(), ripple: isOn, isMotionReduced: isMotionReduced)
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 80))
        list.drop(CGPoint(x: 40, y: 80))
        try await list.rest()
        #expect(ripples(list) == 0 && list.model.moves.count == 1)
    }

    @Test func noRippleWithoutAMove() async throws {
        let list = ShownList(.long(), ripple: true)
        defer { list.close() }
        list.drag(five, CGPoint(x: 40, y: 245))
        list.drop(CGPoint(x: 40, y: 245))
        try await list.rest()
        #expect(ripples(list) == 0 && list.model.moves.isEmpty)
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
        let state = DragState<Int, Int>(), off = Switch(), model = Model.long()
        let list = TestList<EmptyView>(model: model, state: state, picture: nil)
        let host = NSHostingView(rootView: Turned(off: off, content: list))
        let window = NSWindow(contentRect: CGRect(x: -20000, y: -20000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        host.sizingOptions = []
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.orderOut(nil) }
        #expect(window.screen == nil)
        func settle() async throws { for _ in 0..<5 { try await Task.sleep(for: .milliseconds(8)); host.layoutSubtreeIfNeeded() } }
        func mouse(_ type: NSEvent.EventType, _ y: CGFloat) async throws {
            let made = NSEvent.mouseEvent(
                with: type, location: CGPoint(x: 40, y: 400 - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
            )
            window.sendEvent(try #require(made))
            try await settle()
        }
        try await settle()
        for y in [250, 240, 200, 81] as [CGFloat] { try await mouse(y == 250 ? .leftMouseDown : .leftMouseDragged, y) }
        #expect(state.held == 5 && state.line != nil && state.stage?.heldLayer != nil)
        if isEndless {
            off.isOff = true
            try await settle()
        } else {
            try await mouse(.leftMouseUp, 81)
        }
        #expect(state.held == nil && state.line == nil && state.picture == nil && state.stage?.heldLayer == nil)
        #expect(model.moves.count == (isEndless ? 0 : 1))
        if isEndless {
            try await mouse(.leftMouseUp, 81)
            off.isOff = false
            try await settle()
        }
        // The next drag holds again.
        for y in [90, 100, 200] as [CGFloat] { try await mouse(y == 90 ? .leftMouseDown : .leftMouseDragged, y) }
        #expect(state.held == (isEndless ? 1 : 5))
        try await mouse(.leftMouseUp, 200)
        #expect(state.held == nil && model.moves.count == (isEndless ? 1 : 2))
    }

    // MARK: Without a container

    @Test func rowsShowWithoutAContainer() {
        let model = Model([Part(id: 0, items: [Item(id: 5), Item(id: 6)])])
        let view = NSHostingView(rootView: LazyVStack(spacing: 0) { LazyReorderForEach(model.parts[0].items) { TestRow(item: $0, model: model) } })
        view.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        view.layoutSubtreeIfNeeded()
        #expect(model.rowsEvaluated >= 2)
    }
}
