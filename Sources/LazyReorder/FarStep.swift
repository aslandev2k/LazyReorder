/// The steps that bring a list to a row that is not built near any more, after SwiftUI has lost its place among rows of
/// very different heights.
///
/// A far step goes by the mean height of the list. SwiftUI changes its guess of the heights with each one, so the next
/// is longer or shorter by how far the last one went. A plain rule: it is told how many rows are still to go and how
/// long it has looked, and knows no list and no clock.
nonisolated struct FarStep {
    /// So long the place is looked for. Then the list stays as SwiftUI left it, and the way back to the rows it showed
    /// has a limit of its own, as long again. So the whole can take twice this, and more where one step is far slower
    /// than all before it: the time is looked at only between two steps.
    static let longest = 0.05
    /// So few rows are gone by their views: a step by the mean height could pass them again and again.
    static let fewRows = 6

    enum Way: Equatable {
        /// By so many rows of the mean height of the list, below 0 up.
        case far(Double)
        /// Until the built row that is nearest to the wanted one is at the other edge of the view.
        case byViews(isDown: Bool)
        /// Nothing to go by, or the last step did not move the list: on toward the wanted row by most of a view.
        case onward(isDown: Bool)
        /// The time is up.
        case stop
    }

    /// How long it may look, and how many steps it may take.
    private let time: Double, steps: Int
    private var made = 0
    /// Whether the wanted row was below, as far as was last known.
    private var isDown: Bool
    /// The seconds told last, and the longest a step has taken.
    private var last = 0.0, slowest = 0.0
    /// How much longer or shorter than the mean height asks for.
    private var gain = 1.0
    /// How many rows the last step was meant to go, if it was a far one.
    private var meant: Int?

    /// - Parameter isDown: whether the wanted row is below, as far as is known before any row tells.
    init(isDown: Bool = false, time: Double = longest, steps: Int = .max) {
        self.isDown = isDown
        self.time = time
        self.steps = steps
    }

    /// - Parameters:
    ///   - rows: how many rows below the nearest one in view the wanted row is. `nil`: no row is in view.
    ///   - moved: whether the last step moved the list.
    ///   - seconds: since the search began.
    mutating func next(rows: Int?, moved: Bool = true, seconds: Double) -> Way {
        if made > 0 { slowest = max(slowest, seconds - last) }
        last = seconds
        // The next step may take as long as the slowest so far, and so may putting the list back.
        guard made < steps, seconds + 2 * slowest < time else { return .stop }
        made += 1
        if let rows, rows != 0 { isDown = rows > 0 }
        guard moved, let rows else {
            meant = nil
            return .onward(isDown: isDown)
        }
        if let meant {
            let went = meant - rows
            let change = went == 0 ? 2 : went.signum() != meant.signum() ? 0.5 : min(4, max(0.1, Double(meant) / Double(went)))
            gain = min(4, max(0.02, gain * change))
        }
        guard abs(rows) > Self.fewRows else {
            meant = nil
            return .byViews(isDown: rows > 0)
        }
        meant = rows
        return .far(Double(rows) * gain)
    }
}
