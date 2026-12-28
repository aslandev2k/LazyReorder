import SwiftUI

/// The light down a piece of a day: which minute it is at some heights, and between them.
nonisolated struct TripLightRun: Equatable {
    struct Mark: Equatable {
        let y: CGFloat
        let minutes: Double
    }

    let marks: [Mark]

    /// Many marks between the given ones. A minute is not as high beside a ticket as between two, so the speed changes
    /// at each mark: it does so little by little and never backwards, so that no edge is seen in the sky.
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

/// A piece of the sky, from the hour at its top to the hour at its foot. The light comes from the right, so the times at
/// the left are read on the deep side of it.
struct TripSky: View {
    let light: TripLightRun
    let isRaining: Bool

    var body: some View {
        LinearGradient(stops: stops(TripLight.sky), startPoint: .top, endPoint: .bottom)
            .overlay {
                LinearGradient(stops: stops(TripLight.glow), startPoint: .top, endPoint: .bottom)
                    .mask { LinearGradient(stops: Self.glowFromTheRight, startPoint: .leading, endPoint: .trailing) }
            }
            .accessibilityHidden(true)
    }

    private static let glowFromTheRight: [Gradient.Stop] = (0...16).map { step in
        let x = Double(step) / 16
        return .init(color: .black.opacity(glowShare(at: x)), location: x)
    }

    /// How much of the glow there is, little by little, so that all that is written on the bare sky stands clear of it.
    /// - Parameter x: in shares of the width, from the left.
    nonisolated static func glowShare(at x: Double) -> Double { pow(max(x - 0.4, 0) / 0.6, 3) }

    private func stops(_ color: (TripTime, Bool) -> TripColor) -> [Gradient.Stop] {
        guard let last = light.marks.last, last.y > 0 else { return [] }
        return light.samples.map { sample in
            Gradient.Stop(color: color(TripTime(minutes: Int(sample.minutes.rounded())), isRaining).color, location: sample.y / last.y)
        }
    }
}

/// A closed day: its light from morning to night lies at the end of its heading, as a folded ribbon in the shade, clear of the words.
struct TripFoldedSky: View {
    let schedule: TripSchedule
    let isRaining: Bool

    var body: some View {
        let first = schedule.visits.first?.starts ?? schedule.ends, minutes = schedule.ends - first
        let steps = 24
        LinearGradient(
            stops: (0...steps).map { step in
                let share = Double(step) / Double(steps)
                return .init(color: TripLight.sky(at: first + minutes * step / steps, isRaining: isRaining).color, location: Self.start + (1 - Self.start) * share)
            },
            startPoint: .leading, endPoint: .trailing
        )
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: Self.start), .init(color: .black.opacity(0.6), location: 1)], startPoint: .leading, endPoint: .trailing
            )
        }
        .accessibilityHidden(true)
    }

    /// In shares of the width.
    private static let start = 0.4
}
