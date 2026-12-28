import Observation

/// What the rows with controls were told, by the number of their item: a check looks into it.
@Observable final class ControlLog {
    @ObservationIgnored var rowClicks: [Int: Int] = [:]
    @ObservationIgnored var buttonClicks: [Int: Int] = [:]
    @ObservationIgnored var texts: [Int: String] = [:]
    /// The rows the pointer is over: one, or none.
    @ObservationIgnored private(set) var hovered: Set<Int> = []
    /// Each row the pointer came over or left, in order.
    @ObservationIgnored var hoverChanges: [Int] = []
    /// The item whose row has no button now: a check takes it away while it is pressed.
    var itemWithoutButton: Int?

    func hover(_ item: Int, _ isOver: Bool) {
        if isOver { hovered.insert(item) } else { hovered.remove(item) }
        hoverChanges.append(item)
    }
}
