import LazyReorder
import SwiftUI

/// A person on duty as the sign of a gate: yellow with black type, and the number, which is also the key that sends a
/// request there, as large as the sign.
struct SupportGateSign: View {
    let person: SupportPerson
    let requests: [SupportRequest]
    let size: CGSize
    let desk: SupportDeskModel
    let drag: SupportDragState
    let refusals: RefusalReasons<SupportListID>
    /// How many rows the list was scrolled up.
    @State private var scrolledRowCount = 0

    /// The rows begin below it. That keeps those of the topmost sign clear of the window's title bar.
    static let headHeight: CGFloat = 52
    private static let trailingMargin: CGFloat = 16

    private var listID: SupportListID { .person(person.id) }
    private var ink: SupportPaint { person.isAway ? .signal : .ink }
    private var ground: SupportPaint { person.isAway ? .unlitSignal : .signal }
    private var numberWidth: CGFloat { (size.height * 0.66).rounded() }
    private var rowLayout: SupportRowLayout {
        .sign(size: CGSize(width: size.width - numberWidth - Self.trailingMargin, height: size.height), isLit: !person.isAway)
    }
    /// As many as are seen from top to bottom, with a strip below them that says how many more there are.
    private var wholeRowCount: Int { Int((size.height - Self.headHeight - 15) / rowLayout.rowHeight) }
    private var stripHeight: CGFloat { size.height - Self.headHeight - CGFloat(wholeRowCount) * rowLayout.rowHeight }

    var body: some View {
        ZStack(alignment: .topLeading) {
            list
            HStack(alignment: .top, spacing: 0) {
                SupportGateNumber(person: person, height: size.height)
                    .frame(width: numberWidth, height: size.height)
                head
                    .padding(.leading, SupportRowLayout.markWidth)
                    .padding(.trailing, Self.trailingMargin)
                    .frame(height: Self.headHeight)
                    // Rows that are scrolled up lie under it.
                    .background(ground.color)
            }
            .modifier(SupportOpenToHeldRequest(drag: drag))
        }
        .frame(width: size.width, height: size.height)
        .background(ground.color)
        .overlay { SupportClosedGate(person: person, numberWidth: numberWidth, height: size.height, drag: drag) }
        .overlay(alignment: .topTrailing) { refusedPlace }
    }

    private var head: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: -2) {
                Text(person.name).font(SupportFont.bold(20)).help(person.name)
                Text(person.topics.map(\.title).joined(separator: "  ").uppercased())
                    .font(SupportFont.medium(12))
                    .help("Takes \(person.topics.map(\.title).formatted(.list(type: .and)))")
            }
            .lineLimit(1)
            .foregroundStyle(ink.color)
            Spacer(minLength: 0)
            if let awayUntil = person.awayUntil {
                Text("AWAY\nTO \(awayUntil)").font(SupportFont.bold(12)).multilineTextAlignment(.trailing).foregroundStyle(ink.color)
            }
            SupportFlapCount(
                text: "\(requests.count)/\(person.limit)", cellCount: 3, size: .load, ink: person.isAway ? .ink : .signal, flap: person.isAway ? .signal : .ink
            )
            .help("\(requests.count) open, \(person.limit) at most")
        }
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    LazyReorderForEach(requests, in: listID, canDrag: { !$0.isLocked }, acceptsDrop: takes) { request in
                        SupportRequestRow(request: request, layout: rowLayout, desk: desk)
                    } empty: {
                        if desk.isLoaded { SupportEmptyGate(person: person) }
                    }
                }
            }
            .scrollIndicators(.never)
            // The list is as large as the sign and keeps its rows off the number and the head. Over a margin a request means
            // the nearest place in the list, so one can aim at the number. The rules can still refuse that place, as the
            // one above urgent requests.
            .contentMargins(
                .all, EdgeInsets(top: Self.headHeight, leading: numberWidth, bottom: stripHeight, trailing: Self.trailingMargin), for: .scrollContent
            )
            .onScrollGeometryChange(for: Int.self) { list in
                Int(((list.contentOffset.y + list.contentInsets.top) / rowLayout.rowHeight).rounded())
            } action: { _, count in
                scrolledRowCount = count
            }
            .overlay(alignment: .bottom) { moreRows }
            .lazyReorderStyle(dropLineColor: ink.color, dropPulseColor: ink.color)
            .background { SupportRowRevealer(listID: listID, desk: desk, proxy: proxy) }
        }
    }

    @ViewBuilder private var moreRows: some View {
        let hiddenRowCount = requests.count - wholeRowCount - scrolledRowCount
        if hiddenRowCount > 0 {
            Text("\(hiddenRowCount) MORE BELOW")
                .font(SupportFont.bold(11))
                .foregroundStyle(ink.color)
                .padding(.leading, SupportRowLayout.markWidth)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .frame(height: stripHeight)
                .background(ground.color)
                .padding(.leading, numberWidth)
                // One that takes clicks would keep the list from scrolling at its edge.
                .allowsHitTesting(false)
        }
    }

    /// Whether this person takes the request at all. A list that says no here is not asked about its places, so the
    /// reason is noted here too.
    private func takes(_ request: SupportRequest) -> Bool {
        let reason = SupportRules.refusalReason(for: request, givenTo: person, whoHas: requests.count)
        return refusals.allowsMove(intoGroupID: listID, notingRefusalReason: reason)
    }

    /// The person takes the request, but not at this place: said over the head of the sign, so the list can be seen.
    private var refusedPlace: some View {
        RefusalReasonReader(of: listID, in: refusals) { reason in
            if drag.closedGateReasons[person.id] == nil {
                HStack(spacing: 10) {
                    Text("NOT THERE").font(SupportFont.heavy(22)).tracking(0.4).foregroundStyle(SupportPaint.signal.color)
                    Text(reason).font(SupportFont.medium(15)).foregroundStyle(SupportPaint.warmWhite.color).lineLimit(2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, SupportRowLayout.markWidth)
                .frame(width: size.width - numberWidth, height: Self.headHeight - 4)
                .background(SupportPaint.ink.color)
            }
        }
    }
}

