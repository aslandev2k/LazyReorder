import Observation
import SwiftUI

extension View {
    /// The look of what the library draws around your rows, while an item is dragged and right after the drop.
    ///
    /// Put it around the container, for all of its lists, around one list, that is its `ScrollView`, or around one
    /// ``LazyReorderHeading``, before or after `lazyReorderContainer`. What you leave out stays as set further out,
    /// and in the end as its default.
    ///
    /// ```swift
    /// .lazyReorderStyle(dropLineColor: .orange, dropLineThickness: 4)
    /// ```
    ///
    /// Around one list and not around its ``LazyReorderForEach``: a row that comes into a group from another one keeps
    /// what is around the rows of its old group. Inside a row it changes nothing.
    ///
    /// The row that the held item left has the look of its own list. The line, the background and the pulse have that of
    /// the place they are at, so they change as the item goes to a list with another look.
    /// - Parameters:
    ///   - dropLineColor: the color of the line where the item would land. Left out: the `.tint` of the container, also
    ///     over a list with a `.tint` of its own.
    ///   - dropLineThickness: how thick that line is, in points, at least 1. A line thicker than the space between two
    ///     rows lies over both: no row makes room for it, and the item lands at the same place. Left out: 2.
    ///   - heldRowOpacityInList: how much is seen of the row that stays in the list while its item is held, from 0,
    ///     nothing, to 1, as the other rows. The row keeps its place and size. Left out: 0.4.
    ///   - targetedGroupBackgroundColor: the color over an empty group, or over the heading of a group, while a drop
    ///     there goes into that group. It is drawn as given and lies over what is there, so give it an opacity, such as
    ///     `.blue.opacity(0.2)`. `.clear`: nothing is drawn, for a heading that shows it by itself. Left out: the `.tint`
    ///     of the container at 15 %.
    ///   - targetedGroupBackgroundCornerRadius: how round the corners of that background are. Left out: 6.
    ///   - dropPulseColor: the color of the band that pulses around the item on a drop. Left out: the accent color that
    ///     macOS gives your app, not its `.tint`. For no pulse give the container `showsDropPulse: false`.
    ///   - dropPulseCornerRadius: how round the corners of the pulse are at the border of the item: those of your rows.
    ///     At most half of the height and of the width of the row. Left out: 6.
    public func lazyReorderStyle(
        dropLineColor: Color? = nil, dropLineThickness: CGFloat? = nil, heldRowOpacityInList: Double? = nil,
        targetedGroupBackgroundColor: Color? = nil, targetedGroupBackgroundCornerRadius: CGFloat? = nil,
        dropPulseColor: Color? = nil, dropPulseCornerRadius: CGFloat? = nil
    ) -> some View {
        modifier(ReorderStyleModifier(style: ReorderStyle(
            dropLineColor: dropLineColor, dropLineThickness: dropLineThickness, heldRowOpacityInList: heldRowOpacityInList,
            targetedGroupBackgroundColor: targetedGroupBackgroundColor, targetedGroupBackgroundCornerRadius: targetedGroupBackgroundCornerRadius,
            dropPulseColor: dropPulseColor, dropPulseCornerRadius: dropPulseCornerRadius
        )))
    }
}

/// What one `lazyReorderStyle` sets. `nil`: as set further out.
nonisolated struct ReorderStyle: Equatable, Sendable {
    var dropLineColor: Color?
    var dropLineThickness: CGFloat?
    var heldRowOpacityInList: Double?
    var targetedGroupBackgroundColor: Color?
    var targetedGroupBackgroundCornerRadius: CGFloat?
    var dropPulseColor: Color?
    var dropPulseCornerRadius: CGFloat?
}

/// The look where one `lazyReorderStyle` stands: what it sets, and else what is set further out. `nil`: set nowhere.
///
/// The environment holds this object and not the values, so it stays the same when they change. A color that an app
/// makes anew in each update may never equal the last one, and as a value it would evaluate every row each time.
@Observable final class ReorderLook {
    /// The one of the `lazyReorderStyle` further out.
    @ObservationIgnored var outer: ReorderLook?
    private var ownDropLineColor: Color?
    private var ownDropLineThickness: CGFloat?
    private var ownHeldRowOpacityInList: Double?
    private var ownTargetedGroupBackgroundColor: Color?
    private var ownTargetedGroupBackgroundCornerRadius: CGFloat?
    private var ownDropPulseColor: Color?
    private var ownDropPulseCornerRadius: CGFloat?

    var dropLineColor: Color? { ownDropLineColor ?? outer?.dropLineColor }
    var dropLineThickness: CGFloat? { ownDropLineThickness ?? outer?.dropLineThickness }
    var heldRowOpacityInList: Double? { ownHeldRowOpacityInList ?? outer?.heldRowOpacityInList }
    var targetedGroupBackgroundColor: Color? { ownTargetedGroupBackgroundColor ?? outer?.targetedGroupBackgroundColor }
    var targetedGroupBackgroundCornerRadius: CGFloat? { ownTargetedGroupBackgroundCornerRadius ?? outer?.targetedGroupBackgroundCornerRadius }
    var dropPulseColor: Color? { ownDropPulseColor ?? outer?.dropPulseColor }
    var dropPulseCornerRadius: CGFloat? { ownDropPulseCornerRadius ?? outer?.dropPulseCornerRadius }

    /// Writes only what is another one, so that only what shows it is drawn anew. A number that would break a line of
    /// the standards is held in range: there is always a line that says where the item lands.
    func set(_ style: ReorderStyle) {
        let thickness = style.dropLineThickness.map { $0.isFinite ? max($0, 1) : 1 }
        let opacity = style.heldRowOpacityInList.flatMap { $0.isNaN ? nil : min(max($0, 0), 1) }
        func notNegative(_ radius: CGFloat) -> CGFloat { radius.isNaN ? 0 : max(radius, 0) }
        let backgroundCornerRadius = style.targetedGroupBackgroundCornerRadius.map(notNegative)
        let pulseCornerRadius = style.dropPulseCornerRadius.map(notNegative)
        if ownDropLineColor != style.dropLineColor { ownDropLineColor = style.dropLineColor }
        if ownDropLineThickness != thickness { ownDropLineThickness = thickness }
        if ownHeldRowOpacityInList != opacity { ownHeldRowOpacityInList = opacity }
        if ownTargetedGroupBackgroundColor != style.targetedGroupBackgroundColor { ownTargetedGroupBackgroundColor = style.targetedGroupBackgroundColor }
        if ownTargetedGroupBackgroundCornerRadius != backgroundCornerRadius { ownTargetedGroupBackgroundCornerRadius = backgroundCornerRadius }
        if ownDropPulseColor != style.dropPulseColor { ownDropPulseColor = style.dropPulseColor }
        if ownDropPulseCornerRadius != pulseCornerRadius { ownDropPulseCornerRadius = pulseCornerRadius }
    }
}

extension EnvironmentValues {
    @Entry var reorderLook: ReorderLook?
}

private struct ReorderStyleModifier: ViewModifier {
    let style: ReorderStyle
    @State private var look = ReorderLook()
    @Environment(\.reorderLook) private var outer

    func body(content: Content) -> some View {
        // Not observed by any view, so it is safe to write here.
        let _ = look.outer = outer
        content
            .environment(\.reorderLook, look)
            // Observed by what shows the look, so not written while views are evaluated.
            .onChange(of: style, initial: true) { look.set($1) }
    }
}
