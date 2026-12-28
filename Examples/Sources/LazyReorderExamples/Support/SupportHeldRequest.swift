import SwiftUI

/// What follows the pointer: the request as a note on light paper, close under the lamp. It is drawn anew and is not the
/// picture of the row, so it is as small as a note, and says what would happen here.
struct SupportHeldRequest: View {
    let request: SupportRequest
    let isNarrow: Bool
    let desk: SupportDeskModel
    let drag: SupportDragState
    let refusals: RefusalReasons<SupportListID>

    static let width: CGFloat = 288
    /// A picture drawn anew is held at the same part of its height as the row was. With clear space above, the pointer and
    /// the line are mostly above the paper and not across its words.
    private static let clearHeightAbove: CGFloat = 72

    var body: some View {
        VStack(alignment: .leading, spacing: SupportSpace.line) {
            Text(request.subject).font(SupportFont.cardTitle(isNarrow: isNarrow)).foregroundStyle(SupportPaint.ink)
            Text(words).font(SupportFont.text).foregroundStyle(isTaken ? SupportPaint.ink : SupportPaint.quietInk)
        }
        .lineLimit(1)
        .padding(.horizontal, SupportSpace.card)
        .padding(.vertical, SupportSpace.part)
        .frame(width: Self.width, alignment: .leading)
        // The shadow is that of the paper. Around the whole it would fall from the letters too.
        .background { RoundedRectangle(cornerRadius: SupportCorner.control).fill(SupportPaint.paper).shadow(color: .black.opacity(0.5), radius: 14, y: 8) }
        .padding(.top, Self.clearHeightAbove)
    }

    private var isTaken: Bool { drag.takingListID != nil && drag.takingListID != drag.sourceListID }

    private var words: String {
        if let listID = drag.takingListID, isTaken {
            guard case .person(let personID) = listID, let person = desk.people.first(where: { $0.id == personID }) else { return "Let go to put it back in the queue" }
            return "Let go to give it to \(person.firstName)"
        }
        if let listID = drag.refusingListID, let reason = refusals.refusalReason(for: listID) { return reason }
        return "\(request.customer), \(SupportWords.timeLeft(minutes: request.minutesLeft))"
    }
}

#Preview {
    SupportHeldRequest(
        request: SupportRequest(id: 47_919, subject: "Whole team is locked out", customer: "Sundial Hotels", topic: .login, plan: "Corp", minutesLeft: 9, isImportant: true), isNarrow: false,
        desk: SupportDeskModel(), drag: SupportDragState(), refusals: RefusalReasons()
    )
    .padding(SupportSpace.area)
    .background(SupportPaint.desk)
    .preferredColorScheme(.dark)
}
