import SwiftUI

extension View {
    /// Lets the user drag the rows of a ``LazyReorderForEach`` in this view, a list without groups.
    ///
    /// Put it on the `ScrollView`. While an item is held no other item moves: a line shows where it
    /// would land.
    ///
    /// To keep the list from scrolling at its edges while an item is held, put `scrollDisabled` after this: directly
    /// on the `ScrollView`, before this, it is not seen, and the list still scrolls.
    /// `disabled`, too, goes after this: directly on the `ScrollView` it does not stop a drag.
    ///
    /// No list, group or row may be turned or mirrored inside this view, with `rotationEffect` or a negative
    /// `scaleEffect`. What is inside a row may be, a handle too.
    /// - Parameters:
    ///   - item: the type of the items.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - pulse: whether a band in the accent color pulses once around the item on a drop. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is animated in
    ///     that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse.
    ///     When you delete an item while it is held, the drop may come before the view is updated. Then the
    ///     id is not in your data any more, and `apply` changes nothing.
    public func lazyReorderContainer<Item: Identifiable>(
        for item: Item.Type, isEnabled: Bool = true, pulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Void
    ) -> some View where Item.ID: Sendable {
        modifier(ReorderContainer<Item, LazyReorderSingleGroup, EmptyView>(groups: [LazyReorderSingleGroup()], isEnabled: isEnabled, pulse: pulse, move: move, picture: nil))
    }

    /// Lets the user drag the rows of a ``LazyReorderForEach`` in this view, with a picture of your own.
    /// - Parameters:
    ///   - item: the type of the items.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - pulse: whether a band in the accent color pulses once around the item on a drop. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is animated in
    ///     that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse.
    ///     When you delete an item while it is held, the drop may come before the view is updated. Then the
    ///     id is not in your data any more, and `apply` changes nothing.
    ///   - picture: what follows the pointer in place of a picture of the row. It may have any size: it is held at the
    ///     same part of it as the row was, and says nothing about where the item lands. It is offered the size of what is
    ///     seen of the row, so `.frame(maxWidth: .infinity)` makes it as wide. What you set on the rows, such as a font,
    ///     does not reach it: set it here, or around this view.
    public func lazyReorderContainer<Item: Identifiable, Picture: View>(
        for item: Item.Type, isEnabled: Bool = true, pulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, LazyReorderSingleGroup>) -> Void,
        @ViewBuilder picture: @escaping (Item) -> Picture
    ) -> some View where Item.ID: Sendable {
        modifier(ReorderContainer<Item, LazyReorderSingleGroup, Picture>(groups: [LazyReorderSingleGroup()], isEnabled: isEnabled, pulse: pulse, move: move, picture: picture))
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, a list with groups.
    ///
    /// Put it on the `ScrollView`. While an item is held no other item moves: a line shows where it
    /// would land. An empty group shows it by its background: all of the list's, if that holds nothing else.
    /// Padding around the stack counts as something else. For space at the edges use `contentMargins`.
    ///
    /// To move items between lists too, put one container around all of them, such as the `HStack` they are in,
    /// and give it the groups of all. Each list is a `ScrollView` of its own. They must not overlap, as a drawer over a
    /// list would.
    ///
    /// To keep the list from scrolling at its edges while an item is held, put `scrollDisabled` after this: directly
    /// on the `ScrollView`, before this, it is not seen, and the list still scrolls.
    /// `disabled`, too, goes after this: directly on the `ScrollView` it does not stop a drag.
    ///
    /// No list, group or row may be turned or mirrored inside this view, with `rotationEffect` or a negative
    /// `scaleEffect`. What is inside a row may be, a handle too.
    ///
    /// Wrap a heading that stays at the top (`pinnedViews: .sectionHeaders`) in ``LazyReorderHeading``: else a press
    /// or a drop on it means the row under it. Footers that stay in view are not known.
    ///
    /// ```swift
    /// ScrollView {
    ///     LazyVStack {
    ///         ForEach(groups) { group in
    ///             Text(group.title)
    ///             LazyReorderForEach(group.items, in: group.id) { item in Row(item: item) } empty: {
    ///                 Text("No items").frame(maxWidth: .infinity, alignment: .leading)
    ///             }
    ///         }
    ///     }
    /// }
    /// .lazyReorderContainer(for: Item.self, in: groups.map(\.id)) { move in move.apply(to: &groups, items: \.items) }
    /// ```
    /// - Parameters:
    ///   - item: the type of the items.
    ///   - groups: the ids of all groups in the order they are shown, empty ones too, as given to
    ///     ``LazyReorderForEach``. A group that is not among them takes no item and gives none away.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - pulse: whether a band in the accent color pulses once around the item on a drop. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is animated in
    ///     that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse.
    ///     When you delete an item while it is held, the drop may come before the view is updated. Then the
    ///     id is not in your data any more, and `apply` changes nothing.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable>(
        for item: Item.Type, in groups: some RandomAccessCollection<GroupID>, isEnabled: Bool = true, pulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void
    ) -> some View where Item.ID: Sendable {
        modifier(ReorderContainer<Item, GroupID, EmptyView>(groups: Array(groups), isEnabled: isEnabled, pulse: pulse, move: move, picture: nil))
    }

    /// Lets the user drag the rows of every ``LazyReorderForEach`` in this view, with a picture of your own.
    /// - Parameters:
    ///   - item: the type of the items.
    ///   - groups: the ids of all groups in the order they are shown, empty ones too, as given to
    ///     ``LazyReorderForEach``. A group that is not among them takes no item and gives none away.
    ///   - isEnabled: whether items can be dragged now. Turned off, clicks and menus still work, and an
    ///     item that is held is let go, with no move.
    ///   - pulse: whether a band in the accent color pulses once around the item on a drop. Never with Reduce Motion.
    ///   - move: called once for each drop that changes the order. Change your data right here, not
    ///     later: until then the item is shown in its old place, and the drop has no pulse. Nothing in the list is animated in
    ///     that update, so that the item is in its place at once. To refuse the move, leave your data as it
    ///     is: then there is no pulse.
    ///     When you delete an item while it is held, the drop may come before the view is updated. Then the
    ///     id is not in your data any more, and `apply` changes nothing.
    ///   - picture: what follows the pointer in place of a picture of the row. It may have any size: it is held at the
    ///     same part of it as the row was, and says nothing about where the item lands. It is offered the size of what is
    ///     seen of the row, so `.frame(maxWidth: .infinity)` makes it as wide. What you set on the rows, such as a font,
    ///     does not reach it: set it here, or around this view.
    public func lazyReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Picture: View>(
        for item: Item.Type, in groups: some RandomAccessCollection<GroupID>, isEnabled: Bool = true, pulse: Bool = true,
        move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void,
        @ViewBuilder picture: @escaping (Item) -> Picture
    ) -> some View where Item.ID: Sendable {
        modifier(ReorderContainer<Item, GroupID, Picture>(groups: Array(groups), isEnabled: isEnabled, pulse: pulse, move: move, picture: picture))
    }
}

