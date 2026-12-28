import SwiftUI

/// Where a row of a day has everything. The heights follow from the times alone, so that the sky knows which hour is at
/// which height without measuring.
nonisolated struct TripRowLayout: Equatable {
    /// The column of the times, right of the margin.
    static let timeWidth: CGFloat = 88
    static let widestTicket: CGFloat = 440

    let visit: TripVisit
    /// Between the end of the row before and the ticket: the way there, and more sky for more free time.
    let spaceAbove: CGFloat
    let ticketHeight: CGFloat
    let spaceBelow: CGFloat
    let light: TripLightRun

    var height: CGFloat { spaceAbove + ticketHeight + spaceBelow }
    /// The ticket has room for a tip.
    var showsTip: Bool { ticketHeight > Self.shortTicketHeight }
    /// So that the words of the way stand in the middle between two tickets, and clear of the line where a drop would land.
    var spaceAboveWay: CGFloat { TripSpace.line + Self.freeSky(visit) / 2 }

    init(_ visits: [TripVisit], at index: Int) {
        visit = visits[index]
        spaceAbove = Self.spaceAbove(visit)
        ticketHeight = Self.ticketHeight(minutes: visit.ends - visit.starts)
        let isLast = index == visits.count - 1
        spaceBelow = isLast ? TripSpace.area : TripSpace.part
        let starts = Double(visit.starts.minutes), ends = Double(visit.ends.minutes)
        // The light between two entries is shared by their two rows, each with as much of it as it has of the space.
        func endOfRow(from end: TripTime, to next: TripVisit) -> Double {
            Double(end.minutes) + Double(next.starts - end) * TripSpace.part / (TripSpace.part + Self.spaceAbove(next))
        }
        light = TripLightRun(marks: [
            // Before the first entry and after the last one some light is left, as a day has no edge.
            .init(y: 0, minutes: index == 0 ? starts - 25 : endOfRow(from: visits[index - 1].ends, to: visit)),
            .init(y: spaceAbove, minutes: starts),
            .init(y: spaceAbove + ticketHeight, minutes: ends),
            .init(y: spaceAbove + ticketHeight + spaceBelow, minutes: isLast ? ends + 30 : endOfRow(from: visit.ends, to: visits[index + 1])),
        ])
    }

    private static func spaceAbove(_ visit: TripVisit) -> CGFloat {
        visit.way == nil ? TripSpace.group : TripSpace.line + TripType.bodyHeight + TripSpace.inset + freeSky(visit)
    }

    private static func freeSky(_ visit: TripVisit) -> CGFloat {
        switch visit.minutesToSpare {
        case ..<60: 0
        case ..<180: TripSpace.group
        default: TripSpace.group * 2
        }
    }

    /// A title and a line of facts. A stay of an hour or more has room for a tip as well.
    static func ticketHeight(minutes: Int) -> CGFloat {
        shortTicketHeight + (minutes >= 60 ? TripSpace.line + TripType.bodyHeight : 0)
    }

    private static let shortTicketHeight = TripSpace.inset * 2 + TripType.cardTitleHeight + TripSpace.line + TripType.bodyHeight
}
