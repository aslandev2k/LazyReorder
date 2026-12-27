import AppKit

/// Items that go to other groups of a list, empty ones among them.
extension CheckRun {
    func checkGroups() async throws {
        try await checkEmptyFirst()
        try await checkEmptyInARow()
        try await checkEmptyLastAndHeading()
        try await checkEmptied()
        try await checkMovedOn()
        try await checkPinnedHeading()
    }

    private static let x: CGFloat = 40
    /// A row is taken this far below its upper edge. So the picture hides only what is below the pointer.
    private static let grip: CGFloat = 3

    private func show(_ id: String, marked: Int) async throws -> CheckList {
        guard let demoCase = DemoCase.all.first(where: { $0.id == id }) else { throw RunFailure("there is no case \(id)") }
        var look = demoCase.look
        look.hasPulse = false
        return try await show(demoCase.lists, marked: marked, look: look)
    }

    // MARK: Empty groups

    private func checkEmptyFirst() async throws {
        let name = "the first group is empty", list = try await show("empty-first", marked: 2)
        try await dropIntoEmpty(list, 2, group: 0, name)
        // And out again: then the group is as it was.
        try await drop(list, 2, on: .above(7), "\(name), out of it again")
        let space = list.space(of: 0)
        check("\(name) again, as high as before", space?.height == GroupLayout.clearHeight, seen: "\(words(space))", wanted: "\(GroupLayout.clearHeight) high")
    }

    private func checkEmptyInARow() async throws {
        let name = "two empty groups in a row", list = try await show("empty-in-a-row", marked: 1), hand = list.hand
        guard let start = list.row(of: 1), let first = list.space(of: 1) else { throw RunFailure("the list is another one") }
        try await hand.drag(from: Self.grab(start), to: Self.over(first))
        try await checkArea("\(name), over the first one", list, first, at: Self.over(first))
        guard let second = list.space(of: 2) else { return await hand.abort() }
        try await hand.move(to: Self.over(second))
        try await letGoInEmpty(list, 1, group: 2, "\(name), over the second one")
    }

    private func checkEmptyLastAndHeading() async throws {
        let name = "the last group is empty and says so", list = try await show("empty-last", marked: 3)
        guard let space = list.space(of: 2) else { throw RunFailure("the list is another one") }
        check("\(name): its text is seen", list.hasText(in: space) == true, seen: "\(words(space))", wanted: "text there")
        try await dropIntoEmpty(list, 3, group: 2, name)

        // The heading of Group 2: no group takes it, its halves mean the ones above and below.
        try await drop(list, 3, on: .heading(1, isUpper: true), "the upper half of a heading")
        try await drop(list, 3, on: .heading(1, isUpper: false), "the lower half of a heading")
    }

    /// The only item of a group leaves it.
    private func checkEmptied() async throws {
        func rows(_ ids: Range<Int>, group: Int) -> DemoGroup {
            DemoGroup(id: group, name: "Group \(group + 1)", items: ids.map { DemoItem(id: $0, height: DemoHeights.same.height(of: $0), hue: DemoItem.hue(of: $0)) })
        }
        let look = DemoLook(hasSecondList: false, hasPulse: false, hasEmptyText: true)
        let name = "a group that is emptied", list = try await show(DemoLists(long: [rows(0..<1, group: 0), rows(1..<5, group: 1)], short: []), marked: 0, look: look)
        guard let row = list.row(of: 0) else { throw RunFailure("the list is another one") }
        check("\(name): with an item in it there is no text", list.hasText(in: PixelRange(top: row.bottom + 1, bottom: row.bottom + 3)) == false, seen: "none", wanted: "none")
        try await drop(list, 0, on: .above(3), name)
        guard let space = list.space(of: 0) else { return }
        check("\(name) shows its empty view", list.hasText(in: space) == true, seen: words(space), wanted: "text there")
        try await dropIntoEmpty(list, 0, group: 0, "\(name) takes the item back")
    }

    // MARK: A row that goes on

