import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

private nonisolated let blue = Color(red: 0, green: 0, blue: 1), cyan = Color(red: 0, green: 1, blue: 1)

private extension View {
    /// The whole of a look as one value.
    func lazyReorderStyle(of style: ReorderStyle) -> some View {
        lazyReorderStyle(
            dropLineColor: style.dropLineColor, dropLineThickness: style.dropLineThickness, heldRowOpacityInList: style.heldRowOpacityInList,
            targetedGroupBackgroundColor: style.targetedGroupBackgroundColor, targetedGroupBackgroundCornerRadius: style.targetedGroupBackgroundCornerRadius,
            dropPulseColor: style.dropPulseColor, dropPulseCornerRadius: style.dropPulseCornerRadius
        )
    }
}

/// One pixel of a picture of the list. A wide display shows the colors of an app as mixed ones, so the limits are wide.
private struct Pixel {
    let red, green, blue, alpha: CGFloat

    init(_ x: Int, _ y: Int, of picture: NSBitmapImageRep) {
        let color = picture.colorAt(x: x, y: y)
        (red, green, blue, alpha) = (color?.redComponent ?? 0, color?.greenComponent ?? 0, color?.blueComponent ?? 0, color?.alphaComponent ?? 0)
    }

    var isGreen: Bool { green > 0.7 && red < 0.6 && blue < 0.6 && alpha > 0.7 }
    var isBlue: Bool { blue > 0.7 && red < 0.6 && green < 0.6 && alpha > 0.7 }
    var isCyan: Bool { green > 0.7 && blue > 0.7 && red < 0.6 && alpha > 0.7 }
    var isWhite: Bool { red > 0.98 && green > 0.98 && blue > 0.98 && alpha > 0.98 }
}

/// The rows of pixels of one column that are so.
private func pixelRows(column x: Int, of picture: NSBitmapImageRep, where isSo: (Pixel) -> Bool) -> [Int] {
    (0..<picture.pixelsHigh).filter { isSo(Pixel(x, $0, of: picture)) }
}

/// Red, green, blue and alpha, to compare colors that are written in different ways.
private func components(_ color: CGColor) -> [Double] {
    guard let color = NSColor(cgColor: color)?.usingColorSpace(.sRGB) else { return [] }
    return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent].map { (Double($0) * 100).rounded() / 100 }
}

/// Rows of 40 with no space between the groups, under headings of 36 or none.
private struct StyledList: View {
    enum Headings { case none, pinned }

    let model: ListModel, state: DragState<Int, Int>
    var spacing: CGFloat = 0
    var headings = Headings.none

    var body: some View {
        ScrollView {
            LazyVStack(spacing: spacing, pinnedViews: .sectionHeaders) {
                ForEach(model.groups) { group in
                    Section {
                        LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                    } header: {
                        if headings == .pinned { LazyReorderHeading(of: group.id) { Color.white.frame(height: 36) } }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state))
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

/// Two lists of 150 side by side, each with a look of its own, in a container with another one.
private struct TwoStyledLists: View {
    let model: ListModel, state: DragState<Int, Int>
    let around: ReorderStyle, left: ReorderStyle
    var showsDropPulse = false

    var body: some View {
        HStack(spacing: 0) {
            list(model.groups[0]).lazyReorderStyle(of: left)
            list(model.groups[1])
        }
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state))
        .lazyReorderStyle(of: around)
        .tint(Color(red: 0, green: 1, blue: 0))
        .environment(\._accessibilityReduceMotion, false)
    }

    private func list(_ group: ItemGroup) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) { LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) } }
        }
        .scrollIndicators(.never)
    }
}

/// An open group of three, and a closed one with a heading that has a look of its own.
private struct ClosedStyledList: View {
    /// What the closed heading was told.
    final class Told { var isTargeted = false }

    let model: ListModel, state: DragState<Int, Int>
    let closedHeading: ReorderStyle
    let told = Told()
    var showsDropPulse = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    LazyReorderHeading(of: group.id) { heading in
                        let _ = group.id == 1 ? told.isTargeted = heading.isTargeted : ()
                        Color.white.frame(height: 36)
                    }
                    .lazyReorderStyle(of: group.id == 1 ? closedHeading : ReorderStyle())
                    LazyReorderForEach(group.items, in: group.id, isOpen: group.id == 0) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: showsDropPulse, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state))
        .lazyReorderHeadingBehavior(opensGroupAfter: nil)
        .tint(Color(red: 0, green: 1, blue: 0))
        .environment(\._accessibilityReduceMotion, false)
    }
}