/// Holds the drag, and draws the picture, the line and the pulse above the list.
struct ReorderContainer<Item: Identifiable, GroupID: Hashable & Sendable, Picture: View>: ViewModifier where Item.ID: Sendable {
    let groups: [GroupID]
    let isEnabled: Bool
    let pulse: Bool
    let move: (LazyReorderMove<Item.ID, GroupID>) -> Void
    let picture: ((Item) -> Picture)?
    @State private var state: DragState<Item.ID, GroupID>
    /// Lets go of the item however the drag ends, also when no release is ever told. No view reads it, so
    /// the end of a drag evaluates none.
    @GestureState(initialValue: Pressed(), reset: { pressed, _ in MainActor.assumeIsolated { pressed.end() } }) private var pressed
    @Environment(\.accessibilityReduceMotion) private var isMotionReduced
    @Environment(\.isScrollEnabled) private var isScrollEnabled

    /// A shaky click is less than this, in points.
    private static var shake: CGFloat { 4 }

    /// - Parameter state: a test looks into it. An app never sees it.
    init(groups: [GroupID], isEnabled: Bool = true, pulse: Bool, move: @escaping (LazyReorderMove<Item.ID, GroupID>) -> Void, picture: ((Item) -> Picture)?, state: DragState<Item.ID, GroupID> = .init()) {
        self.groups = groups
        self.isEnabled = isEnabled
        self.pulse = pulse
        self.move = move
        self.picture = picture
        _state = State(initialValue: state)
    }