    /// The row of the item stays the same one: its text field keeps the focus and what was typed.
    private func checkMovedOn() async throws {
        func rows(_ ids: Range<Int>, group: Int) -> DemoGroup {
            DemoGroup(id: group, name: "Group \(group + 1)", items: ids.map { DemoItem(id: $0, height: DemoHeights.same.height(of: $0), hue: DemoItem.hue(of: $0)) })
        }
        let look = DemoLook(rows: .controls, hasSecondList: false, hasPulse: false), item = 1, text = "kept"
        let list = try await show(DemoLists(long: [rows(0..<3, group: 0), rows(3..<6, group: 1), rows(6..<6, group: 2), rows(6..<9, group: 3)], short: []), marked: item, look: look)
        guard let field = list.field(of: item) else { throw RunFailure("the row has no text field") }
        guard list.window.makeFirstResponder(field), let editor = list.window.firstResponder as? NSTextView else { throw RunFailure("the text field does not take the focus") }
        editor.insertText(text, replacementRange: editor.selectedRange())
        try await RunApp.wait("the text is in the field", limit: 2) { field.stringValue == text || editor.string == text }
        func checkField(_ name: String) {
            let now = list.field(of: item), focused = (list.window.firstResponder as? NSTextView)?.delegate as? NSTextField
            let isKept = now === field && focused === field && (list.window.firstResponder as? NSTextView)?.string == text
            check("\(name): the field keeps the focus and its text", isKept, seen: "\(now === field ? "the same field" : "another field"), \(focused === field ? "focused" : "not focused"), \(now?.stringValue ?? "none")", wanted: "the same field, focused, \(text)")
        }
        for (name, place) in [("an item goes to another group", Place.above(4)), ("then into an empty one", .empty(2)), ("then on to the next", .above(7))] {
            if case .empty(let group) = place { try await dropIntoEmpty(list, item, group: group, name) } else { try await drop(list, item, on: place, name) }
            checkField(name)
        }
        // Its text is its own: the field is not left behind in the other groups.
        let others = list.model.long.flatMap(\.items).map(\.id).filter { $0 != item }.compactMap { list.field(of: $0)?.stringValue }
        check("no other row has the text", others.count == 8 && !others.contains(text), seen: "\(others.filter { $0 == text }.count) of \(others.count)", wanted: "0 of 8")
    }

    // MARK: A heading that stays in view

    /// Scrolled by 200 the first heading lies over item 4, and item 5 is right below it. The app has turned scrolling
    /// off, so the list stands while the pointer is near its top.
    private func checkPinnedHeading() async throws {
        let name = "a heading that stays in view"
        var list = try await showPinned(marked: 4)
        let onHeading = CGPoint(x: Self.x, y: 12), below = CGPoint(x: Self.x, y: 250), row = CGPoint(x: Self.x, y: 70)
        // First what shows that a press can take a row here at all.
        try await list.hand.drag(from: row, to: below)
        _ = try await list.isStill()
        var look = try await list.look()
        check("\(name): a press right below it takes the row", look.line != nil, seen: "line \(look.line.map { "\($0)" } ?? "none")", wanted: "a line")
        try await list.hand.move(to: row)
        _ = try await list.hand.letGo(at: row)
        _ = try await list.isStill()
        try await list.hand.drag(from: onHeading, to: below)
        _ = try await list.isStill()
        look = try await list.look()
        check(
            "\(name): a press on it takes nothing", look.line == nil && look.marked.isEmpty && look.dimmed.isEmpty,
            seen: "line \(look.line.map { "\($0)" } ?? "none"), item 4 at \(look.marked.map(words)) in list at \(look.place)", wanted: "no line, item 4 hidden"
        )
        _ = try await list.hand.letGo(at: below)
        _ = try await list.isStill()
        check("\(name): and moves nothing", list.model.calls.isEmpty, seen: "\(list.model.calls.count)", wanted: "0")

        // Item 10, at 236 to 275, onto the heading.
        list = try await showPinned(marked: 10)
        let line = Int(DemoGroup.headingHeight) + 1
        try await list.hand.drag(from: Self.grab(PixelRange(top: 236, bottom: 275)), to: onHeading)
        let (held, count) = try await list.look(heldAt: onHeading, grip: Self.grip)
        check(
            "\(name): over it the line is right below it", held.line.map { abs($0 - CGFloat(line)) <= 1.5 } ?? false,
            seen: "line \(held.line.map { "\($0)" } ?? "none") in look \(count)", wanted: "line \(line)"
        )
        try await letGo(list, 10, at: onHeading, group: 0, before: 5, name, row: PixelRange(top: 36, bottom: 75))
    }

    private func showPinned(marked: Int) async throws -> CheckList {
        guard let demoCase = DemoCase.all.first(where: { $0.id == "pinned-headings" }) else { throw RunFailure("there is no case pinned-headings") }
        var look = demoCase.look
        look.hasPulse = false
        let model = DemoModel(lists: demoCase.lists, way: .library, markedItem: marked, look: look)
        model.showsScrollers = false
        let list = try await show(model) { CheckList.content($0).scrollDisabled(true) }
        guard let scroller = list.scroller else { throw RunFailure("there is no list") }
        scroller.contentView.scroll(to: CGPoint(x: 0, y: 200))
        scroller.reflectScrolledClipView(scroller.contentView)
        guard try await list.isStill(), list.place == 200 else { throw RunFailure("the list does not stand at 200") }
        return list
    }

