import SwiftUI

/// The outline of a ticket: straight on the left, torn off a roll on the right, and nicked where the stub comes off.
nonisolated struct TripTicketShape: Shape {
    static let bite: CGFloat = 3
    static let nick: CGFloat = 5
    let stubWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        let pitch: CGFloat = 10
        let count = max(1, Int((rect.height - 4) / pitch))
        let firstBite = rect.midY - CGFloat(count - 1) * pitch / 2
        let nickX = rect.maxX - stubWidth
        return Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: nickX - Self.nick, y: rect.minY))
            path.addArc(center: CGPoint(x: nickX, y: rect.minY), radius: Self.nick, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            for index in 0..<count {
                let center = CGPoint(x: rect.maxX, y: firstBite + CGFloat(index) * pitch)
                path.addLine(to: CGPoint(x: rect.maxX, y: center.y - Self.bite))
                path.addArc(center: center, radius: Self.bite, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: true)
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: nickX + Self.nick, y: rect.maxY))
            path.addArc(center: CGPoint(x: nickX, y: rect.maxY), radius: Self.nick, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// An entry as a printed ticket. The stock says its kind, and so does the first word of the small print; a booked one is
/// printed the other way round, light on dark, with a lock.
struct TripTicket: View {
    let entry: TripEntry
    let isPlanned: Bool
    let isSelected: Bool
    /// It rains, and this one is out in it.
    let getsWet: Bool
    /// Room for a third line, with the tip.
    let hasRoomForTip: Bool
    @State private var isHovered = false

    static let stubWidth: CGFloat = 94
    static let ideaStubWidth: CGFloat = 68

    private var stubWidth: CGFloat { isPlanned ? Self.stubWidth : Self.ideaStubWidth }
    private var ink: Color { (entry.isBooked ? TripInk.paper : TripInk.deep).color }
    private var shape: TripTicketShape { TripTicketShape(stubWidth: stubWidth) }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: isPlanned ? 4 : 2) {
                Text(entry.name)
                    .font(TripType.text(isPlanned ? 16 : 14, .bold))
                    .lineLimit(isPlanned ? 1 : 2)
                    .help(entry.name)
                HStack(spacing: 5) {
                    if entry.isBooked { Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(TripInk.tram.color) }
                    Text(smallPrint).lineLimit(1).help(smallPrint)
                }
                .font(TripType.text(isPlanned ? 12 : 11, .medium))
                if hasRoomForTip {
                    // All of it or nothing.
                    ViewThatFits(in: .horizontal) {
                        Text(entry.tip).font(TripType.text(12)).lineLimit(1).fixedSize()
                        Color.clear.frame(height: 0)
                    }
                }
            }
            .padding(.leading, isPlanned ? 20 : 12)
            .padding(.trailing, isPlanned ? TripTilePrint.side * 2 + 10 : 10)
            .padding(.vertical, isPlanned ? 11 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isPlanned ? .topLeading : .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(TripTime.lengthText(minutes: entry.minutes)).font(TripType.light(isPlanned ? 20 : 15))
                Text(entry.priceText).font(TripType.text(isPlanned ? 12 : 11, .bold))
            }
            .lineLimit(1)
            .padding(.leading, isPlanned ? 14 : 9)
            .padding(.vertical, isPlanned ? 9 : 0)
            .frame(width: stubWidth, alignment: .leading)
            .frame(maxHeight: .infinity, alignment: isPlanned ? .topLeading : .leading)
        }
        .foregroundStyle(ink)
        .background { print }
        .overlay { if getsWet { TripRain().stroke(TripInk.cobalt.color.opacity(0.45), lineWidth: 1.5).clipShape(shape) } }
        .overlay { if isHovered, !isSelected { shape.stroke(TripInk.paper.color.opacity(0.7), lineWidth: 1.5) } }
        .overlay { if isSelected { TripTicketShape(stubWidth: stubWidth + 4).stroke(TripInk.paper.color, lineWidth: 2).padding(-4) } }
        .onHover { isHovered = $0 }
    }

    private var smallPrint: String {
        if getsWet { return "Out in the rain, \(entry.area.name)" }
        return isPlanned ? "\(entry.kind.name), \(entry.area.name), \(entry.hoursText)" : "\(entry.kind.name), \(entry.area.name)"
    }

    private var print: some View {
        shape.fill(TripInk.stock(of: entry).color)
            .overlay(alignment: .trailing) {
                TripPerforation().stroke(ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [0, 5]))
                    .frame(width: 1.5)
                    .padding(.vertical, TripTicketShape.nick + 4)
                    .padding(.trailing, stubWidth)
            }
            .overlay(alignment: .trailing) {
                if isPlanned, let pattern = TripTilePattern(of: entry.kind) {
                    TripTilePrint(pattern: pattern).fill(entry.isBooked ? TripInk.tram.color.opacity(0.3) : ink.opacity(0.16))
                        .frame(width: TripTilePrint.side * 2)
                        .clipped()
                        .padding(.vertical, entry.isBooked ? 6 : 0)
                        .padding(.trailing, stubWidth + TripTicketShape.nick + 3)
                }
            }
            .overlay(alignment: .leading) {
                if isPlanned { TripQuarterHours(minutes: entry.minutes).fill(ink.opacity(0.55)).frame(width: 8) }
            }
            .overlay {
                if entry.isBooked {
                    Rectangle().strokeBorder(TripInk.tram.color.opacity(0.8), lineWidth: 1)
                        .padding([.leading, .vertical], 4)
                        .padding(.trailing, 7)
                        .clipShape(shape)
                }
            }
    }
}

nonisolated private struct TripPerforation: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

/// The length of the entry as a ruler down its edge: a mark for each quarter of an hour, a longer one for each hour.
nonisolated private struct TripQuarterHours: Shape {
    let minutes: Int

    func path(in rect: CGRect) -> Path {
        let count = minutes / 15
        return Path { path in
            for mark in 1..<max(count, 2) {
                let y = (rect.height * CGFloat(mark) / CGFloat(max(count, 1))).rounded()
                path.addRect(CGRect(x: rect.minX, y: y, width: mark % 4 == 0 ? 8 : 4, height: 1))
            }
        }
    }
}
