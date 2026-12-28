import AppKit
import SwiftUI
import Testing
@testable import LazyReorder

/// What an app may put around the picture of the row.
private enum Decoration: CaseIterable, Sendable {
    case none, padding, slightlyLarger, twiceAsLarge, turned, allAtOnce
}

private struct DecoratedRowPicture: View {
    let decoration: Decoration
    let rowPicture: LazyReorderHeldRowPicture

    var body: some View {
        switch decoration {
        case .none: rowPicture
        case .padding: rowPicture.padding(.leading, 13).padding(.top, 9)
        case .slightlyLarger: rowPicture.scaleEffect(1.03)
        case .twiceAsLarge: rowPicture.scaleEffect(2)
        case .turned: rowPicture.rotationEffect(.degrees(5))
        case .allAtOnce: rowPicture.scaleEffect(1.1).rotationEffect(.degrees(-4)).padding(7).opacity(0.9)
        }
    }
}

/// What the app changes around its list and in its preview.
@Observable private final class AppSettings {
    var isEnabled = true
    var hasMorePadding = false
    var badgeColor = Color(red: 1, green: 0, blue: 1)
    var font = Font.title
    var tint = Color(red: 0, green: 1, blue: 0)
    var colorScheme = ColorScheme.light
    var direction = LayoutDirection.leftToRight
    @ObservationIgnored var closureCount = 0
    @ObservationIgnored var bodyCount = 0
}

/// White rows of 40. Item 5, at 200 to 240, has a blue dot whose middle is 60 from the left and 14 from its top.
private struct DottedList<Preview: View>: View {
    let model: ListModel, state: DragState<Int, Int>, settings: AppSettings
    var preview: ((Item) -> Preview)?
    var previewWithRowPicture: ((Item, LazyReorderHeldRowPicture) -> Preview)?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.groups) { group in
                    LazyReorderForEach(group.items, in: group.id) { item in
                        Color.white.frame(height: 40).overlay(alignment: .topLeading) {
                            if item.id == 5 { Color(red: 0, green: 0, blue: 1).frame(width: 4, height: 4).offset(x: 58, y: 12) }
                        }
                    }
                }
            }
        }
        .scrollIndicators(.never)
        .modifier(ReorderContainer<Item, Int, Preview>(
            groupIDs: model.groups.map(\.id), isEnabled: settings.isEnabled, showsDropPulse: false,
            move: { model.moves.append($0); model.onMove(model, $0) }, preview: preview, previewWithRowPicture: previewWithRowPicture, state: state
        ))
        .tint(settings.tint)
        .environment(\.layoutDirection, settings.direction)
    }
}

private func oneGroup(_ count: Int = 30) -> ListModel { ListModel([ItemGroup(id: 0, items: (0..<count).map { Item(id: $0) })]) }

private func dottedList<Preview: View>(
    _ model: ListModel = oneGroup(), settings: AppSettings = AppSettings(),
    @ViewBuilder preview: @escaping (Item, LazyReorderHeldRowPicture) -> Preview
) -> HiddenWindowList {
    HiddenWindowList(model) { DottedList(model: $0, state: $1, settings: settings, previewWithRowPicture: preview) }
}

private func decoratedList(_ decoration: Decoration, _ model: ListModel = oneGroup(), settings: AppSettings = AppSettings()) -> HiddenWindowList {
    dottedList(model, settings: settings) { _, rowPicture in DecoratedRowPicture(decoration: decoration, rowPicture: rowPicture) }
}

/// The dot of item 5 in the row and so in its picture, where the tests take it.
private let dot = CGPoint(x: 60, y: 214)
/// The same where text runs from right to left: the row is the other way round.
private let mirroredDot = CGPoint(x: 240, y: 214)

extension HiddenWindowList {
    /// As `hold`, with a preview of the app's own that is given the picture of the row.
    fileprivate func holdRowPicture(from start: CGPoint, at end: CGPoint) {
        for _ in 0..<2 { state.drag(from: start, to: end, takesPicture: true, appDrawsPreview: true) }
        waitUntilStill(3)
    }

    /// The middle of what is seen in a color, in points. `nil`: none of it is seen.
    /// - Parameter height: only what is above this is looked at.
    fileprivate func middle(of isIn: (NSColor) -> Bool, in picture: NSBitmapImageRep? = nil, above height: Int? = nil) -> CGPoint? {
        let picture = picture ?? renderedImage()
        var x: CGFloat = 0, y: CGFloat = 0, count: CGFloat = 0
        for row in 0..<(height ?? picture.pixelsHigh) {
            for column in 0..<picture.pixelsWide where picture.colorAt(x: column, y: row).map(isIn) == true {
                x += CGFloat(column) + 0.5
                y += CGFloat(row) + 0.5
                count += 1
            }
        }
        return count == 0 ? nil : CGPoint(x: x / count, y: y / count)
    }