    // MARK: Drops

    private enum Place {
        /// The upper half of the row of an item.
        case above(Int)
        case heading(Int, isUpper: Bool)
        case empty(Int)
    }

    private static func grab(_ row: PixelRange) -> CGPoint { CGPoint(x: x, y: CGFloat(row.top) + grip) }
    /// Low in the space, so that what is above the picture is seen.
    private static func over(_ space: PixelRange) -> CGPoint { CGPoint(x: x, y: CGFloat(space.bottom) - 3) }

    /// Drags an item to a place beside a row, looks at the line, lets go and looks at the first frame.
    private func drop(_ list: CheckList, _ item: Int, on place: Place, _ name: String) async throws {
        let groups = list.model.long
        guard let start = list.row(of: item) else { throw RunFailure("\(name): there is no item \(item)") }
        let point: CGPoint, line: Int, group: Int, before: Int?
        switch place {
        case .above(let next):
            guard let row = list.row(of: next), let own = groups.first(where: { $0.items.contains { $0.id == next } }) else { throw RunFailure("\(name): there is no item \(next)") }
            (point, line, group, before) = (CGPoint(x: Self.x, y: CGFloat(row.top) + 10), row.top, own.id, next)
        case .heading(let below, let isUpper):
            guard let index = groups.firstIndex(where: { $0.id == below }), index > 0, let next = groups[index].items.first, let row = list.row(of: next.id) else { throw RunFailure("\(name): there is no heading \(below)") }
            let top = row.top - Int(DemoGroup.headingHeight)
            (point, line, group, before) = isUpper
                ? (CGPoint(x: Self.x, y: CGFloat(top) + 9), top, groups[index - 1].id, nil)
                : (CGPoint(x: Self.x, y: CGFloat(row.top) - 9), row.top, below, next.id)
        case .empty: throw RunFailure("\(name): not beside a row")
        }
        // Before the drag: the list forgets the last landing in a turn of its own.
        list.model.calls = []
        try await list.hand.drag(from: Self.grab(start), to: point)
        let (look, count) = try await list.look(heldAt: point, grip: Self.grip)
        check(
            "\(name): the line is there, and no background", look.line.map { abs($0 - CGFloat(line)) <= 1.5 } ?? false && look.areas.isEmpty,
            seen: "line \(look.line.map { "\($0)" } ?? "none"), background \(look.areas.map(words)) in look \(count)", wanted: "line \(line), no background"
        )
        try await letGo(list, item, at: point, group: group, before: before, name)
    }

    private func dropIntoEmpty(_ list: CheckList, _ item: Int, group: Int, _ name: String) async throws {
        guard let start = list.row(of: item), let space = list.space(of: group) else { throw RunFailure("\(name): the list is another one") }
        list.model.calls = []
        try await list.hand.drag(from: Self.grab(start), to: Self.over(space))
        try await letGoInEmpty(list, item, group: group, name)
    }

    private func letGoInEmpty(_ list: CheckList, _ item: Int, group: Int, _ name: String) async throws {
        guard let space = list.space(of: group) else { throw RunFailure("\(name): the group is not empty") }
        try await checkArea(name, list, space, at: Self.over(space))
        try await letGo(list, item, at: Self.over(space), group: group, before: nil, name)
    }

    /// The background of one group, as far as the picture does not hide it, and no line.
    private func checkArea(_ name: String, _ list: CheckList, _ space: PixelRange, at point: CGPoint) async throws {
        let (look, count) = try await list.look(heldAt: point, grip: Self.grip), end = Int(point.y - Self.grip) - 1
        let isRight = look.areas.count == 1 && look.areas.first.map { abs($0.top - space.top) <= 1 && abs($0.bottom - end) <= 1 } ?? false
        check(
            "\(name): it changes its background, and there is no line", isRight && look.line == nil,
            seen: "background \(look.areas.map(words)), line \(look.line.map { "\($0)" } ?? "none") in look \(count)", wanted: "\(space.top) to \(end), no line"
        )
    }

