import SwiftUI

/// The right side: who has room, in one sentence, and a card for each of the five.
struct SupportPeople: View {
    let layout: SupportPageLayout
    let desk: SupportDeskModel
    let drag: SupportDragState
    let refusals: RefusalReasons<SupportListID>

    var body: some View {
        let cardLayout = SupportCardLayout(size: layout.cardSize, isNarrow: layout.isNarrow)
        VStack(alignment: .leading, spacing: SupportSpace.card) {
            SupportPeopleHeading(desk: desk, drag: drag, refusals: refusals)
            VStack(spacing: SupportSpace.part) {
                ForEach(desk.people) { person in
                    SupportPersonCard(
                        person: person, requests: desk.shownRequests[.person(person.id)] ?? [], layout: cardLayout, desk: desk, drag: drag, refusals: refusals
                    )
                }
            }
        }
        .frame(width: layout.cardSize.width)
    }
}

/// Who has room now. While a request is held: who can take it, and why not at this place in someone's list.
private struct SupportPeopleHeading: View {
    let desk: SupportDeskModel
    let drag: SupportDragState
    let refusals: RefusalReasons<SupportListID>

    var body: some View {
        let words = drag.isRequestHeld ? SupportWords.help(from: drag.helperNames)
            : SupportWords.day(of: desk.people) { desk.shownRequests[.person($0.id)]?.count ?? 0 }
        SupportHeading(
            title: desk.isLoaded ? words.headline : " ", titleFont: SupportFont.section, isTitleLit: !drag.helperNames.isEmpty,
            detail: desk.isLoaded ? placeRefusal ?? words.detail : " ", isDetailStrong: placeRefusal != nil
        )
        .padding(.leading, SupportSpace.card)
    }

    private var placeRefusal: String? {
        guard let listID = drag.refusingListID, case .person(let personID) = listID, drag.answer(of: personID) == .canHelp else { return nil }
        return refusals.refusalReason(for: listID)
    }
}