    /// The dot that is not dimmed: that of the dimmed row is left out.
    fileprivate func middleOfBlue(in picture: NSBitmapImageRep? = nil, above height: Int? = nil) -> CGPoint? { middle(of: isBlue, in: picture, above: height) }

    fileprivate func color(at point: CGPoint, in picture: NSBitmapImageRep) throws -> NSColor {
        try #require(picture.colorAt(x: Int(point.x), y: Int(point.y)))
    }
}

private func isBlue(_ color: NSColor) -> Bool { color.blueComponent > 0.8 && color.redComponent < 0.3 && color.greenComponent < 0.3 }

private func isNear(_ point: CGPoint?, _ wanted: CGPoint) -> Bool { point.map { abs($0.x - wanted.x) <= 1 && abs($0.y - wanted.y) <= 1 } ?? false }

private func differingPixels(_ one: NSBitmapImageRep, _ other: NSBitmapImageRep) -> Int {
    var count = 0
    for y in 0..<one.pixelsHigh {
        for x in 0..<one.pixelsWide where one.colorAt(x: x, y: y) != other.colorAt(x: x, y: y) { count += 1 }
    }
    return count
}

extension HiddenWindowListTests {
    /// The picture of the row with a look of the app's own around it.
    @Suite struct DecoratedPictureTests {
        @Test(arguments: Decoration.allCases, [LayoutDirection.leftToRight, .rightToLeft])
        fileprivate func aDecoratedPictureIsHeldWhereTheRowWasTaken(decoration: Decoration, direction: LayoutDirection) {
            let settings = AppSettings()
            settings.direction = direction
            let list = decoratedList(decoration, settings: settings)
            defer { list.close() }
            let pointer = CGPoint(x: 150, y: 90), taken = direction == .leftToRight ? dot : mirroredDot
            list.state.drag(from: taken, to: pointer, takesPicture: true, appDrawsPreview: true)
            // In the first frame of the picture, before anything else runs. The row is not dimmed yet: below it.
            list.view.layoutSubtreeIfNeeded()
            let first = list.middleOfBlue(above: 180)
            #expect(isNear(first, pointer), "\(first as Any)")
            list.state.drag(from: taken, to: CGPoint(x: 120, y: 330), takesPicture: true, appDrawsPreview: true)
            list.waitUntilStill(3)
            let next = list.middleOfBlue()
            #expect(isNear(next, CGPoint(x: 120, y: 330)), "\(next as Any)")
        }

        @Test func aPictureWithNothingAddedLooksLikeTheRow() {
            let layered = HiddenWindowList(oneGroup()) { DottedList<EmptyView>(model: $0, state: $1, settings: AppSettings()) }
            let decorated = decoratedList(.none)
            defer { layered.close(); decorated.close() }
            let pointer = CGPoint(x: 150, y: 90)
            layered.hold(from: dot, at: pointer)
            layered.waitUntilStill(3)
            decorated.holdRowPicture(from: dot, at: pointer)
            #expect(layered.state.overlay?.shownPictureLayer != nil && decorated.state.overlay?.shownPictureLayer == nil)
            #expect(isNear(decorated.middleOfBlue(), pointer))
            #expect(differingPixels(layered.renderedImage(), decorated.renderedImage()) == 0)
        }

        /// A list of 200 in a view of 300: what the shadow reaches beside it is seen.
        @Test func theShadowReachesPastThePictureAndTheList() throws {
            func list(hasShadow: Bool) -> HiddenWindowList {
                HiddenWindowList(oneGroup()) { model, state in
                    DottedList(model: model, state: state, settings: AppSettings(), previewWithRowPicture: { _, rowPicture in
                        rowPicture.shadow(color: hasShadow ? .black : .clear, radius: 8)
                    })
                    .frame(width: 200).frame(width: 300, height: 400).background(.white)
                }
            }
            // Beside the list, and above the picture.
            let taken = CGPoint(x: 100, y: 214), pointer = CGPoint(x: 100, y: 94), beside = [CGPoint(x: 47, y: 100), CGPoint(x: 253, y: 100), CGPoint(x: 150, y: 77)]
            for hasShadow in [false, true] {
                let list = list(hasShadow: hasShadow)
                defer { list.close() }
                list.holdRowPicture(from: taken, at: pointer)
                #expect(list.state.heldItemID == 5)
                let picture = list.renderedImage()
                for point in beside {
                    let color = try list.color(at: point, in: picture)
                    #expect((color.redComponent < 0.95) == hasShadow, "shadow \(hasShadow) at \(point): \(color)")
                }
            }
        }

