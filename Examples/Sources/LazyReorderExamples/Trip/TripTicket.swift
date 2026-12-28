import SwiftUI

/// The outline of a ticket: round corners, and a bite above and below where the stub comes off.
nonisolated struct TripTicketShape: Shape {
    static let stubWidth = TripSpace.inset * 2 + TripTileSign.side
    private static let biteRadius: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        var bites = Path()
        for y in [rect.minY, rect.maxY] {
            bites.addEllipse(in: CGRect(x: rect.maxX - Self.stubWidth, y: y, width: 0, height: 0).insetBy(dx: -Self.biteRadius, dy: -Self.biteRadius))
        }
        return Path(roundedRect: rect, cornerRadius: TripCorner.card, style: .continuous).subtracting(bites)
    }
}

/// A planned entry: the sky is seen through it. What it says of itself is on two lines, or three with a tip. On the stub is
/// the sign of its kind, or a lock, for one that is booked and stays.
struct TripTicket: View {
    let entry: TripEntry
    let showsTip: Bool
    let isSelected: Bool
    /// It rains, and this one is out in it.
    let getsWet: Bool
    @State private var isUnderPointer = false

    var body: some View {
        // A press has no look of its own: a gesture that notes it would take the drag from the list around the ticket. The
        // click answers at once, with the outline.
        let night = isUnderPointer && !entry.isBooked ? TripInk.nightOverSkyUnderPointer : TripInk.nightOverSky
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: TripSpace.line) {
                Text(entry.name).font(TripType.cardTitle).frame(height: TripType.cardTitleHeight)
                Group {
                    Text(getsWet ? TripWords.inTheRain(entry) : TripWords.planned(entry))
                        .foregroundStyle((getsWet ? TripInk.attention : TripInk.quietText).color)
                    if showsTip { Text(entry.tip).foregroundStyle(TripInk.quietText.color) }
                }
                .font(TripType.body)
                .frame(height: TripType.bodyHeight)
            }
            .lineLimit(1)
            .padding(TripSpace.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            sign.frame(width: TripTicketShape.stubWidth)
        }
        .foregroundStyle(TripInk.text.color)
        .background { TripTicketShape().fill(TripInk.night.color.opacity(night)) }
        .overlay { if isSelected { TripTicketShape().stroke(TripInk.lamp.color, lineWidth: 2) } }
        .contentShape(.rect)
        .onHover { isUnderPointer = $0 }
        .pointerStyle(entry.isBooked ? nil : .grabIdle)
        .help(TripWords.tooltip(of: entry))
    }

    @ViewBuilder private var sign: some View {
        if entry.isBooked {
            Image(systemName: "lock.fill").font(TripType.body).foregroundStyle(TripInk.quietText.color).accessibilityLabel("Booked")
        } else if let pattern = TripTilePattern(of: entry.kind) {
            TripTileSign(pattern: pattern)
        }
    }
}

/// An idea, not planned yet: a plain card, as high as its words.
struct TripIdeaCard: View {
    let entry: TripEntry
    let isSelected: Bool
    @State private var isUnderPointer = false

    var body: some View {
        VStack(alignment: .leading, spacing: TripSpace.line) {
            Text(entry.name).font(TripType.cardTitle).foregroundStyle(TripInk.text.color)
            Text(TripWords.idea(entry)).font(TripType.body).foregroundStyle(TripInk.quietText.color)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(TripSpace.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((isUnderPointer ? TripInk.cardUnderPointer : TripInk.card).color, in: .rect(cornerRadius: TripCorner.card, style: .continuous))
        .overlay { if isSelected { RoundedRectangle(cornerRadius: TripCorner.card, style: .continuous).strokeBorder(TripInk.lamp.color, lineWidth: 2) } }
        .contentShape(.rect)
        .onHover { isUnderPointer = $0 }
        .pointerStyle(.grabIdle)
        .help(TripWords.tooltip(of: entry))
    }
}
