import Observation

/// The case that is open, with its lists as they are now.
@Observable final class DemoSession {
    private(set) var current: DemoCase
    private(set) var model: DemoModel
    private(set) var manualRecording: ManualDragRecording

    init(_ first: DemoCase = .first) {
        let model = DemoModel(first)
        current = first
        self.model = model
        manualRecording = ManualDragRecording(model: model)
    }

    /// Opens a case as it is at the start.
    func open(_ next: DemoCase) {
        manualRecording.setRecording(false)
        let model = DemoModel(next)
        current = next
        self.model = model
        manualRecording = ManualDragRecording(model: model)
    }

    func startOver() { open(current) }
}

extension DemoModel {
    convenience init(_ demoCase: DemoCase) {
        self.init(lists: demoCase.lists, provider: demoCase.provider(), look: demoCase.look, change: demoCase.change)
    }

    /// One call of the move in words.
    func words(for call: MoveCall) -> String {
        let group = (firstList + secondList).first { $0.id == call.group }?.name ?? "group \(call.group)"
        let place = call.before.map { "before Item \($0)" } ?? "at the end"
        return "Item \(call.item) into \(group), \(place)\(call.didChangeOrder ? "" : " (nothing changed)")"
    }
}