/// What the app says of its look, and how often it has updated the view around its list.
@Observable private final class StyleOfApp {
    var style = ReorderStyle()
    var updateCount = 0
    var isSecondColor = false
    var heldRowOpacity = 0.2
}

/// Where an app puts its look.
private enum StylePlace: CaseIterable, Sendable { case aroundContainer, onScrollView, both }

/// How an app may make a color anew in each update.
private enum ColorKind: CaseIterable, Sendable {
    case fixed, opacity, lightAndDark

    func color(isSecond: Bool) -> Color {
        switch self {
        case .fixed: isSecond ? cyan : blue
        case .opacity: (isSecond ? cyan : blue).opacity(0.9)
        // Equal to no other one, also to the one that was made a moment ago.
        case .lightAndDark: Color(nsColor: NSColor(name: nil) { _ in isSecond ? NSColor(srgbRed: 0, green: 1, blue: 1, alpha: 1) : NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1) })
        }
    }
}

/// A list in a view of the app that is updated, with its colors made anew each time.
private struct UpdatedList: View {
    let app: StyleOfApp, model: ListModel, state: DragState<Int, Int>
    let place: StylePlace, colorKind: ColorKind

    var body: some View {
        let _ = app.updateCount
        let color = colorKind.color(isSecond: app.isSecondColor), isInside = place != .aroundContainer, isAllInside = place == .onScrollView
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    Color.white.frame(height: 36)
                    LazyReorderForEach(group.items, in: group.id) { TestRow(item: $0, model: model) }
                }
            }
        }
        .scrollIndicators(.never)
        .lazyReorderStyle(dropLineColor: isInside ? color : nil, dropLineThickness: isAllInside ? 6 : nil, heldRowOpacityInList: isAllInside ? app.heldRowOpacity : nil)
        .modifier(ReorderContainer<Item, Int, EmptyView>(groupIDs: model.groups.map(\.id), showsDropPulse: false, move: { model.moves.append($0); model.onMove(model, $0) }, preview: nil, state: state))
        .lazyReorderStyle(dropLineColor: isInside ? nil : color, dropLineThickness: isAllInside ? nil : 6, heldRowOpacityInList: isAllInside ? nil : app.heldRowOpacity)
        .tint(Color(red: 0, green: 1, blue: 0))
    }
}

private struct ListOfTheApp: View {
    let app: StyleOfApp, model: ListModel, state: DragState<Int, Int>

    var body: some View { TestList<EmptyView>(model: model, state: state).lazyReorderStyle(of: app.style) }
}

extension HiddenWindowListTests {
    /// The look an app sets with `lazyReorderStyle`: rows of 40 under headings of 36, so item 5 stands at 236 to 275.
    @Suite struct StyleTests {
        private let pointInItem5 = CGPoint(x: 40, y: 250)

        /// A group of three, and an empty one: its space is at 192 to 224.
        private func withEmptyGroup() -> ListModel { ListModel([ItemGroup(id: 0, items: (0..<3).map { Item(id: $0) }), ItemGroup(id: 1, items: [])]) }

        private func oneGroup(_ count: Int = 30, height: CGFloat = 40) -> ListModel { ListModel([ItemGroup(id: 0, items: (0..<count).map { Item(id: $0, height: height) })]) }

        private func styledList(_ model: ListModel, _ style: ReorderStyle) -> HiddenWindowList {
            HiddenWindowList(model) { TestList<EmptyView>(model: $0, state: $1).lazyReorderStyle(of: style) }
        }

        // MARK: What is drawn

