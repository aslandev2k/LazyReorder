import LazyReorder
import SwiftUI

/// A person on duty: who it is, how full their day is, and the requests they have.
struct SupportPersonCard: View {
    let person: SupportPerson
    let requests: [SupportRequest]
    let layout: SupportCardLayout
    let desk: SupportDeskModel
    let drag: SupportDragState
    let refusals: RefusalReasons<SupportListID>
    /// How many rows the list was scrolled up.
    @State private var scrolledRowCount = 0

    private var listID: SupportListID { .person(person.id) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            list
            SupportCardReason(person: person, layout: layout, drag: drag)
            SupportPersonPanel(person: person, requestCount: requests.count, layout: layout, desk: desk, drag: drag)
                .frame(width: layout.personWidth, height: layout.size.height)
                .modifier(SupportOpenToHeldRequest(drag: drag))
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .background { SupportCardLight(person: person, requestCount: requests.count, layout: layout, drag: drag) }
        .clipShape(.rect(cornerRadius: SupportCorner.card))
        .overlay { SupportCardEdge(person: person, drag: drag) }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    LazyReorderForEach(requests, in: listID, canDrag: { !$0.isLocked }, acceptsDrop: takes) { request in
                        SupportRequestRow(request: request, form: .line(height: SupportCardLayout.rowHeight, showsCustomer: layout.showsCustomers), desk: desk)
                    } empty: {
                        if desk.isLoaded { SupportEmptyList(person: person, airAbove: layout.airInRow) }
                    }
                }
            }
            .scrollIndicators(.never)
            // The list is as large as the card and keeps its rows beside the person. Over a margin a request means the
            // nearest place in the list, so one can aim at the person. The rules can still refuse that place, as the one
            // above important requests.
            .contentMargins(
                .all,
                EdgeInsets(
                    top: layout.marginAboveRows, leading: layout.personWidth, bottom: layout.marginBelowRows(of: requests.count), trailing: SupportCardLayout.marginBesideRows
                ),
                for: .scrollContent
            )
            .onScrollGeometryChange(for: Int.self) { list in
                Int(((list.contentOffset.y + list.contentInsets.top) / SupportCardLayout.rowHeight).rounded())
            } action: { _, count in
                scrolledRowCount = count
            }
            // No row is cut: those above and below are left out, but for the air in them, which the line of a drop needs.
            .mask {
                Rectangle()
                    .padding(.top, layout.marginAboveRows - layout.airInRow)
                    .padding(.bottom, layout.marginBelowRows(of: requests.count) - layout.airInRow)
            }
            .overlay(alignment: .topLeading) { restOfRows(proxy) }
            .background { SupportRowRevealer(listID: listID, desk: desk, proxy: proxy) }
        }
    }

    /// Over the rows that are left out: how many there are, and a click shows them. It keeps clicks from those rows, or one
    /// could take a request that one does not see.
    @ViewBuilder private func restOfRows(_ proxy: ScrollViewProxy) -> some View {
        if requests.count > layout.wholeRowCount {
            let seenRowCount = layout.seenRowCount(of: requests.count), belowCount = max(requests.count - seenRowCount - scrolledRowCount, 0)
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.contentShape(.rect).frame(height: layout.marginAboveRows).onTapGesture {}
                Spacer(minLength: 0).allowsHitTesting(false)
                Button(belowCount > 0 ? "\(belowCount) more" : "\(scrolledRowCount) more above") {
                    if let end = belowCount > 0 ? requests.last : requests.first { proxy.scrollTo(end.id) }
                }
                .buttonStyle(SupportRestOfRowsStyle())
                .frame(height: layout.marginBelowRows(of: requests.count), alignment: .top)
            }
            .padding(.leading, layout.personWidth)
            .modifier(SupportOpenToHeldRequest(drag: drag))
        }
    }

    /// Whether this person takes the request at all. A list that says no here is not asked about its places, so the
    /// reason is noted here too.
    private func takes(_ request: SupportRequest) -> Bool {
        let reason = SupportRules.refusalReason(for: request, givenTo: person, whoHas: requests.count)
        return refusals.allowsMove(intoGroupID: listID, notingRefusalReason: reason)
    }
}

/// "2 more", in the place of a row and as wide as one.
private struct SupportRestOfRowsStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration) }

    private struct Face: View {
        let configuration: Configuration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .font(SupportFont.text)
                .foregroundStyle(isHovered || configuration.isPressed ? SupportPaint.text : SupportPaint.quietText)
                .padding(.leading, SupportSpace.word)
                .frame(maxWidth: .infinity, minHeight: SupportCardLayout.rowHeight, alignment: .leading)
                .contentShape(.rect)
                .onHover { isHovered = $0 }
                .focusEffectDisabled(false)
        }
    }
}

