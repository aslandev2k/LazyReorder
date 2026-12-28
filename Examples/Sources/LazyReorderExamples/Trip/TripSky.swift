import SwiftUI

/// Where a row of a day has everything. The heights follow from the times alone, so the sky, the ticket, the path and the
/// picture in the hand all agree without asking each other.
nonisolated struct TripRowLayout: Equatable {
    /// Left of the tickets, where the times stand.
    static let timeWidth: CGFloat = 136
    static let margin: CGFloat = 28
    static let widestTicket: CGFloat = 560

    let visit: TripVisit
    let spaceAbove: CGFloat
    let ticketHeight: CGFloat
    let spaceBelow: CGFloat
    let light: TripLightRun

    var height: CGFloat { spaceAbove + ticketHeight + spaceBelow }

    init(_ visits: [TripVisit], at index: Int) {
        visit = visits[index]
        spaceAbove = Self.spaceAbove(visit)
        ticketHeight = Self.ticketHeight(minutes: visit.ends - visit.starts)
        spaceBelow = index == visits.count - 1 ? 32 : 12
        let starts = Double(visit.starts.minutes), ends = Double(visit.ends.minutes)
        // The light between two entries is shared by their two rows, each with as much of it as it has of the space.
        let next = index == visits.count - 1 ? nil : visits[index + 1]
        let endOfRow = next.map { Self.minutes(from: visits[index].ends, to: $0.starts, share: 12 / (12 + Self.spaceAbove($0))) }
        light = TripLightRun(marks: [
            // Before the first entry and after the last one some light is left, as a day has no edge.
            .init(y: 0, minutes: index == 0 ? starts - 25 : Self.minutes(from: visits[index - 1].ends, to: visit.starts, share: 12 / (12 + spaceAbove))),
            .init(y: spaceAbove, minutes: starts),
            .init(y: spaceAbove + ticketHeight, minutes: ends),
            .init(y: spaceAbove + ticketHeight + spaceBelow, minutes: endOfRow ?? ends + 30),
        ])
    }

    /// Below an entry and its way. Free time is seen as sky.
    private static func spaceAbove(_ visit: TripVisit) -> CGFloat { visit.way == nil ? 28 : 36 + min(60, CGFloat(visit.minutesToSpare / 4)) }

    private static func minutes(from end: TripTime, to start: TripTime, share: CGFloat) -> Double {
        Double(end.minutes) + Double(start - end) * share
    }

    static func ticketHeight(minutes: Int) -> CGFloat { max(64, ((40 + CGFloat(minutes) * 0.56) / 4).rounded() * 4) }

    static func ticketWidth(inRowOfWidth width: CGFloat) -> CGFloat { min(widestTicket, width - timeWidth - margin) }
}

/// The light down a piece of a day: which minute it is at some heights, and between them.
nonisolated struct TripLightRun: Equatable {
    struct Mark: Equatable {
        let y: CGFloat
        let minutes: Double
    }

    let marks: [Mark]

    /// Many marks between the given ones. A minute is not as high beside a ticket as between two, so the speed changes
    /// at each mark: it does so little by little, never backwards, and the line of the sun has no corner there.
    var samples: [Mark] {
        guard let last = marks.last, marks.count > 1 else { return marks }
        let speeds = zip(marks, marks.dropFirst()).map { ($1.minutes - $0.minutes) / max($1.y - $0.y, 1) }
        let speedsAtMarks = marks.indices.map { index -> Double in
            guard index > 0, index < speeds.count else { return speeds[index == 0 ? 0 : speeds.count - 1] }
            let before = speeds[index - 1], after = speeds[index]
            return before + after == 0 ? 0 : 2 * before * after / (before + after)
        }
        let stepCount = 12
        return speeds.indices.flatMap { index in
            (0..<stepCount).map { step in
                let from = marks[index], to = marks[index + 1], height = to.y - from.y, t = Double(step) / Double(stepCount)
                let square = t * t, cube = square * t
                let minutes = from.minutes * (2 * cube - 3 * square + 1) + to.minutes * (3 * square - 2 * cube)
                    + height * (speedsAtMarks[index] * (cube - 2 * square + t) + speedsAtMarks[index + 1] * (cube - square))
                return Mark(y: from.y + height * t, minutes: minutes)
            }
        } + [last]
    }
}