        @Test func theLineAndTheHeldRowAreDrawnAsTheAppSays() {
            let list = styledList(.twentyGroupsOf500(), ReorderStyle(dropLineColor: blue, dropLineThickness: 6, heldRowOpacityInList: 0.2))
            defer { list.close() }
            list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 100))
            list.waitUntilStill()
            var picture = list.renderedImage()
            // After Item 1: 3 on each side of 116.
            #expect(pixelRows(column: 200, of: picture) { $0.isBlue } == Array(113..<119))
            #expect(abs(Pixel(290, 255, of: picture).alpha - 0.2) < 0.03)
            // Taken down and built again while held, it is seen the same from the start.
            list.scroll(to: 2_000)
            list.waitUntilStill()
            #expect(list.state.rowRecords[5] == nil)
            list.scroll(to: 0)
            list.waitUntilStill()
            picture = list.renderedImage()
            #expect(abs(Pixel(290, 255, of: picture).alpha - 0.2) < 0.03)
            list.drop(.zero)
        }

        @Test(arguments: [0.0, 1]) func theRowOfTheHeldItemCanBeEmptyOrAsTheOthers(opacity: Double) {
            let list = styledList(.twentyGroupsOf500(), ReorderStyle(heldRowOpacityInList: opacity))
            defer { list.close() }
            list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 100))
            list.waitUntilStill()
            let seen = Pixel(290, 255, of: list.renderedImage()).alpha
            #expect(abs(seen - opacity) < 0.02 && list.state.heldItemID == 5)
            list.drop(.zero)
        }

        @Test(arguments: [CGFloat?.none, 0, 12, .infinity]) func theBackgroundHasTheAppsColorAndCorners(cornerRadius: CGFloat?) {
            let list = styledList(withEmptyGroup(), ReorderStyle(targetedGroupBackgroundColor: blue, targetedGroupBackgroundCornerRadius: cornerRadius))
            defer { list.close() }
            // To the right, so that the picture does not lie over what is looked at.
            list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 290, y: 208))
            list.waitUntilStill()
            #expect(list.state.highlight == CGRect(x: 0, y: 192, width: 300, height: 32))
            let picture = list.renderedImage()
            #expect(Pixel(100, 208, of: picture).isBlue)
            // The very corner is painted only with square corners, a point further in not with those of 12 or more.
            #expect(Pixel(0, 192, of: picture).isBlue == (cornerRadius == 0))
            #expect(Pixel(3, 194, of: picture).isBlue == ((cornerRadius ?? 6) < 12))
            list.drop(.zero)
        }

        /// With nothing set, a list with the modifier and one without are the same to the pixel.
        @Test(arguments: [false, true]) func theDefaultLookIsAsBefore(isOverEmptyGroup: Bool) throws {
            let plain = HiddenWindowList(withEmptyGroup()), styled = styledList(withEmptyGroup(), ReorderStyle())
            defer { plain.close(); styled.close() }
            let end = CGPoint(x: 290, y: isOverEmptyGroup ? 208 : 130)
            for list in [plain, styled] {
                list.hold(from: CGPoint(x: 40, y: 96), at: end)
                list.waitUntilStill()
            }
            let picture = styled.renderedImage(), without = plain.renderedImage()
            // A test row has a mark at its left, as wide as the state of that row says: at the left of the list, and in
            // the held picture, from 250 on.
            let differing = (0..<picture.pixelsHigh).flatMap { y in (61..<250).compactMap { picture.colorAt(x: $0, y: y) == without.colorAt(x: $0, y: y) ? nil : CGPoint(x: $0, y: y) } }
            #expect(differing.isEmpty, "\(differing.count) pixels differ, the first at \(String(describing: differing.first))")
            if isOverEmptyGroup {
                let pixel = Pixel(100, 208, of: picture)
                #expect(abs(pixel.alpha - 0.15) < 0.02 && pixel.green > pixel.red && pixel.green > pixel.blue)
                #expect(Pixel(3, 194, of: picture).alpha > 0.1 && Pixel(0, 192, of: picture).alpha < 0.05)
            } else {
                #expect(pixelRows(column: 100, of: picture) { $0.isGreen } == [115, 116])
                #expect(abs(Pixel(100, 96, of: picture).alpha - 0.4) < 0.03)
            }
            for list in [plain, styled] { list.drop(.zero) }
        }

        // MARK: A thick line

        @Test func theDrawnLineKeepsItsMiddleAndStaysSeen() {
            func drawn(_ middle: CGFloat, _ thickness: CGFloat, within seen: ClosedRange<CGFloat>?) -> CGRect {
                DropPlace<Int, Int>.drawnLine(CGRect(x: 5, y: middle - 1, width: 290, height: 2), thickness: thickness, keptWithin: seen)
            }
            func line(_ y: CGFloat, _ height: CGFloat) -> CGRect { CGRect(x: 5, y: y, width: 290, height: height) }
            #expect(drawn(116, 10, within: 0...400) == line(111, 10) && drawn(116, 10, within: nil) == line(111, 10))
            // At the very start and end, and right below a heading.
            #expect(drawn(1, 10, within: 0...400) == line(0, 10) && drawn(399, 10, within: 0...400) == line(390, 10))
            #expect(drawn(37, 10, within: 36...400) == line(36, 10))
            // Higher than what is seen: it stays in the middle of its gap.
            #expect(drawn(116, 30, within: 100...120) == line(101, 30))
            #expect(drawn(116, 2, within: 0...400) == line(115, 2) && drawn(1, 2, within: 0...400) == line(0, 2))
        }

        @Test(arguments: [0.0, 8]) func aThickLineIsWholeAndInTheMiddle(spacing: CGFloat) {
            let list = HiddenWindowList(oneGroup()) { StyledList(model: $0, state: $1, spacing: spacing).lazyReorderStyle(dropLineThickness: 10) }
            defer { list.close() }
            let pitch = 40 + spacing, start = CGPoint(x: 40, y: 5 * pitch + 14)
            func greenRows() -> [Int] { pixelRows(column: 200, of: list.renderedImage()) { $0.isGreen } }
            // Between Item 1 and Item 2.
            list.hold(from: start, at: CGPoint(x: 40, y: pitch + 30))
            list.waitUntilStill()
            let middle = Int(pitch + 40 + spacing / 2)
            #expect(greenRows() == Array(middle - 5 ..< middle + 5))
            // At the start of the list, and at its end: moved in, so that all of it is seen.
            list.hold(from: start, at: CGPoint(x: 40, y: 10))
            list.waitUntilStill()
            #expect(greenRows() == Array(0..<10))
            list.scroll(to: 30 * pitch - spacing - 400)
            list.hold(from: start, at: CGPoint(x: 40, y: 390))
            list.waitUntilStill()
            #expect(greenRows() == Array(390..<400))
            list.drop(.zero)
        }

        @Test func aThickLineIsNotUnderAHeadingThatStays() {
            let list = HiddenWindowList(oneGroup()) { StyledList(model: $0, state: $1, headings: .pinned).lazyReorderStyle(dropLineThickness: 10) }
            defer { list.close() }
            list.scroll(to: 10)
            list.waitUntilStill()
            // Item 0 is partly under the heading now, and the line before it right below that.
            list.hold(from: CGPoint(x: 40, y: 160), at: CGPoint(x: 40, y: 40))
            list.waitUntilStill()
            #expect(pixelRows(column: 200, of: list.renderedImage()) { $0.isGreen } == Array(36..<46))
            list.drop(.zero)
        }

        @Test func theThicknessChangesNoPlace() {
            let thin = styledList(.twentyGroupsOf500(), ReorderStyle()), thick = styledList(.twentyGroupsOf500(), ReorderStyle(dropLineThickness: 30))
            defer { thin.close(); thick.close() }
            for y in stride(from: 90.0, through: 330, by: 9) {
                for list in [thin, thick] { list.hold(from: pointInItem5, at: CGPoint(x: 40, y: y)) }
                #expect(thin.state.line == thick.state.line, "at \(y)")
            }
            thick.waitUntilStill()
            #expect(pixelRows(column: 200, of: thick.renderedImage()) { $0.isGreen }.count == 30, "it is that thick")
            for list in [thin, thick] { list.drop(CGPoint(x: 40, y: 330)) }
            #expect(thin.model.moves.map(\.destination) == thick.model.moves.map(\.destination) && thick.model.moves.count == 1)
        }

        // MARK: More than one list

        /// The left list sets a line color of its own. What it leaves out stays as set around the container.
        @Test(arguments: [false, true]) func eachListHasItsOwnLook(hasStyleAround: Bool) {
            let model = ListModel([100, 200].enumerated().map { group, first in ItemGroup(id: group, items: (first..<first + 5).map { Item(id: $0) }) })
            let around = hasStyleAround ? ReorderStyle(dropLineColor: blue, dropLineThickness: 6, heldRowOpacityInList: 0.2) : ReorderStyle()
            let list = HiddenWindowList(model) { TwoStyledLists(model: $0, state: $1, around: around, left: ReorderStyle(dropLineColor: cyan)) }
            defer { list.close() }
            let thickness = hasStyleAround ? 6 : 2, opacity = hasStyleAround ? 0.2 : 0.4
            // Item 101, over the lower half of Item 202 in the right list.
            list.hold(from: CGPoint(x: 40, y: 60), at: CGPoint(x: 220, y: 110))
            list.waitUntilStill()
            var picture = list.renderedImage()
            let rightLine = pixelRows(column: 250, of: picture) { hasStyleAround ? $0.isBlue : $0.isGreen }
            #expect(rightLine == Array(120 - thickness / 2 ..< 120 + thickness / 2))
            #expect(abs(Pixel(140, 60, of: picture).alpha - opacity) < 0.03, "the row left behind has the look of its own list")
            // Back in its own list, after Item 103.
            list.hold(from: CGPoint(x: 40, y: 60), at: CGPoint(x: 40, y: 150))
            list.waitUntilStill()
            picture = list.renderedImage()
            #expect(pixelRows(column: 100, of: picture) { $0.isCyan } == Array(160 - thickness / 2 ..< 160 + thickness / 2))
            #expect(pixelRows(column: 250, of: picture) { $0.isCyan || $0.isBlue || $0.isGreen }.isEmpty)
            list.drop(.zero)
        }

        @Test func thePulseHasTheLookOfTheListTheItemLandsIn() async throws {
            let model = ListModel([100, 200].enumerated().map { group, first in ItemGroup(id: group, items: (first..<first + 5).map { Item(id: $0) }) })
            let around = ReorderStyle(dropPulseColor: blue, dropPulseCornerRadius: 12)
            let list = HiddenWindowList(model) { TwoStyledLists(model: $0, state: $1, around: around, left: ReorderStyle(dropPulseColor: cyan), showsDropPulse: true) }
            defer { list.close() }
            let stage = try #require(list.state.overlay)
            list.hold(from: CGPoint(x: 40, y: 60), at: CGPoint(x: 220, y: 110))
            list.drop(CGPoint(x: 220, y: 110))
            try await list.waitForDelayedWork("the pulse is there") { stage.startedPulses.count == 1 }
            #expect(stage.startedPulseLooks.last.map { components($0.color) } == [0, 0, 1, 1])
            list.waitUntilStill()
            list.hold(from: CGPoint(x: 40, y: 20), at: CGPoint(x: 40, y: 150))
            list.drop(CGPoint(x: 40, y: 150))
            try await list.waitForDelayedWork("the second pulse is there") { stage.startedPulses.count == 2 }
            #expect(stage.startedPulseLooks.last.map { components($0.color) } == [0, 1, 1, 1])
            #expect(stage.startedPulseLooks.last?.cornerRadius == 12, "left out in the list, so as set around it")
        }

        // MARK: Headings

        @Test(arguments: [Color?.none, .clear, blue]) func aHeadingHasTheBackgroundItSets(color: Color?) async throws {
            let model = ListModel([ItemGroup(id: 0, items: (0..<3).map { Item(id: $0) }), ItemGroup(id: 1, items: [Item(id: 100)])])
            var closed: ClosedStyledList?
            let list = HiddenWindowList(model) { model, state in
                let view = ClosedStyledList(model: model, state: state, closedHeading: ReorderStyle(targetedGroupBackgroundColor: color))
                closed = view
                return view
            }
            defer { list.close() }
            list.wait("both headings are there") { list.state.headings.headingFrames.count == 2 }
            list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 290, y: 174))
            // The heading is told a frame after the background is there.
            try await list.runDelayedWork()
            #expect(list.state.highlight == CGRect(x: 0, y: 156, width: 300, height: 36) && closed?.told.isTargeted == true)
            let pixel = Pixel(100, 174, of: list.renderedImage())
            switch color {
            case nil: #expect(pixel.blue < 0.97 && pixel.green > 0.97, "tinted as before")
            case Color.clear: #expect(pixel.isWhite, "the heading as it is")
            default: #expect(pixel.isBlue)
            }
            list.drop(.zero)
        }

        @Test func thePulseAroundAHeadingHasTheLookOfThatHeading() async throws {
            let model = ListModel([ItemGroup(id: 0, items: (0..<3).map { Item(id: $0) }), ItemGroup(id: 1, items: [Item(id: 100)])])
            let list = HiddenWindowList(model) { ClosedStyledList(model: $0, state: $1, closedHeading: ReorderStyle(dropPulseColor: cyan, dropPulseCornerRadius: 12), showsDropPulse: true) }
            defer { list.close() }
            list.wait("both headings are there") { list.state.headings.headingFrames.count == 2 }
            let stage = try #require(list.state.overlay)
            list.hold(from: CGPoint(x: 40, y: 96), at: CGPoint(x: 40, y: 174))
            list.drop(CGPoint(x: 40, y: 174))
            try await list.waitForDelayedWork("the pulse is there") { !stage.startedPulses.isEmpty }
            #expect(model.moves.count == 1 && stage.startedPulseLooks.last.map { components($0.color) } == [0, 1, 1, 1])
            #expect(stage.startedPulseLooks.last?.cornerRadius == 12)
        }

        // MARK: The pulse

        /// Light or dark as the list is, and no rounder than half of a low row.
        @Test(arguments: [NSAppearance.Name.aqua, .darkAqua], [40, 16] as [CGFloat])
        func thePulseHasTheAppsColorAndCorners(name: NSAppearance.Name, height: CGFloat) throws {
            let color = Color(nsColor: NSColor(name: nil) {
                $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1) : NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
            })
            let list = styledList(oneGroup(5, height: height), ReorderStyle(dropPulseColor: color, dropPulseCornerRadius: 12))
            defer { list.close() }
            let stage = try #require(list.state.overlay)
            stage.appearance = NSAppearance(named: name)
            list.waitUntilStill()
            // Looked at before it is drawn: a window that is not shown throws its animations away.
            CATransaction.begin()
            defer { CATransaction.commit() }
            list.state.startPulse(around: 2, since: CACurrentMediaTime())
            let band = try #require(stage.layer?.sublayers?.first?.sublayers?.first)
            let pulse = try #require(band.animation(forKey: "pulse") as? CAAnimationGroup)
            let corner = try #require(pulse.animations?.lazy.compactMap { $0 as? CABasicAnimation }.first { $0.keyPath == "cornerRadius" })
            #expect(try components(#require(band.borderColor)) == (name == .darkAqua ? [1, 0, 0, 1] : [0, 0, 1, 1]))
            // At the row, and the band's own width more.
            let own = min(12, height / 2)
            #expect(corner.fromValue as? CGFloat == own + 2 && corner.toValue as? CGFloat == own + 12)
        }

        // MARK: While held, and after it

        @Test func aNewLookWhileHeldIsSeen() {
            let app = StyleOfApp()
            let list = HiddenWindowList(withEmptyGroup()) { ListOfTheApp(app: app, model: $0, state: $1) }
            defer { list.close() }
            let beforeItem2 = CGPoint(x: 290, y: 130), inEmptyGroup = CGPoint(x: 290, y: 208), start = CGPoint(x: 40, y: 96)
            list.hold(from: start, at: beforeItem2)
            list.waitUntilStill()
            #expect(pixelRows(column: 100, of: list.renderedImage()) { $0.isGreen } == [115, 116])
            list.model.rowEvaluationCount = 0
            list.state.rowEvaluationCount = 0
            app.style = ReorderStyle(dropLineColor: blue, dropLineThickness: 6, heldRowOpacityInList: 0.2, targetedGroupBackgroundColor: cyan)
            list.waitUntilStill()
            var picture = list.renderedImage()
            #expect(pixelRows(column: 100, of: picture) { $0.isBlue } == Array(113..<119))
            #expect(abs(Pixel(100, 96, of: picture).alpha - 0.2) < 0.03)
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 1, "the wrapper of the held row alone")
            list.hold(from: start, at: inEmptyGroup)
            list.waitUntilStill()
            #expect(Pixel(100, 208, of: list.renderedImage()).isCyan)
            // Back to nothing set, over the same place.
            app.style = ReorderStyle()
            list.waitUntilStill()
            picture = list.renderedImage()
            #expect(abs(Pixel(100, 208, of: picture).alpha - 0.15) < 0.02 && abs(Pixel(100, 96, of: picture).alpha - 0.4) < 0.03)
            list.drop(.zero)
        }

        enum End: CaseIterable, Sendable { case drop, escape, releaseOutside }

        @Test(arguments: End.allCases) func theLookIsGoneAfterEveryEnd(end: End) {
            let list = styledList(.twentyGroupsOf500(), ReorderStyle(dropLineColor: blue, dropLineThickness: 6, heldRowOpacityInList: 0.2))
            defer { list.close() }
            list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 100))
            list.waitUntilStill()
            let held = list.renderedImage()
            #expect(!pixelRows(column: 200, of: held) { $0.isBlue }.isEmpty && Pixel(290, 255, of: held).alpha < 0.3 && list.state.targetLook != nil)
            switch end {
            case .drop: list.drop(CGPoint(x: 40, y: 100))
            case .escape: list.state.cancel()
            case .releaseOutside: list.drop(CGPoint(x: -10, y: -10))
            }
            // The first picture after the end.
            list.turn()
            let picture = list.renderedImage()
            #expect(pixelRows(column: 200, of: picture) { $0.isBlue }.isEmpty)
            #expect(pixelRows(column: 290, of: picture) { $0.alpha < 0.99 }.isEmpty, "no row is left dimmed")
            #expect(list.state.line == nil && list.state.targetLook == nil && list.state.visibleYRangeOfLine == nil)
            #expect(list.model.moves.count == (end == .drop ? 1 : 0))
        }

        // MARK: What a look costs

        /// The app updates the view around its list, with its colors made anew each time, also while an item is held.
        @Test(arguments: StylePlace.allCases, ColorKind.allCases) private func aLookEvaluatesNoRow(place: StylePlace, colorKind: ColorKind) {
            let app = StyleOfApp()
            let list = HiddenWindowList(.twentyGroupsOf500()) { UpdatedList(app: app, model: $0, state: $1, place: place, colorKind: colorKind) }
            defer { list.close() }
            #expect(list.model.rowEvaluationCount > 0, "rows are counted in this list")
            func update() {
                for _ in 0..<10 {
                    app.updateCount += 1
                    list.waitUntilStill(1)
                }
            }
            list.model.rowEvaluationCount = 0
            list.state.rowEvaluationCount = 0
            update()
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 0)
            list.hold(from: pointInItem5, at: pointInItem5)
            list.waitUntilStill()
            for y in 0..<50 { list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 250 - CGFloat(y) * 4)); list.waitUntilStill(1) }
            update()
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 1, "the wrapper of the held row, to dim it")
            list.hold(from: pointInItem5, at: CGPoint(x: 40, y: 100))
            app.isSecondColor = true
            app.heldRowOpacity = 0.6
            list.waitUntilStill()
            #expect(list.model.rowEvaluationCount == 0 && list.state.rowEvaluationCount == 2, "the same wrapper, for the new opacity")
            let picture = list.renderedImage()
            #expect(pixelRows(column: 200, of: picture) { $0.isCyan }.count >= 5 && abs(Pixel(290, 255, of: picture).alpha - 0.6) < 0.03, "the look is there")
            list.drop(CGPoint(x: 40, y: 100))
            list.waitUntilStill()
            #expect(list.model.moves.count == 1 && list.model.rowEvaluationCount <= 1 && list.state.rowEvaluationCount == 3)
        }

        // MARK: Numbers that would break a standard

        @Test func valuesOutOfRangeAreHeld() {
            let look = ReorderLook()
            for (given, held) in [(0.0, 1.0), (-5, 1), (.nan, 1), (.infinity, 1), (0.5, 1), (7, 7)] as [(CGFloat, CGFloat)] {
                look.set(ReorderStyle(dropLineThickness: given))
                #expect(look.dropLineThickness == held, "\(given)")
            }
            for (given, held) in [(-1.0, 0.0), (1.5, 1), (0.3, 0.3)] {
                look.set(ReorderStyle(heldRowOpacityInList: given))
                #expect(look.heldRowOpacityInList == held, "\(given)")
            }
            look.set(ReorderStyle(heldRowOpacityInList: .nan))
            #expect(look.heldRowOpacityInList == nil)
            for (given, held) in [(-3.0, 0.0), (.nan, 0), (40, 40)] as [(CGFloat, CGFloat)] {
                look.set(ReorderStyle(targetedGroupBackgroundCornerRadius: given, dropPulseCornerRadius: given))
                #expect(look.targetedGroupBackgroundCornerRadius == held && look.dropPulseCornerRadius == held, "\(given)")
            }
        }
    }
}
