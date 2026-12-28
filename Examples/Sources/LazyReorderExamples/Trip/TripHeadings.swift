import LazyReorder
import SwiftUI

/// The heading of a day, which stays in view: its name, how full it is, what it costs. It never changes its size while an
/// entry is held, only its paint.
struct TripDayHeading: View {
    let group: TripGroup
    let day: TripDay
    let schedule: TripSchedule
    let isRaining: Bool
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>
    let heading: LazyReorderHeadingState
    /// The tips stand beside the tickets: then the line of the day begins above them.
    let showsTips: Bool
    let toggle: () -> Void
    @State private var isHovered = false

    static let height: CGFloat = 60
    private var nameWidth: CGFloat { showsTips ? TripRowLayout.timeWidth + TripRowLayout.widestTicket : 200 }

    var body: some View {
        HStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(group.title).font(TripType.light(30))
                Text(day.date).font(TripType.text(12, .semibold)).foregroundStyle(TripInk.quiet.color)
            }
            .fixedSize()
            .frame(width: nameWidth, alignment: .leading)
            TripDayFullness(group: group, schedule: schedule, isRaining: isRaining, notes: notes).frame(maxWidth: .infinity)
            TripOpenMark(isOpen: group.isOpen || heading.isOpenedByDrag, isHovered: isHovered).padding(.leading, 18)
        }
        .padding(.horizontal, TripRowLayout.margin)
        .foregroundStyle(TripInk.paper.color)
        .frame(height: Self.height)
        .background(TripInk.deep.color)
        .overlay(alignment: .leading) {
            LazyReorderGroupReader(of: group.id) { state in
                TripPlaceBead(state: state, hasPlace: notes.dayIDsWithPlace.contains(group.id))
            }
            .allowsHitTesting(false)
        }
        .overlay { if heading.isTargeted, heading.acceptsHeldItem { Rectangle().strokeBorder(TripInk.paper.color, lineWidth: 2).allowsHitTesting(false) } }
        .overlay {
            RefusalReasonReader(of: group.id, in: reasons) { reason in
                HStack(spacing: 10) {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .black))
                    Text(reason).font(TripType.text(13.5, .bold)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(TripInk.paper.color)
                .padding(.horizontal, 16)
                .frame(maxHeight: .infinity)
                .background(TripInk.roof.color)
                .padding(.leading, TripRowLayout.margin + nameWidth)
            }
        }
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onTapGesture(perform: toggle)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("heading-\(group.id)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, toggle)
        .help(group.isOpen ? "Close \(group.title)" : "Open \(group.title)")
    }
}

/// The day in one line, with its sums under it. While an entry is held over the day, with that entry in it.
private struct TripDayFullness: View {
    let group: TripGroup
    let schedule: TripSchedule
    let isRaining: Bool
    let notes: TripDragNotes

    var body: some View {
        LazyReorderGroupReader(of: group.id) { state in
            let landing = state.isTargeted && state.acceptsHeldItem ? notes.landingAtLine ?? notes.firstLanding(inDay: group.id) : nil
            VStack(alignment: .leading, spacing: 5) {
                TripDayStrip(visits: schedule.visits, isRaining: isRaining, landing: landing).frame(height: 18)
                Text(landing.map { "\($0.starts.text) to \($0.ends.text), then free from \($0.dayEnds.text)" } ?? facts)
                    .font(TripType.text(12, .semibold))
                    .foregroundStyle(landing == nil ? TripInk.quiet.color : TripInk.paper.color)
                    .lineLimit(1)
            }
        }
    }

    private var facts: String {
        guard !group.entries.isEmpty else { return "free all day" }
        let wet = isRaining ? group.entries.filter { $0.kind == .outdoors }.count : 0
        let walking = schedule.minutesOnFoot == 0 ? "no walking" : "\(TripTime.lengthText(minutes: schedule.minutesOnFoot)) on foot"
        return ["€\(schedule.price)", walking, wet > 0 ? "\(wet) in the rain" : "free from \(schedule.ends.text)"].joined(separator: ", ")
    }
}

/// The heading of a group of ideas, with a larger piece of its wall.
struct TripIdeasHeading: View {
    let group: TripGroup
    let tiles: TripTilePattern
    let count: Int
    let heading: LazyReorderHeadingState
    let toggle: () -> Void
    @State private var isHovered = false

    static let height: CGFloat = 48

    var body: some View {
        HStack(spacing: 0) {
            TripTiles(pattern: tiles).frame(width: TripTiles.side * 2)
            Text(group.title).font(TripType.light(22)).padding(.leading, 14)
            Spacer(minLength: 8)
            Text("\(count)").font(TripType.text(12, .bold)).monospacedDigit().foregroundStyle(TripInk.quiet.color)
            TripOpenMark(isOpen: group.isOpen || heading.isOpenedByDrag, isHovered: isHovered).padding(.leading, 12)
        }
        .padding(.trailing, 16)
        .foregroundStyle(TripInk.paper.color)
        .frame(height: Self.height)
        .background(TripInk.deep.color)
        .overlay {
            LazyReorderGroupReader(of: group.id) { state in
                Rectangle().strokeBorder(TripInk.paper.color.opacity(state.isTargeted && state.acceptsHeldItem ? 1 : 0), lineWidth: 2)
            }
            .allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onTapGesture(perform: toggle)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("heading-\(group.id)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, toggle)
        .help(group.isOpen ? "Close \(group.title)" : "Open \(group.title)")
    }
}

/// A ring on each day that has a place for the held entry, a full bead on the one it would land in.
private struct TripPlaceBead: View {
    let state: LazyReorderGroupState
    let hasPlace: Bool

    var body: some View {
        let lands = state.isTargeted && state.acceptsHeldItem
        if hasPlace || lands {
            Circle()
                .fill(lands ? TripInk.paper.color : TripInk.deep.color)
                .strokeBorder(TripInk.paper.color, lineWidth: 2)
                .frame(width: 12, height: 12)
                .padding(.leading, 8)
        }
    }
}

private struct TripOpenMark: View {
    let isOpen: Bool
    let isHovered: Bool

    var body: some View {
        Image(systemName: "chevron.down")
            .font(.system(size: 11, weight: .bold))
            .rotationEffect(.degrees(isOpen ? 0 : -90))
            .frame(width: 14)
            .foregroundStyle((isHovered ? TripInk.tram : TripInk.quiet).color)
    }
}
