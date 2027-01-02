import SwiftUI

/// What your `dropLine:` of `lazyReorderContainer` is told of the line where the item would land.
public struct LazyReorderDropLineState<GroupID: Hashable & Sendable>: Equatable, Sendable {
    /// How far the line goes across the row it is at, in points: in a vertical list its width, in a horizontal one its
    /// height.
    public let length: CGFloat
    /// The group the item would land in.
    public let groupID: GroupID
}

/// The container, with the app's own line drawn above all that it draws, so above the picture too.
struct ReorderContainerWithDropLine<Item: Identifiable, GroupID: Hashable & Sendable, Preview: View, DropLine: View>: ViewModifier where Item.ID: Sendable {
    private let dropLine: (LazyReorderDropLineState<GroupID>) -> DropLine
    private let makeContainer: (DragState<Item.ID, GroupID>) -> ReorderContainer<Item, GroupID, Preview>
    @State private var state: DragState<Item.ID, GroupID>

    /// - Parameter state: a test looks into it. An app never sees it.
    init(
        state: DragState<Item.ID, GroupID> = .init(), dropLine: @escaping (LazyReorderDropLineState<GroupID>) -> DropLine,
        container makeContainer: @escaping (DragState<Item.ID, GroupID>) -> ReorderContainer<Item, GroupID, Preview>
    ) {
        self.dropLine = dropLine
        self.makeContainer = makeContainer
        _state = State(initialValue: state)
    }

    func body(content: Content) -> some View {
        content
            .modifier(makeContainer(state))
            // In a group for the same reason as what the container draws.
            .overlay { AppDropLineLayer(state: state, dropLine: dropLine).geometryGroup() }
    }
}

/// Places are counted from the left here too, and the app's line runs as the app does.
private struct AppDropLineLayer<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable, DropLine: View>: View {
    let state: DragState<ItemID, GroupID>
    let dropLine: (LazyReorderDropLineState<GroupID>) -> DropLine
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        Color.clear
            .overlay(alignment: .topLeading) {
                AppDropLineContent(state: state, dropLine: dropLine)
                    .modifier(StandAtLine(state: state, direction: direction))
            }
            .environment(\.layoutDirection, .leftToRight)
            // It is where the item would land, never on its way there.
            .transaction {
                $0.animation = nil
                $0.disablesAnimations = true
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The only view that asks the app for its line, and it reads nothing a line that only moves changes.
private struct AppDropLineContent<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable, DropLine: View>: View {
    let state: DragState<ItemID, GroupID>
    let dropLine: (LazyReorderDropLineState<GroupID>) -> DropLine

    var body: some View {
        if let line = state.dropLineState { dropLine(line) }
    }
}

/// Puts the app's line where the library's would be drawn: it is offered the length and the thickness of that one, and
/// stands at its start, halfway up. In a horizontal list that start is its top, and it stands halfway across.
private struct StandAtLine<ItemID: Hashable & Sendable, GroupID: Hashable & Sendable>: ViewModifier {
    let state: DragState<ItemID, GroupID>
    let direction: LayoutDirection

    func body(content: Content) -> some View {
        let line = state.drawnLine ?? .zero
        Color.clear
            .frame(width: line.width, height: line.height)
            .overlay(alignment: state.listDirectionOfLine == .downward ? .leading : .top) { content }
            .environment(\.layoutDirection, direction)
            .offset(x: line.minX, y: line.minY)
    }
}