        @Test func theLineIsAboveADecoratedPicture() throws {
            let list = dottedList { _, rowPicture in rowPicture.overlay(Color(red: 1, green: 0, blue: 0)).scaleEffect(2) }
            defer { list.close() }
            list.holdRowPicture(from: dot, at: CGPoint(x: 60, y: 94))
            let line = try #require(list.state.line), picture = list.renderedImage()
            // The picture is all around the line.
            for y in [line.minY - 5, line.maxY + 5] {
                let color = try list.color(at: CGPoint(x: 150, y: y), in: picture)
                #expect(color.redComponent > 0.8 && color.greenComponent < 0.4, "at \(y): \(color)")
            }
            let color = try list.color(at: CGPoint(x: 150, y: line.midY), in: picture)
            #expect(color.greenComponent > 0.7 && color.redComponent < 0.6, "\(color)")
        }

        @Test func theItemLandsByThePointerWhateverThePictureIs() {
            var destinations: [LazyReorderPlace<Int, Int>] = []
            for decoration in [Decoration.none, .twiceAsLarge, .padding] {
                let list = decoratedList(decoration)
                defer { list.close() }
                // In the upper half of item 2, near its middle: a few points more would be the lower one.
                list.holdRowPicture(from: dot, at: CGPoint(x: 150, y: 98))
                list.drop(CGPoint(x: 150, y: 98))
                destinations += list.model.moves.map(\.destination)
            }
            #expect(destinations.count == 3 && Set(destinations).count == 1 && destinations.first?.nextItemID == 2, "\(destinations)")
        }

        @Test func aPointerMoveEvaluatesNothingOfThePreview() {
            let settings = AppSettings()
            struct CountedPicture: View {
                let settings: AppSettings
                let rowPicture: LazyReorderHeldRowPicture
                var body: some View {
                    let _ = settings.bodyCount += 1
                    rowPicture.scaleEffect(1.03)
                }
            }
            func check(_ list: HiddenWindowList, takesPicture: Bool, _ middle: () -> CGPoint?) {
                defer { list.close() }
                func drag(_ point: CGPoint) { list.state.drag(from: dot, to: point, takesPicture: takesPicture, appDrawsPreview: true); list.waitUntilStill(2) }
                drag(CGPoint(x: 150, y: 90))
                drag(CGPoint(x: 150, y: 90))
                let closureCount = settings.closureCount, bodyCount = settings.bodyCount
                #expect(closureCount > 0)
                // Over the same half of a row, so that the line stays.
                for step in 1...10 { drag(CGPoint(x: 150 + CGFloat(step) * 7, y: 90 + CGFloat(step % 3))) }
                // The picture has gone along.
                #expect(isNear(middle(), CGPoint(x: 220, y: 91)), "\(middle() as Any)")
                #expect(settings.closureCount == closureCount && settings.bodyCount == bodyCount, "\(settings.closureCount - closureCount), \(settings.bodyCount - bodyCount)")
            }
            let decorated = dottedList(settings: settings) { _, rowPicture in
                settings.closureCount += 1
                return CountedPicture(settings: settings, rowPicture: rowPicture)
            }
            check(decorated, takesPicture: true) { decorated.middleOfBlue() }
            // One of the item alone, too: 20 high and as wide as it says, held at the same part of it as the row was.
            let alone = HiddenWindowList(oneGroup()) { model, state in
                DottedList(model: model, state: state, settings: settings, preview: { _ in
                    settings.closureCount += 1
                    return Color(red: 0, green: 0, blue: 1).frame(width: 20, height: 20)
                })
            }
            // Taken 60 of 300 from the left and 14 of 40 from the top: its middle is 6 right of the pointer and 3 below it.
            check(alone, takesPicture: false) { alone.middleOfBlue().map { CGPoint(x: $0.x - 6, y: $0.y - 3) } }
        }

        private enum End: CaseIterable, Sendable { case drop, escape, turnedOff }