/// A piece of the sky, from the hour at its top to the hour at its foot, with the shade that leaves it as the sun rises
/// and comes back as it sets.
struct TripSky: View {
    let light: TripLightRun
    let isRaining: Bool

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
            .overlay { TripShade(light: light).fill(.black.opacity(isRaining ? 0.12 : 0.17)) }
            .overlay { if isRaining { TripRain().stroke(.white.opacity(0.16), lineWidth: 1) } }
            .accessibilityHidden(true)
    }

    private var stops: [Gradient.Stop] {
        guard let last = light.marks.last, last.y > 0 else { return [] }
        return light.samples.map { sample in
            let time = TripTime(minutes: Int(sample.minutes.rounded()))
            return Gradient.Stop(color: TripLight.sky(at: time, isRaining: isRaining).color, location: sample.y / last.y)
        }
    }
}

/// The part of the ground the sun does not reach. Its edge is the height of the sun: far left at noon, all of the width
/// at night.
nonisolated struct TripShade: Shape {
    let light: TripLightRun

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            for sample in light.samples {
                let sun = TripLight.sunHeight(atMinutes: sample.minutes)
                path.addLine(to: CGPoint(x: rect.minX + rect.width * (1 - 0.8 * sun), y: rect.minY + sample.y))
            }
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// Slanted lines, the same in every row, so that they go on from one to the next.
nonisolated struct TripRain: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for (row, y) in stride(from: rect.minY, to: rect.maxY, by: 18).enumerated() {
                for x in stride(from: rect.minX + CGFloat(row * 37 % 29), to: rect.maxX, by: 29) {
                    path.move(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x - 3, y: min(y + 11, rect.maxY)))
                }
            }
        }
    }
}

/// A day in one line: the planned hours in their light, the free ones dark. It says at a glance how full the day is.
struct TripDayStrip: View {
    let visits: [TripVisit]
    let isRaining: Bool
    /// Where a held entry would be, and the day around it.
    var landing: TripDragNotes.Landing?

    var body: some View {
        Canvas { canvas, size in
            let first = TripTime(6), last = TripTime(24)
            func x(_ time: TripTime) -> CGFloat { size.width * CGFloat(time - first) / CGFloat(last - first) }
            let band = CGRect(x: 0, y: 0, width: size.width, height: size.height - 6)
            canvas.fill(Path(band), with: .color(.black.opacity(0.35)))
            // The held entry in it moves those after it, so the day is drawn as it would be.
            for visit in landing?.visits ?? visits {
                let sky = [visit.starts, TripTime(minutes: (visit.starts.minutes + visit.ends.minutes) / 2), visit.ends]
                    .map { TripLight.sky(at: $0, isRaining: isRaining).mixed(with: TripInk.paper, share: 0.18).color }
                let from = x(visit.starts), to = x(visit.ends)
                canvas.fill(
                    Path(CGRect(x: from, y: 0, width: max(2, to - from - 1), height: band.height)),
                    with: .linearGradient(Gradient(colors: sky), startPoint: CGPoint(x: from, y: 0), endPoint: CGPoint(x: to, y: 0))
                )
            }
            for hour in stride(from: 6, through: 24, by: 3) {
                let tick = CGRect(x: min(x(TripTime(hour)), size.width - 1), y: band.maxY + 2, width: 1, height: hour % 6 == 0 ? 4 : 2)
                canvas.fill(Path(tick), with: .color(TripInk.quiet.color))
            }
            if let landing {
                let box = CGRect(x: x(landing.starts), y: 0, width: x(landing.ends) - x(landing.starts), height: band.height).insetBy(dx: 1, dy: 1)
                canvas.stroke(Path(box), with: .color(TripInk.paper.color), lineWidth: 2)
            }
        }
        .accessibilityHidden(true)
    }
}
