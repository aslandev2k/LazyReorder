import LazyReorder
import SwiftUI

/// What a person's card says while a request is held.
enum SupportAnswer: Equatable {
    /// No request is held, or this person has the held one.
    case none
    case canHelp
    case cannotHelp(reason: String)
}

/// What a drag does, for the few small views that show it. The views with the lists never read it.
@Observable final class SupportDragState {
    private(set) var heldRequest: SupportRequest?
    /// Where the held request was taken from. `nil`: none is held.
    private(set) var sourceListID: SupportListID?
    /// Who can take the held request, by first name.
    private(set) var helperNames: [String] = []
    private(set) var targetedListID: SupportListID?
    /// The list that would take the request where the pointer is.
    private(set) var takingListID: SupportListID?
    private var answersByPersonID: [SupportPerson.ID: SupportAnswer] = [:]

    var isRequestHeld: Bool { heldRequest != nil }

    func answer(of personID: SupportPerson.ID) -> SupportAnswer { answersByPersonID[personID] ?? .none }

    /// The list under the pointer that refuses the request where the pointer is.
    var refusingListID: SupportListID? { takingListID == nil ? targetedListID : nil }

    func note(_ drag: LazyReorderDrag<SupportRequest.ID, SupportListID>, in store: SupportRequestStore) {
        guard drag.isInProgress else {
            (heldRequest, sourceListID, targetedListID, takingListID) = (nil, nil, nil, nil)
            (helperNames, answersByPersonID) = ([], [:])
            return
        }
        // Who can help is said from the moment a request is held, so that one sees where it can go before going there.
        if drag.event == .began, let request = store.requestsByID[drag.itemID] {
            (heldRequest, sourceListID) = (request, drag.source.groupID)
            helperNames = SupportRules.helperNames(for: request, in: store)
            for person in store.people where drag.source.groupID != .person(person.id) {
                let reason = SupportRules.refusalReason(for: request, givenTo: person, whoHas: store.requestCount(in: .person(person.id)))
                answersByPersonID[person.id] = reason.map { .cannotHelp(reason: $0) } ?? .canHelp
            }
        }
        targetedListID = drag.targetedGroupID
        takingListID = drag.targetAcceptsHeldItem ? drag.targetedGroupID : nil
    }
}