        @Test(arguments: End.allCases) private func aDecoratedPictureIsGoneWithItsShadow(end: End) throws {
            let settings = AppSettings()
            let list = dottedList(settings: settings) { _, rowPicture in rowPicture.shadow(color: .black, radius: 8).scaleEffect(1.03) }
            defer { list.close() }
            let before = list.renderedImage(), pointer = CGPoint(x: 150, y: 90), above = CGPoint(x: 150, y: 68)
            list.holdRowPicture(from: dot, at: pointer)
            // There is something to take away: the picture, and its shadow above it.
            #expect(isNear(list.middleOfBlue(), pointer))
            #expect(try list.color(at: above, in: list.renderedImage()).redComponent < 0.95)
            switch end {
            case .drop: list.drop(pointer)
            case .escape: list.state.cancel()
            case .turnedOff:
                settings.isEnabled = false
                list.wait("the item is let go") { list.state.heldItemID == nil }
            }
            // The first frame after it.
            list.view.layoutSubtreeIfNeeded()
            let first = list.renderedImage()
            list.waitUntilStill()
            #expect(differingPixels(first, list.renderedImage()) == 0)
            #expect(try list.color(at: above, in: first).redComponent > 0.95)
            if end == .drop {
                #expect(list.model.moves.count == 1)
                // Item 5 before item 2: its row, and with it the dot, is at 80 to 120.
                #expect(isNear(list.middleOfBlue(in: first), CGPoint(x: 60, y: 94)), "\(list.middleOfBlue(in: first) as Any)")
            } else {
                #expect(list.model.moves.isEmpty)
                #expect(differingPixels(first, before) == 0)
            }
        }

        /// What the app's parts are given of what is set around the container, as it is told.
        private final class Told { var font: Font?, colorScheme: ColorScheme?, direction: LayoutDirection? }

        private struct Badge: View {
            let settings: AppSettings, badgeColor: Color, told: Told
            @Environment(\.font) private var font
            @Environment(\.colorScheme) private var colorScheme
            @Environment(\.layoutDirection) private var direction

            var body: some View {
                let _ = (told.font, told.colorScheme, told.direction) = (font, colorScheme, direction)
                HStack(spacing: 0) {
                    Rectangle().fill(.tint).frame(width: 20, height: 10)
                    Rectangle().fill(badgeColor).frame(width: 20, height: 10)
                }
            }
        }

        private struct SetAround<Content: View>: View {
            let settings: AppSettings
            let content: Content
            var body: some View {
                content.font(settings.font).environment(\.colorScheme, settings.colorScheme)
            }
        }

        @Test func thePreviewFollowsWhatIsSetAroundTheContainer() throws {
            let settings = AppSettings(), told = Told()
            settings.colorScheme = .dark
            settings.direction = .rightToLeft
            settings.tint = Color(red: 0, green: 1, blue: 1)
            let list = HiddenWindowList(oneGroup()) { model, state in
                SetAround(settings: settings, content: DottedList(model: model, state: state, settings: settings, previewWithRowPicture: { _, rowPicture in
                    // Read here, in the closure.
                    let badgeColor = settings.badgeColor
                    return rowPicture.overlay(alignment: .topTrailing) { Badge(settings: settings, badgeColor: badgeColor, told: told) }
                }))
            }
            defer { list.close() }
            // The picture is all of the view wide, and its row was taken 240 from the left and 14 from the top.
            let pointer = CGPoint(x: 240, y: 90)
            list.holdRowPicture(from: mirroredDot, at: pointer)
            #expect(told.font == .title && told.colorScheme == .dark && told.direction == .rightToLeft)
            /// Which of red, green and blue are strong, at places in the badge.
            func strongComponents(atX places: [CGFloat]) throws -> [[Bool]] {
                let picture = list.renderedImage()
                return try places.map { x in
                    // Below the line, which is at 80.
                    let color = try list.color(at: CGPoint(x: x, y: 84), in: picture)
                    return [color.redComponent, color.greenComponent, color.blueComponent].map { $0 > 0.6 }
                }
            }
            // The top trailing corner is the left one: fuchsia, and the cyan tint right of it.
            let atPress = try strongComponents(atX: [10, 30])
            #expect(atPress == [[true, false, true], [false, true, true]], "\(atPress)")
            #expect(isNear(list.middleOfBlue(), pointer))
            settings.font = .caption
            settings.colorScheme = .light
            settings.direction = .leftToRight
            settings.tint = Color(red: 1, green: 0, blue: 0)
            settings.badgeColor = Color(red: 1, green: 1, blue: 0)
            list.wait("the preview is told") { told.font == .caption && told.colorScheme == .light && told.direction == .leftToRight }
            // Now the right one: the tint, and the yellow of the app's state right of it. The picture is as at the press.
            let afterChange = try strongComponents(atX: [270, 290])
            #expect(afterChange == [[true, false, false], [true, true, false]], "\(afterChange)")
            #expect(isNear(list.middleOfBlue(), pointer), "\(list.middleOfBlue() as Any)")
        }

