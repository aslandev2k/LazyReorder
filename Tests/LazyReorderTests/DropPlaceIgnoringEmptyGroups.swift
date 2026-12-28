import CoreGraphics
@testable import LazyReorder

extension DropPlace {
    /// The place in a list without empty groups, for a test that works it out anew.
    static func findIgnoringEmptyGroups(at pointer: CGPoint, in container: CGRect?, rows: [RowFrame<ItemID, GroupID>]) -> Self? {
        guard case .beside(let place) = DropTarget.find(at: pointer, in: container, rows: rows, emptyGroups: []) else { return nil }
        return place
    }
}