/// The number and the head lie over the list. At rest they keep clicks from the rows under them; while a request is held
/// they let it through to the list, which finds the place for it.
private struct SupportOpenToHeldRequest: ViewModifier {
    let drag: SupportDragState

    func body(content: Content) -> some View { content.allowsHitTesting(drag.sourceListID == nil) }
}

/// The number of a gate. Black and yellow change places while the request that is held would land here.
private struct SupportGateNumber: View {
    let person: SupportPerson
    let height: CGFloat

    var body: some View {
        LazyReorderGroupReader(of: SupportListID.person(person.id)) { group in
            let isTaking = group.isTargeted && group.acceptsHeldItem
            let ground = isTaking ? SupportPaint.ink : .clear
            SupportGateDigit(number: person.id, height: height)
                .foregroundStyle((isTaking || person.isAway ? SupportPaint.signal : .ink).color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ground.color)
        }
        .help("Press \(person.id) to send the selected request here")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Gate \(person.id)")
    }
}

/// A digit whose height is that of its sign, less a margin.
struct SupportGateDigit: View {
    let number: Int
    let height: CGFloat

    var body: some View {
        // A capital has 0.708 of the size of the font, and stands a little above the middle of its line.
        Text(verbatim: "\(number)")
            .font(SupportFont.heavy(height * 1.06))
            .fixedSize()
            .offset(y: height * 0.038)
            .frame(height: height)
    }
}

/// Over a gate whose person can't take the held request at all: from the moment it is held, so that one sees where it
/// can go before one goes there.
private struct SupportClosedGate: View {
    let person: SupportPerson
    let numberWidth: CGFloat
    let height: CGFloat
    let drag: SupportDragState

    var body: some View {
        if let reason = drag.closedGateReasons[person.id] {
            HStack(spacing: 0) {
                SupportGateDigit(number: person.id, height: height).foregroundStyle(SupportPaint.unlitDigit.color).frame(width: numberWidth)
                VStack(alignment: .leading, spacing: -7) {
                    Text("CLOSED").font(SupportFont.heavy(46)).tracking(1).foregroundStyle(SupportPaint.signal.color)
                    Text(reason).font(SupportFont.medium(17)).foregroundStyle(SupportPaint.warmWhite.color).lineLimit(1)
                }
                .padding(.leading, SupportRowLayout.markWidth)
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
            .background(SupportPaint.unlitSignal.color)
            .overlay(alignment: .bottom) {
                LazyReorderGroupReader(of: SupportListID.person(person.id)) { group in
                    if group.isTargeted { SupportBarrier().frame(height: 12) }
                }
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
        }
    }
}

/// Barrier tape, along the edge of the closed gate under the pointer.
private struct SupportBarrier: View {
    var body: some View {
        Canvas { canvas, size in
            canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(SupportPaint.ink.color))
            for x in stride(from: -size.height, to: size.width, by: 28) {
                let stripe = Path { path in
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x + size.height, y: 0))
                    path.addLine(to: CGPoint(x: x + size.height + 14, y: 0))
                    path.addLine(to: CGPoint(x: x + 14, y: size.height))
                }
                canvas.fill(stripe, with: .color(SupportPaint.signal.color))
            }
        }
    }
}

private struct SupportEmptyGate: View {
    let person: SupportPerson

    var body: some View {
        LazyReorderGroupReader(of: SupportListID.person(person.id)) { group in
            let isTaking = group.isTargeted && group.acceptsHeldItem
            VStack(alignment: .leading, spacing: 0) {
                Text(isTaking ? "Let go to give it to \(person.firstName)" : "\(person.firstName) has nothing open").font(SupportFont.bold(16))
                Text("Drop a request here, or press \(person.id)").font(SupportFont.medium(13)).opacity(isTaking ? 0 : 1)
            }
            .foregroundStyle((person.isAway ? SupportPaint.signal : .ink).color)
            .padding(.leading, SupportRowLayout.markWidth)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        }
    }
}

/// Scrolls to a row that a key, the menu or an undo moved: the library does that only for a drop. A view of its own, so
/// that an arrow key evaluates this and no view with a list.
struct SupportRowRevealer: View {
    let listID: SupportListID
    let desk: SupportDeskModel
    let proxy: ScrollViewProxy

    var body: some View {
        Color.clear.onChange(of: desk.rowToReveal) {
            guard let row = desk.rowToReveal, row.listID == listID else { return }
            // Queued: a far scroll right in the change can be taken back.
            Task { proxy.scrollTo(row.requestID) }
        }
    }
}