        /// A preview that takes the picture and leaves it out: none tells where it is drawn, so it is held by its size.
        @Test func aPreviewThatLeavesTheRowPictureOutIsHeldByItsSize() throws {
            let list = dottedList { _, _ in Color(red: 0, green: 0, blue: 1).frame(width: 60, height: 20) }
            defer { list.close() }
            list.holdRowPicture(from: CGPoint(x: 150, y: 220), at: CGPoint(x: 150, y: 90))
            // Taken in the middle of the row, so in the middle of it.
            #expect(isNear(list.middleOfBlue(), CGPoint(x: 150, y: 90)), "\(list.middleOfBlue() as Any)")
            #expect(list.state.grabPointInPreview == nil && list.state.overlay?.shownPictureLayer == nil)
        }

        @Test func ofTwoRowPicturesInAPreviewTheFirstOneIsHeld() {
            // The second one has a yellow dot.
            let list = dottedList { _, rowPicture in
                HStack(spacing: 0) {
                    rowPicture
                    rowPicture.colorInvert()
                }
                .fixedSize()
            }
            defer { list.close() }
            list.holdRowPicture(from: dot, at: CGPoint(x: 150, y: 90))
            #expect(isNear(list.middleOfBlue(), CGPoint(x: 150, y: 90)), "\(list.middleOfBlue() as Any)")
        }

        @Test func theHeldPointStaysAsTheAppChangesItsPreview() {
            let settings = AppSettings()
            let list = dottedList(settings: settings) { _, rowPicture in
                if settings.hasMorePadding { rowPicture.padding(.leading, 40).padding(.top, 20) } else { rowPicture.padding(3) }
            }
            defer { list.close() }
            let pointer = CGPoint(x: 150, y: 90)
            list.holdRowPicture(from: dot, at: pointer)
            #expect(isNear(list.middleOfBlue(), pointer))
            for hasMorePadding in [true, false] {
                settings.hasMorePadding = hasMorePadding
                list.waitUntilStill(3)
                #expect(isNear(list.middleOfBlue(), pointer), "\(hasMorePadding): \(list.middleOfBlue() as Any)")
            }
        }

        /// A press that comes right after a release, before anything is drawn: the preview is not told of no held item in between.
        @Test func aSecondDragIsHeldWhereItsRowWasTaken() {
            let list = decoratedList(.padding)
            defer { list.close() }
            let pointer = CGPoint(x: 150, y: 90)
            list.holdRowPicture(from: dot, at: pointer)
            #expect(isNear(list.middleOfBlue(), pointer))
            // On its own place.
            list.drop(dot)
            for _ in 0..<2 { list.state.drag(from: dot, to: pointer, takesPicture: true, appDrawsPreview: true) }
            list.waitUntilStill(3)
            // The row was still dimmed as its picture was taken, so the dot in it is pale.
            let second = list.middle(of: { $0.blueComponent - $0.redComponent > 0.3 }, above: 180)
            #expect(isNear(second, pointer), "\(second as Any)")
        }

        @Test func theSeenPartOfARowIsHeldWhereItWasTaken() {
            let list = decoratedList(.padding)
            defer { list.close() }
            // Item 5 stands at -10 to 30: its upper 10 points are out of view, its dot is at 4.
            list.scroll(to: 210)
            list.waitUntilStill(3)
            list.holdRowPicture(from: CGPoint(x: 60, y: 4), at: CGPoint(x: 150, y: 90))
            #expect(list.state.heldItemID == 5 && list.state.heldPicture?.rowImageSize == CGSize(width: 300, height: 30), "\(list.state.heldPicture?.rowImageSize as Any)")
            #expect(isNear(list.middleOfBlue(), CGPoint(x: 150, y: 90)), "\(list.middleOfBlue() as Any)")
        }

