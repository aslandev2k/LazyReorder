import LazyReorder
import SwiftUI

/// Why each group refuses the held item, as the page's rule said when the library asked.
///
/// In `allowsMove:` give it what the rule says, show the reason with a `RefusalReasonReader`, and forget the reasons
/// when a drag is over:
///
/// ```swift
/// allowsMove: { card, move in
///     refusals.allowsMove(intoGroupID: move.destination.groupID, notingRefusalReason: rule(card, move))
/// } onDragChange: { drag in
///     if !drag.isInProgress { refusals.forgetReasons() }
/// }
/// ```
///
/// A group that refuses with `acceptsDrop` is not asked about with `allowsMove:`: note its reason there, the same way.
@Observable final class RefusalReasons<GroupID: Hashable & Sendable> {
    /// What the rule said last.
    @ObservationIgnored private var notedReasons: [GroupID: String] = [:]
    /// What a reader shows. It follows right after, as `allowsMove:` may change nothing that a view reads.
    private var shownReasons: [GroupID: String] = [:]

    /// The answer for `allowsMove:`, with what the rule said kept for the group.
    /// - Parameter refusalReason: what the rule says of a move into the group. `nil`: it may be made.
    func allowsMove(intoGroupID groupID: GroupID, notingRefusalReason refusalReason: String?) -> Bool {
        if notedReasons[groupID] != refusalReason {
            notedReasons[groupID] = refusalReason
            Task { shownReasons[groupID] = notedReasons[groupID] }
        }
        return refusalReason == nil
    }

    func refusalReason(for groupID: GroupID) -> String? { shownReasons[groupID] }

    /// So that no drag shows what was said in the one before.
    func forgetReasons() {
        notedReasons = [:]
        shownReasons = [:]
    }
}

/// Shows why the group under the pointer refuses the held item, in a view of the page's own. Put it in an `overlay`
/// of the group's view, so that no row moves while an item is held. It takes no click.
struct RefusalReasonReader<GroupID: Hashable & Sendable, Content: View>: View {
    private let groupID: GroupID
    private let reasons: RefusalReasons<GroupID>
    private let content: (String) -> Content

    init(of groupID: GroupID, in reasons: RefusalReasons<GroupID>, @ViewBuilder content: @escaping (String) -> Content) {
        self.groupID = groupID
        self.reasons = reasons
        self.content = content
    }

    var body: some View {
        LazyReorderGroupReader(of: groupID) { group in
            if group.isTargeted, !group.acceptsHeldItem, let reason = reasons.refusalReason(for: groupID) {
                content(reason)
            }
        }
        // An overlay that takes clicks keeps the list under it from scrolling at its edges.
        .allowsHitTesting(false)
    }
}
