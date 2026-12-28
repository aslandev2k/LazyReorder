import LazyReorder
import SwiftUI

/// The heading of a day, which stays in view: its name, and in one sentence how it is, or what the held entry would do to it.
/// It never changes its size while an entry is held, only its words and its paint.
struct TripDayHeading: View {
    let group: TripGroup
    let day: TripDay
    let schedule: TripSchedule
    let isRaining: Bool
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>
    let heading: LazyReorderHeadingState
    let toggle: () -> Void
    @State private var isUnderPointer = false
    @GestureState private var isPressed = false

    var body: some View {
        let isOpen = group.isOpen || heading.isOpenedByDrag, takesDrop = heading.isTargeted && heading.acceptsHeldItem
        VStack(alignment: .leading, spacing: TripSpace.line) {
            HStack(alignment: .firstTextBaseline, spacing: TripSpace.control) {
                Text(group.title).font(TripType.section).foregroundStyle(TripInk.text.color)
                Text(day.date).font(TripType.body).foregroundStyle(TripInk.quietText.color)
            }
            TripDaySentence(group: group, schedule: schedule, isRaining: isRaining, notes: notes, reasons: reasons)
        }
        .modifier(TripHeadingLook(isOpen: isOpen, isUnderPointer: isUnderPointer, isPressed: isPressed, takesDrop: takesDrop))
        .background { if !isOpen, !group.entries.isEmpty { TripFoldedSky(schedule: schedule, isRaining: isRaining) } }
        .background(TripInk.ground.color)
        .modifier(TripHeadingButton(group: group, isUnderPointer: $isUnderPointer, isPressed: $isPressed, toggle: toggle))
    }
}

/// A view of its own, so that only the sentence is worked out again as the held entry goes from place to place.
private struct TripDaySentence: View {
    let group: TripGroup
    let schedule: TripSchedule
    let isRaining: Bool
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>

    var body: some View {
        LazyReorderGroupReader(of: group.id) { state in
            let (words, ink) = sentence(state)
            Text(words).font(TripType.body).foregroundStyle(ink.color).lineLimit(1)
        }
    }

    private func sentence(_ state: LazyReorderGroupState) -> (String, TripColor) {
        if state.isTargeted, !state.acceptsHeldItem, let reason = reasons.refusalReason(for: group.id) { return (reason, TripInk.attention) }
        if state.isTargeted, state.acceptsHeldItem, let landing = notes.landingAtLine ?? notes.firstLanding(inDay: group.id) {
            return (TripWords.day(with: landing), TripInk.text)
        }
        if let reason = notes.reasonForNoPlace(inDay: group.id) { return (reason, TripInk.quietText) }
        if notes.heldEntryID != nil { return ("There is room for this.", TripInk.text) }
        return (TripWords.day(group, schedule, isRaining: isRaining), TripInk.quietText)
    }
}

/// The heading of a group of ideas, with its sign at the end.
struct TripIdeasHeading: View {
    let group: TripGroup
    let foundCount: Int
    let isSearching: Bool
    let heading: LazyReorderHeadingState
    let toggle: () -> Void
    @State private var isUnderPointer = false
    @GestureState private var isPressed = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TripSpace.control) {
            Text(group.title).font(TripType.section).foregroundStyle(TripInk.text.color)
            Text(count).font(TripType.body).foregroundStyle(TripInk.quietText.color)
        }
        .modifier(TripHeadingLook(
            isOpen: group.isOpen || heading.isOpenedByDrag, isUnderPointer: isUnderPointer, isPressed: isPressed, takesDrop: heading.isTargeted && heading.acceptsHeldItem
        ))
        .overlay(alignment: .trailing) {
            if let kind = TripStart.kind(ofIdeasIn: group.id), let pattern = TripTilePattern(of: kind) {
                TripTileSign(pattern: pattern).padding(.trailing, TripSpace.area)
            }
        }
        .background(TripInk.panel.color)
        .modifier(TripHeadingButton(group: group, isUnderPointer: $isUnderPointer, isPressed: $isPressed, toggle: toggle))
    }

    private var count: String {
        if isSearching { return foundCount == 0 ? "nothing found" : "\(foundCount) found" }
        return foundCount == 1 ? "1 idea" : "\(foundCount) ideas"
    }
}

/// The arrow hangs in the margin, so that the name stands on the edge of all other text.
private struct TripHeadingLook: ViewModifier {
    let isOpen: Bool
    let isUnderPointer: Bool
    let isPressed: Bool
    let takesDrop: Bool
    @Environment(\.tripMargin) private var margin

    func body(content: Content) -> some View {
        content
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                Image(systemName: "chevron.right")
                    .font(TripType.mark)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .foregroundStyle((isUnderPointer ? TripInk.lamp : TripInk.quietText).color)
                    .frame(width: margin)
                    .offset(x: -margin)
            }
            .padding(.horizontal, margin)
            .padding(.vertical, TripSpace.part)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if takesDrop {
                    TripInk.lamp.color.opacity(0.2)
                } else {
                    TripInk.card.color.opacity(isPressed ? 1 : isUnderPointer ? 0.5 : 0)
                }
            }
            .overlay(alignment: .bottom) { if takesDrop { TripInk.lamp.color.frame(height: 2) } }
    }
}

/// A click on a heading opens and closes its group.
private struct TripHeadingButton: ViewModifier {
    let group: TripGroup
    @Binding var isUnderPointer: Bool
    let isPressed: GestureState<Bool>
    let toggle: () -> Void

    func body(content: Content) -> some View {
        content
            // All of it takes the click, so that none reaches a row that is scrolled away under it.
            .contentShape(.rect)
            .onHover { isUnderPointer = $0 }
            .onTapGesture(perform: toggle)
            // Beside the click. Only a heading can have this: on a row it would take the drag from the list.
            .simultaneousGesture(DragGesture(minimumDistance: 0).updating(isPressed) { _, state, _ in state = true })
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("heading-\(group.id)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, toggle)
            .help(group.isOpen ? "Close \(group.title)" : "Open \(group.title)")
    }
}