/// The person and the words about the rest of the rows lie over the list. At rest this keeps clicks from the list; while a request is held it lets it through to
/// the list, which finds the place for it.
private struct SupportOpenToHeldRequest: ViewModifier {
    let drag: SupportDragState

    func body(content: Content) -> some View { content.allowsHitTesting(!drag.isRequestHeld) }
}

/// The light on a person's card. At rest there is as much of it as there is room in their day. While a request is held it
/// goes on for those who can take it, and out for the others.
private struct SupportCardLight: View {
    let person: SupportPerson
    let requestCount: Int
    let layout: SupportCardLayout
    let drag: SupportDragState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let answer = drag.answer(of: person.id)
        ZStack {
            isRefusing(answer) ? SupportPaint.shadedCard : SupportPaint.card
            RadialGradient(
                colors: [1, 0.55, 0.2, 0].map { SupportPaint.glow.opacity(brightness(answer) * $0) },
                center: UnitPoint(x: (SupportSpace.card + layout.circleSize / 2) / layout.size.width, y: 0), startRadius: 0, endRadius: layout.size.width * 0.72
            )
        }
        // The light goes on softly. It goes out with the drop, which stands still at once.
        .animation(drag.isRequestHeld && !reduceMotion ? .easeOut(duration: 0.18) : nil, value: answer)
    }

    private func isRefusing(_ answer: SupportAnswer) -> Bool { if case .cannotHelp = answer { true } else { false } }

    private func brightness(_ answer: SupportAnswer) -> Double {
        switch answer {
        case .canHelp: 0.32
        case .cannotHelp: 0
        case .none:
            if person.isAway || drag.isRequestHeld { 0 } else { 0.2 * max(1 - Double(requestCount) / Double(person.limit), 0) }
        }
    }
}

/// The edge of the card where the held request would be dropped now.
private struct SupportCardEdge: View {
    let person: SupportPerson
    let drag: SupportDragState

    var body: some View {
        let isTaking = drag.takingListID == .person(person.id) && drag.answer(of: person.id) == .canHelp
        RoundedRectangle(cornerRadius: SupportCorner.card)
            .strokeBorder(isTaking ? SupportPaint.lamp : .clear, lineWidth: 2)
            .allowsHitTesting(false)
    }
}

/// Why this person can't take the held request, over their list from the moment it is held. Under the pointer it says
/// also what would work.
private struct SupportCardReason: View {
    let person: SupportPerson
    let layout: SupportCardLayout
    let drag: SupportDragState

    var body: some View {
        if case .cannotHelp(let reason) = drag.answer(of: person.id) {
            let isTargeted = drag.targetedListID == .person(person.id)
            VStack(alignment: .leading, spacing: SupportSpace.line) {
                Text(reason).foregroundStyle(isTargeted ? SupportPaint.text : SupportPaint.quietText)
                Text(SupportWords.otherHelp(from: drag.helperNames)).foregroundStyle(SupportPaint.lamp).opacity(isTargeted ? 1 : 0)
            }
            .font(SupportFont.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, SupportSpace.word)
            .padding(.trailing, SupportSpace.card)
            .padding(.top, layout.marginAboveRows + layout.airInRow)
            .frame(width: layout.size.width - layout.personWidth, height: layout.size.height, alignment: .topLeading)
            .background(SupportPaint.shadedCard)
            .padding(.leading, layout.personWidth)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(reason). \(SupportWords.otherHelp(from: drag.helperNames))")
        }
    }
}

private struct SupportEmptyList: View {
    let person: SupportPerson
    let airAbove: CGFloat

    var body: some View {
        LazyReorderGroupReader(of: SupportListID.person(person.id)) { group in
            let isTaking = group.isTargeted && group.acceptsHeldItem
            VStack(alignment: .leading, spacing: SupportSpace.line) {
                Text("Nothing on \(person.firstName)'s list").foregroundStyle(SupportPaint.text)
                Text(person.isAway ? "Back at \(person.awayUntil ?? "")" : isTaking ? "This would be the first" : "Drop a request here")
                    .foregroundStyle(SupportPaint.quietText)
            }
            .font(SupportFont.text)
            .padding(.horizontal, SupportSpace.word)
            .padding(.top, airAbove)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A mask that fades out the end of a list.
struct SupportFadeBelow: View {
    let height: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: height)
        }
    }
}