        @Test func aDecoratedPictureStaysWhenItsRowIsScrolledAway() {
            let list = decoratedList(.slightlyLarger, oneGroup(500))
            defer { list.close() }
            list.holdRowPicture(from: dot, at: CGPoint(x: 150, y: 150))
            list.scroll(to: 4_000)
            list.waitUntilStill(3)
            // Its own row is taken down.
            #expect(list.state.rowRecords[5]?.row == nil)
            #expect(isNear(list.middleOfBlue(), CGPoint(x: 150, y: 150)), "\(list.middleOfBlue() as Any)")
        }

        @Test func aRowPictureThatCouldNotBeTakenIsClearInTheSizeOfTheRow() throws {
            let held = HeldPicture(item: nil, size: CGSize(width: 120, height: 30), grabPoint: .zero, pressNumber: 1, rowImage: nil, rowImageSize: CGSize(width: 120, height: 30), rowImageScale: 2)
            let view = NSHostingView(rootView: LazyReorderHeldRowPicture(held, grabPointDrawn: { _, _ in }, disappeared: { _ in }))
            #expect(view.fittingSize == CGSize(width: 120, height: 30))
            view.frame = CGRect(x: 0, y: 0, width: 120, height: 30)
            let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: picture)
            #expect(picture.colorAt(x: picture.pixelsWide / 2, y: picture.pixelsHigh / 2)?.alphaComponent == 0)
        }

        /// With the mouse events an app gets, so that what the public modifier hands on is what is used.
        @Test func aDecoratedPictureFollowsTheMouse() async throws {
            struct PublicList: View {
                let model: ListModel

                var body: some View {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            LazyReorderForEach(model.groups[0].items, in: 0) { item in
                                Color.white.frame(height: 40).overlay(alignment: .topLeading) {
                                    if item.id == 5 { Color(red: 0, green: 0, blue: 1).frame(width: 4, height: 4).offset(x: 58, y: 12) }
                                }
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .lazyReorderContainer(for: Item.self, in: model.groups.map(\.id), showsDropPulse: false) { move in
                        model.moves.append(move)
                    } preview: { _, rowPicture in
                        rowPicture.shadow(radius: 8).scaleEffect(1.03).opacity(0.9)
                    }
                }
            }
            let window = EventWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 300, height: 400), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let model = oneGroup(), view = NSHostingView(rootView: PublicList(model: model))
            view.sizingOptions = []
            window.contentView = view
            window.orderFrontRegardless()
            defer { window.contentView = nil; window.orderOut(nil) }
            #expect(window.screen == nil)
            /// Where the dot is seen, the one of the dimmed row left out.
            func middleOfBlue() -> CGPoint? {
                guard let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
                view.cacheDisplay(in: view.bounds, to: picture)
                let scale = CGFloat(picture.pixelsWide) / 300
                var x: CGFloat = 0, y: CGFloat = 0, count: CGFloat = 0
                for row in 0..<picture.pixelsHigh {
                    for column in 0..<picture.pixelsWide where picture.colorAt(x: column, y: row).map(isBlue) == true {
                        (x, y, count) = (x + CGFloat(column) + 0.5, y + CGFloat(row) + 0.5, count + 1)
                    }
                }
                return count == 0 ? nil : CGPoint(x: x / count / scale, y: y / count / scale)
            }
            func mouse(_ type: NSEvent.EventType, _ point: CGPoint) throws {
                window.sendEvent(try #require(NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: point.x, y: 400 - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1
                )))
            }
            func waitUntil(_ what: Comment, _ isSo: () -> Bool) async throws {
                try await sleepUntil(what, stillTurns: 3, snapshot: { middleOfBlue().map { [$0.x, $0.y] } }, condition: isSo, turn: view.layoutSubtreeIfNeeded)
            }
            try await waitUntil("the rows are there") { isNear(middleOfBlue(), dot) }
            let pointer = CGPoint(x: 150, y: 90)
            try mouse(.leftMouseDown, dot)
            for point in [CGPoint(x: 80, y: 180), pointer, pointer] {
                try mouse(.leftMouseDragged, point)
                try await waitUntil("the picture follows the mouse") { isNear(middleOfBlue(), point) }
            }
            // With the look the app gave it: a shadow above it, where the list is white.
            let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: picture)
            let scale = picture.pixelsWide / 300
            #expect(try #require(picture.colorAt(x: 150 * scale, y: 72 * scale)).redComponent < 0.99)
            try mouse(.leftMouseUp, pointer)
            try await waitUntil("the picture is gone and the item has moved") { !model.moves.isEmpty && isNear(middleOfBlue(), dot) }
            #expect(model.moves.map(\.destination.nextItemID) == [2])
        }
    }
}