    /// - Parameter row: where the item is to be seen then. `nil`: where the heights of the list say.
    private func letGo(_ list: CheckList, _ item: Int, at point: CGPoint, group: Int, before: Int?, _ name: String, row wanted: PixelRange? = nil) async throws {
        _ = try await list.hand.letGo(at: point)
        guard try await check("\(name): the app is told once", within: 2, wanted: "1", { list.model.calls.count == 1 }, seen: { "\(list.model.calls.count)" }) else { return }
        let call = list.model.calls[0]
        func words(_ group: Int, _ before: Int?) -> String { "Group \(group + 1), \(before.map { "before Item \($0)" } ?? "at the end")" }
        check("\(name): it goes there", call.item == item && call.group == group && call.before == before, seen: words(call.group, call.before), wanted: words(group, before))
        try await RunApp.wait("the first frame after the drop is read", limit: 2) { list.landing != nil }
        guard let row = wanted ?? list.row(of: item) else { throw RunFailure("\(name): the item is gone") }
        func isRight(_ look: CheckList.Look?) -> Bool {
            guard let look, let first = look.marked.first, let last = look.marked.last else { return false }
            // A control in the row may cut it in two.
            return first.top == row.top && last.bottom == row.bottom && look.line == nil && look.areas.isEmpty && look.dimmed.isEmpty
        }
        func words(_ look: CheckList.Look?) -> String { look.map { "\($0.marked.map(self.words)), line \($0.line.map { "\($0)" } ?? "none"), background \($0.areas.map(self.words))" } ?? "nothing" }
        check("\(name): the first frame shows it", isRight(list.landing), seen: words(list.landing), wanted: "\(self.words(row)), nothing else")
        _ = try await list.isStill()
        let look = try await list.look()
        check("\(name): nothing changes after that", isRight(look) && list.model.calls.count == 1, seen: words(look), wanted: "\(self.words(row)), nothing else")
    }

    private func words(_ range: PixelRange) -> String { "\(range.top) to \(range.bottom)" }
    private func words(_ range: PixelRange?) -> String { range.map(words) ?? "none" }
}

/// Where the rows and the empty groups of a list belong, worked out from the heights alone.
nonisolated struct GroupLayout {
    /// What an empty group shows when the app gives nothing.
    static let clearHeight = 32
    private(set) var rows: [Int: PixelRange] = [:]
    private(set) var spaces: [Int: PixelRange] = [:]

    init(_ groups: [DemoGroup], emptyHeight: Int) {
        var y = 0
        func range(_ height: Int) -> PixelRange { PixelRange(top: y, bottom: y + height - 1) }
        for group in groups {
            y += Int(DemoGroup.headingHeight)
            if group.items.isEmpty { spaces[group.id] = range(emptyHeight); y += emptyHeight }
            for item in group.items { rows[item.id] = range(Int(item.height)); y += Int(item.height) }
        }
    }
}

extension CheckList {
    /// The text of the demo, 16 high with a space of 12 above and below.
    private static let textHeight = 40

    private var layout: GroupLayout { GroupLayout(model.long, emptyHeight: model.look.hasEmptyText ? Self.textHeight : GroupLayout.clearHeight) }
    func row(of item: Int) -> PixelRange? { layout.rows[item] }
    /// `nil`: the group has items.
    func space(of group: Int) -> PixelRange? { layout.spaces[group] }

    /// The text field in the row of an item.
    func field(of item: Int) -> NSTextField? {
        func all(_ view: NSView) -> [NSTextField] { ((view as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? []) + view.subviews.flatMap(all) }
        guard let row = row(of: item) else { return nil }
        return all(view).first { field in
            let place = view.convert(field.bounds, from: field), y = view.isFlipped ? place.midY : view.bounds.height - place.midY
            return y >= CGFloat(row.top) && y <= CGFloat(row.bottom)
        }
    }

    /// Whether something is drawn at the left of these lines, where a text would be. `nil`: the window can't be read.
    func hasText(in lines: PixelRange) -> Bool? {
        let area = CGRect(x: 0, y: CGFloat(lines.top), width: view.bounds.width, height: CGFloat(lines.height))
        let place = view.isFlipped ? area : CGRect(x: 0, y: view.bounds.height - area.maxY, width: area.width, height: area.height)
        guard let picture = view.bitmapImageRepForCachingDisplay(in: place) else { return nil }
        view.cacheDisplay(in: place, to: picture)
        let scale = CGFloat(picture.pixelsWide) / area.width
        func light(_ x: Int, _ y: Int) -> CGFloat { picture.colorAt(x: x, y: y).map { ($0.redComponent + $0.greenComponent + $0.blueComponent) / 3 * $0.alphaComponent } ?? 0 }
        let empty = light(picture.pixelsWide - 4, picture.pixelsHigh / 2)
        for y in 0..<picture.pixelsHigh { for x in Int(12 * scale)..<Int(140 * scale) where abs(light(x, y) - empty) > 0.15 { return true } }
        return false
    }
}
