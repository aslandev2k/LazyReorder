import SwiftUI

/// The person at the left of their card: name, what they know, and how full their day is.
struct SupportPersonPanel: View {
    let person: SupportPerson
    let requestCount: Int
    let layout: SupportCardLayout
    let desk: SupportDeskModel
    let drag: SupportDragState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    private var listID: SupportListID { .person(person.id) }
    private var answer: SupportAnswer { drag.answer(of: person.id) }
    private var isTaking: Bool { drag.takingListID == listID && answer == .canHelp }
    private var isSteppingBack: Bool { if case .cannotHelp = answer { true } else { false } }

    var body: some View {
        VStack(alignment: .leading, spacing: SupportSpace.part) {
            HStack(spacing: SupportSpace.part) {
                SupportPersonCircle(person: person, size: layout.circleSize, isLit: answer == .canHelp, isDimmed: isSteppingBack || person.isAway)
                    .animation(drag.isRequestHeld && !reduceMotion ? .easeOut(duration: 0.18) : nil, value: answer)
                VStack(alignment: .leading, spacing: SupportSpace.line) {
                    Text(person.name)
                        .font(SupportFont.cardTitle(isNarrow: layout.isNarrow))
                        .foregroundStyle(isSteppingBack ? SupportPaint.quietText : SupportPaint.text)
                    Text(SupportWords.topics(of: person))
                        .font(layout.isNarrow ? SupportFont.small : SupportFont.text)
                        .foregroundStyle(answer == .canHelp ? SupportPaint.text : SupportPaint.quietText)
                }
                .fixedSize()
            }
            VStack(alignment: .leading, spacing: SupportSpace.line) {
                HStack(alignment: .firstTextBaseline, spacing: SupportSpace.word) {
                    Text(words).font(SupportFont.text).foregroundStyle(isSteppingBack ? SupportPaint.quietText : SupportPaint.text)
                    Spacer(minLength: 0)
                    if showsKey { Text("Press \(person.id)").font(SupportFont.small).foregroundStyle(SupportPaint.quietText) }
                }
                .lineLimit(1)
                SupportPersonLoad(person: person, requestCount: requestCount, showsNext: answer == .canHelp, height: layout.barHeight)
                    .opacity(isSteppingBack ? 0.5 : 1)
            }
        }
        .padding(.leading, SupportSpace.card)
        .padding(.trailing, SupportSpace.word)
        .padding(.vertical, SupportSpace.card)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .help("Press \(person.id) to give the selected request to \(person.firstName)")
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(person.name)
        .accessibilityLabel("\(person.name). \(SupportWords.topics(of: person)). \(words). Has \(requestCount) of \(person.limit)\(takesSelected ? ". Press \(person.id) to give them the selected request" : "")")
    }

    /// The key shows at those who can take the selected request, and where one asks for it with the pointer.
    private var showsKey: Bool { !drag.isRequestHeld && (isHovered || takesSelected) }
    private var takesSelected: Bool { desk.helperIDsForSelected.contains(person.id) }

    private var words: String {
        if isTaking { return "Let go here" }
        // The person can take the request, but not at this place in the list. Why is said above and at the pointer.
        if drag.refusingListID == listID, answer == .canHelp { return "Try another place" }
        return answer == .canHelp ? "Can take this" : SupportWords.day(of: person, whoHas: requestCount)
    }
}

/// The initials in the color of the person, with a ring of light while they can take the held request.
struct SupportPersonCircle: View {
    let person: SupportPerson
    let size: CGFloat
    var isLit = false
    var isDimmed = false

    var body: some View {
        PersonPicture(name: person.name) { initials in
            Text(initials)
                .font(SupportFont.text)
                .foregroundStyle(isDimmed ? SupportPaint.color(of: person) : SupportPaint.ink)
                .frame(width: size, height: size)
                .background(SupportPaint.color(of: person).opacity(isDimmed ? 0.18 : 1), in: .circle)
                .overlay { Circle().strokeBorder(SupportPaint.lamp, lineWidth: 2).padding(-SupportSpace.line).opacity(isLit ? 1 : 0) }
        }
    }
}

/// How full a day is: a part of the bar for each request that fits in, filled for each that is there.
struct SupportPersonLoad: View {
    let person: SupportPerson
    let requestCount: Int
    /// The held request as one more, in the light.
    let showsNext: Bool
    let height: CGFloat

    var body: some View {
        HStack(spacing: SupportSpace.line) {
            ForEach(0..<person.limit, id: \.self) { place in Capsule().fill(color(ofPart: place)) }
        }
        .frame(height: height)
    }

    private func color(ofPart place: Int) -> Color {
        if showsNext, place == requestCount { return SupportPaint.lamp }
        return place < requestCount ? SupportPaint.color(of: person).opacity(person.isAway ? 0.45 : 1) : SupportPaint.text.opacity(0.14)
    }
}
