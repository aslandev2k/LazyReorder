import Observation

/// The case that is open, with its lists as they are now.
@Observable final class DemoDesk {
    private(set) var current: DemoCase
    private(set) var model: DemoModel
    private(set) var hand: HandRecording

    init(_ first: DemoCase = .first) {
        let model = DemoModel(first)
        current = first
        self.model = model
        hand = HandRecording(model: model)
    }

    /// Opens a case as it is at the start.
    func open(_ next: DemoCase) {
        hand.turn(false)
        let model = DemoModel(next)
        current = next
        self.model = model
        hand = HandRecording(model: model)
    }

    func startOver() { open(current) }
}

extension DemoModel {
    convenience init(_ demoCase: DemoCase) {
        self.init(lists: demoCase.lists, way: demoCase.way(), look: demoCase.look, change: demoCase.change)
    }

    /// One call of the move in words.
    func words(for call: MoveCall) -> String {
        let group = (long + short).first { $0.id == call.group }?.name ?? "group \(call.group)"
        let place = call.before.map { "before Item \($0)" } ?? "at the end"
        return "Item \(call.item) into \(group), \(place)\(call.changed ? "" : " (nothing changed)")"
    }
}
