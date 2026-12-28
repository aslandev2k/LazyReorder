import SwiftUI

/// An entry in a list: on its piece of the sky with its time in a day, a card among the ideas. One type for both lists, as
/// the library asks for, since a row goes from group to group.
struct TripRow: View {
    let entry: TripEntry
    let groupID: TripGroup.ID
    /// `nil` among the ideas.
    let layout: TripRowLayout?
    let isSelected: Bool
    let isRaining: Bool
    let notes: TripDragNotes
    @Environment(\.tripMargin) private var margin

    var body: some View {
        if let layout { planned(layout) } else { TripIdeaCard(entry: entry, isSelected: isSelected) }
    }

    private func planned(_ layout: TripRowLayout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(TripWords.way(to: layout.visit) ?? "")
                // On the bare sky, where the second color is too dim.
                .foregroundStyle(TripInk.text.color)
                .lineLimit(1)
                .padding(.leading, margin + TripRowLayout.timeWidth + TripSpace.inset)
                .padding(.top, layout.spaceAboveWay)
                .frame(height: layout.spaceAbove, alignment: .top)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: TripSpace.line) {
                    Text(layout.visit.starts.text).font(TripType.cardTime).foregroundStyle(TripInk.text.color)
                        .frame(height: TripType.cardTitleHeight)
                    Text("to \(layout.visit.ends.text)").frame(height: TripType.bodyHeight)
                }
                .monospacedDigit()
                // On the lines of the ticket beside them.
                .padding(.top, TripSpace.inset)
                .frame(width: TripRowLayout.timeWidth, alignment: .leading)
                TripTicket(entry: entry, showsTip: layout.showsTip, isSelected: isSelected, getsWet: isRaining && entry.kind == .outdoors)
                    .frame(maxWidth: TripRowLayout.widestTicket)
                    .frame(height: layout.ticketHeight)
            }
            .padding(.horizontal, margin)
        }
        .font(TripType.body)
        .foregroundStyle(TripInk.quietText.color)
        .modifier(TripLeftBehind(entryID: entry.id, notes: notes))
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: layout.height, alignment: .top)
        .background { TripSky(light: layout.light, isRaining: isRaining) }
        .overlay { TripNightfall(groupID: groupID, notes: notes) }
        .contentShape(.rect)
    }
}

/// What a day shows while nothing is in it: its open sky and one line that helps, or the time a drop would start at.
struct TripEmptyDay: View {
    let groupID: TripGroup.ID
    let day: TripDay
    let isRaining: Bool
    let isTargeted: Bool
    let notes: TripDragNotes
    @Environment(\.tripMargin) private var margin

    private static let height: CGFloat = 112

    var body: some View {
        let landing = isTargeted ? notes.firstLanding(inDay: groupID) : nil
        VStack(alignment: .leading, spacing: TripSpace.line) {
            Text("Nothing planned yet").font(TripType.cardTitle)
            Text("Drag an idea in here, or click one and press \(day.number).").font(TripType.body)
        }
        .foregroundStyle(TripInk.text.color)
        .opacity(landing == nil ? 1 : 0)
        .padding(.horizontal, margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .overlay { if let landing { TripRay(starts: landing.starts) } }
        .background { TripSky(light: light, isRaining: isRaining) }
        .overlay { TripNightfall(groupID: groupID, notes: notes) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("empty-\(day.weekday.rawValue)")
    }

    /// The morning only: all hours in so little room would be a rainbow.
    private var light: TripLightRun {
        TripLightRun(marks: [.init(y: 0, minutes: Double(day.starts.minutes)), .init(y: Self.height, minutes: 13 * 60)])
    }
}
