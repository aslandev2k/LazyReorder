import SwiftUI

/// An entry in a list: with its time and its piece of the sky in a day, beside the tiles of its group among the ideas.
/// One type for both lists, as the library asks for, since a row goes from group to group.
struct TripRow: View {
    let entry: TripEntry
    /// `nil` among the ideas.
    let layout: TripRowLayout?
    let tiles: TripTilePattern
    let isSelected: Bool
    let isRaining: Bool
    let showsTip: Bool

    static let ideaHeight: CGFloat = 72

    /// Where the ticket is in the row, for the picture in the hand.
    static func ticketFrame(inRowOfSize size: CGSize, layout: TripRowLayout?) -> CGRect {
        if let layout {
            return CGRect(x: TripRowLayout.timeWidth, y: layout.spaceAbove, width: TripRowLayout.ticketWidth(inRowOfWidth: size.width), height: layout.ticketHeight)
        }
        return CGRect(x: TripTiles.side + 12, y: 4, width: size.width - TripTiles.side - 28, height: ideaHeight - 8)
    }

    var body: some View {
        if let layout { planned(layout) } else { idea }
    }

    private var ticket: some View {
        TripTicket(
            entry: entry, isPlanned: layout != nil, isSelected: isSelected, getsWet: layout != nil && isRaining && entry.kind == .outdoors,
            hasRoomForTip: !showsTip && (layout?.ticketHeight ?? 0) >= 84
        )
    }

    private var idea: some View {
        HStack(spacing: 12) {
            TripTiles(pattern: tiles).frame(width: TripTiles.side)
            ticket.padding(.vertical, 4)
        }
        .padding(.trailing, 16)
        .frame(height: Self.ideaHeight)
        .contentShape(.rect)
    }

    private func planned(_ layout: TripRowLayout) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TripWayLine(visit: layout.visit)
                .padding(.leading, TripRowLayout.timeWidth)
                .padding(.trailing, TripRowLayout.margin)
                .frame(height: layout.spaceAbove, alignment: .center)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    // Its figures begin at the upper edge of the ticket: the line of Didot leaves room above them.
                    Text(layout.visit.starts.text).font(TripType.light(38)).padding(.top, -8)
                    Text("to \(layout.visit.ends.text)").font(TripType.text(12, .semibold)).padding(.top, -3)
                }
                .monospacedDigit()
                .padding(.leading, TripRowLayout.margin)
                .frame(width: TripRowLayout.timeWidth, alignment: .leading)
                ticket
                    .frame(maxWidth: TripRowLayout.widestTicket)
                    .frame(height: layout.ticketHeight)
                    .layoutPriority(1)
                if showsTip {
                    Text(entry.tip)
                        .font(TripType.text(13.5))
                        .lineSpacing(2)
                        .frame(maxWidth: 230, alignment: .leading)
                        .padding(.leading, TripRowLayout.margin)
                        .padding(.top, 10)
                }
            }
            .padding(.trailing, TripRowLayout.margin)
        }
        .foregroundStyle(TripInk.paper.color)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: layout.height, alignment: .top)
        .background { TripSky(light: layout.light, isRaining: isRaining) }
        .contentShape(.rect)
    }
}

/// The way from the entry before: a dot for each minute on foot, a rail with a tie for each minute by tram.
private struct TripWayLine: View {
    let visit: TripVisit

    var body: some View {
        HStack(spacing: 10) {
            if let way = visit.way {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 4))
                    path.addLine(to: CGPoint(x: length(way), y: 4))
                }
                .stroke(TripInk.paper.color, style: way.isOnFoot
                    ? StrokeStyle(lineWidth: 3, lineCap: .round, dash: [0, 5])
                    : StrokeStyle(lineWidth: 8, dash: [1, 4]))
                .overlay { if !way.isOnFoot { Rectangle().fill(TripInk.paper.color).frame(height: 1) } }
                .frame(width: length(way), height: 8)
            }
            Text(words).font(TripType.text(12, .semibold)).lineLimit(1).help(words)
        }
        .padding(.leading, 20)
    }

    private func length(_ way: TripWay) -> CGFloat { CGFloat(way.minutes) * 5 }

    private var words: String {
        let spare = visit.minutesToSpare > 0 ? "\(TripTime.lengthText(minutes: visit.minutesToSpare)) to spare" : nil
        return [visit.way?.text, spare].compactMap(\.self).joined(separator: ", then ")
    }
}

/// What a day shows while nothing is in it: all of its light.
struct TripEmptyDay: View {
    let day: TripDay
    let isRaining: Bool

    static let height: CGFloat = 148

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Nothing planned, all the light is left").font(TripType.light(26)).lineLimit(1).minimumScaleFactor(0.8)
            Text("Drag an idea in here, or select one and press \(day.number)").font(TripType.text(13, .semibold))
        }
        .foregroundStyle(TripInk.paper.color)
        .padding(.horizontal, TripRowLayout.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .background { TripSky(light: light, isRaining: isRaining) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("empty-\(day.weekday.rawValue)")
    }

    private var light: TripLightRun {
        TripLightRun(marks: [
            .init(y: 0, minutes: Double(day.starts.minutes - 45)),
            .init(y: Self.height / 2, minutes: 14 * 60),
            .init(y: Self.height, minutes: Double(TripRules.latestEnd.minutes)),
        ])
    }
}