    func body(content: Content) -> some View {
        // Not observed by any view, so it is safe to write here. Before the rows ask.
        let _ = state.note(order: groups)
        content
            .environment(state)
            .environment(state.headings)
            // An animation of the app's own must not make a dropped item slide.
            .transaction {
                guard state.isLanding else { return }
                $0.animation = nil
                $0.disablesAnimations = true
            }
            .gesture(drag, isEnabled: isEnabled)
            .coordinateSpace(.named(ContainerSpace()))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { state.bounds = CGRect(origin: .zero, size: $0) }
            // The app may move the container under a pointer that stands still.
            .onDrawnWindowPlaceChange { state.containerDrawn(at: $0) }
            // The line and what is with it are not animated. In a group they still go along when the app animates what is
            // above the container.
            .overlay { ReorderLayer(state: state, picture: picture).geometryGroup() }
            .onChange(of: pulse && !isMotionReduced, initial: true) { state.showsPulse = $1 }
            .onChange(of: isEnabled) { if !$1 { state.cancel() } }
            .onChange(of: isScrollEnabled, initial: true) { state.isScrollEnabled = $1 }
    }

    private struct Pressed {
        var state: DragState<Item.ID, GroupID>?

        /// After the release itself, which may be told later.
        func end() {
            guard let state else { return }
            let press = state.press
            Task { state.ended(press: press) }
        }
    }

    /// Whether the event that is handled now is the release of the button.
    private var isLetGo: Bool { state.stage?.window?.currentEvent?.type == .leftMouseUp }
    /// Whether the pointer was already more than 12 points from the press before the list is told of it.
    private var wasFar: Bool { state.stage?.pressWatch.path?.wasFar == true }
    /// Whether another button came up during this press.
    private var otherCameUp: Bool { state.stage?.pressWatch.path?.otherCameUp == true }

    private var drag: some Gesture {
        DragGesture(minimumDistance: Self.shake, coordinateSpace: .named(ContainerSpace()))
            .updating($pressed) { _, pressed, _ in if pressed.state == nil { pressed.state = state } }
            .onChanged {
                // A press on a button is the button's. It is told here after all when it is let go beside it: then no
                // item is moved, as nobody saw one held. Or when the button is taken away or disabled under it: then
                // it is refused only if the pointer was already more than 12 points away, and nearer the item is held
                // as in any drag. A row's own gesture that gives the press up later than that is refused as well.
                guard state.held != nil || !isLetGo && !wasFar && !otherCameUp else { return }
                state.drag(from: $0.startLocation, to: $0.location, takesPicture: picture == nil)
            }
            .onEnded { state.drop(at: $0.location, move: move) }
    }
}

/// What is drawn above the list. Nothing in it takes a click.
private struct ReorderLayer<Item: Identifiable, GroupID: Hashable & Sendable, Picture: View>: View where Item.ID: Sendable {
    let state: DragState<Item.ID, GroupID>
    let picture: ((Item) -> Picture)?
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        // Overlays: whatever their size, they never change where the others stand.
        Stage { state.stage = $0 }
            // Under the picture: it is the background of a group.
            .background(alignment: .topLeading) { DropArea(state: state) }
            .overlay(alignment: .topLeading) { if let picture { HeldItem(state: state, direction: direction, picture: picture) } }
            // Above the picture, which never hides it.
            .overlay(alignment: .topLeading) { DropLine(state: state) }
        // Places are counted from the left, also where text runs from right to left. What the app draws itself runs as
        // the app does.
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The picture an app draws itself.
private struct HeldItem<Item: Identifiable, GroupID: Hashable & Sendable, Picture: View>: View where Item.ID: Sendable {
    let state: DragState<Item.ID, GroupID>
    /// The app's own.
    let direction: LayoutDirection
    let picture: (Item) -> Picture

    var body: some View {
        if let held = state.picture, let item = held.item as? Item {
            let grip = held.grip, size = held.size
            Color.clear
                .frame(width: size.width, height: size.height)
                .overlay(alignment: .topLeading) {
                    // Of any size: held at the same part of it as the row was.
                    picture(item).environment(\.layoutDirection, direction).visualEffect { content, own in
                        content.offset(
                            x: grip.x - own.size.width * grip.x / max(size.width, 1),
                            y: grip.y - own.size.height * grip.y / max(size.height, 1)
                        )
                    }
                }
                .offset(x: state.pointer.x - grip.x, y: state.pointer.y - grip.y)
        }
    }
}

private struct DropLine<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: View {
    let state: DragState<ItemID, GroupID>

    var body: some View {
        // Always there: to show it is less work than to build it.
        let line = state.line ?? .zero
        Capsule()
            .fill(.tint)
            .frame(width: line.width, height: line.height)
            .offset(x: line.minX, y: line.minY)
            .opacity(state.line == nil ? 0 : 1)
            // It is where the item would land, never on its way there.
            .transaction { $0.animation = nil }
    }
}
