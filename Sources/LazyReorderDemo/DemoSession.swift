import LazyReorder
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

    /// What was told of a drag in words.
    func words(for drag: LazyReorderDrag<Int, Int>) -> String {
        let item = "Item \(drag.itemID) of \(name(ofGroup: drag.source.groupID))"
        if drag.isInProgress {
            guard let groupID = drag.targetedGroupID else { return "\(item) is held over no group" }
            return "\(item) is held over \(name(ofGroup: groupID))\(drag.targetAcceptsHeldItem ? "" : ", which does not take it")"
        }
        return switch drag.event {
        case .dropped: "\(item) was dropped"
        case .droppedWithoutMove: "\(item) was let go, and nothing moves"
        default: "\(item): the drag was cancelled"
        }
    }

    /// One call of the move in words.
    func words(for call: MoveCall) -> String {
        let change = call.didChangeOrder ? "" : " (nothing changed)"
        if let source = call.source, let destination = call.destination {
            return "Item \(call.item) from \(words(for: source)) to \(words(for: destination))\(change)"
        }
        let place = call.before.map { "before Item \($0)" } ?? "at the end"
        return "Item \(call.item) into \(name(ofGroup: call.group)), \(place)\(change)"
    }

    private func words(for place: LazyReorderPlace<Int, Int>) -> String {
        let previous = place.previousItemID.map { "Item \($0)" } ?? "start"
        let next = place.nextItemID.map { "Item \($0)" } ?? "end"
        return "\(name(ofGroup: place.groupID)) index \(place.indexInGroup) (between \(previous) and \(next))"
    }

    private func name(ofGroup id: Int) -> String { (firstList + secondList).first { $0.id == id }?.name ?? "group \(id)" }
}
