import SwiftUI

/// A request in the queue and with a person: one view for the rows of all lists, as the library asks for.
struct SupportRequestRow: View {
    enum Form: Equatable {
        /// In the queue it is read like a message: the problem, how long is left, who writes.
        case message(isNarrow: Bool)
        /// With a person it is one line. The customer is shown where there is room.
        case line(height: CGFloat, showsCustomer: Bool)
    }

    let request: SupportRequest
    let form: Form
    let desk: SupportDeskModel
    var builtRows: SupportBuiltRowCounter?

    @State private var isHovered = false
    @State private var presence = SupportBuiltRowCounter.Presence()

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) { if isHovered, !request.isLocked { SupportGrip().frame(width: sidePadding) } }
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .pointerStyle(request.isLocked ? nil : .grabIdle)
            .onTapGesture { desk.select(request.id) }
            .contextMenu { SupportRequestMenu(requestID: request.id, desk: desk) }
            .help(description)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("\(request.id)")
            .accessibilityLabel(description)
            .accessibilityAction { desk.select(request.id) }
            .modifier(SupportRowGround(requestID: request.id, isHovered: isHovered, desk: desk))
            .onAppear { if let builtRows { presence.noteAppeared(in: builtRows) } }
            .onDisappear { presence.noteDisappeared() }
    }

    @ViewBuilder private var content: some View {
        switch form {
        case .message(let isNarrow):
            VStack(alignment: .leading, spacing: SupportSpace.line) {
                HStack(alignment: .firstTextBaseline, spacing: SupportSpace.part) {
                    subject(SupportFont.cardTitle(isNarrow: isNarrow)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    state(isShort: false)
                }
                HStack(alignment: .firstTextBaseline, spacing: SupportSpace.part) {
                    Text(request.answeredBy.map { "\(request.customer), \($0) is answering" } ?? "\(request.customer), \(request.topic.words)")
                        .foregroundStyle(SupportPaint.quietText)
                    Spacer(minLength: 0)
                    if request.isImportant { Text("Important").foregroundStyle(SupportPaint.text) }
                }
                .lineLimit(1)
            }
            .font(SupportFont.text)
            .padding(.horizontal, sidePadding)
            .padding(.vertical, SupportSpace.word)
        case .line(let height, let showsCustomer):
            HStack(alignment: .firstTextBaseline, spacing: SupportSpace.part) {
                subject(SupportFont.text)
                if showsCustomer { Text(request.customer).foregroundStyle(SupportPaint.quietText) }
                Spacer(minLength: 0)
                state(isShort: true)
            }
            .font(SupportFont.text)
            .lineLimit(1)
            .padding(.horizontal, sidePadding)
            .frame(height: height)
        }
    }

    /// Beside the words, for the ground of the row. The grip hangs in it.
    private var sidePadding: CGFloat { if case .message = form { SupportSpace.card } else { SupportSpace.word } }

    private func subject(_ font: Font) -> some View {
        Text(request.subject).font(font).foregroundStyle(request.isLocked ? SupportPaint.quietText : SupportPaint.text)
    }

    /// How long is left, in the color of the lamp when it is nearly up. With a person, where a row has one line, the one that
    /// is being answered says so, and an important one has the sign for it.
    private func state(isShort: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: SupportSpace.line) {
            if isShort, request.isImportant, !request.isLocked {
                Image(systemName: "exclamationmark").foregroundStyle(SupportPaint.text)
            }
            Text(!isShort ? SupportWords.timeLeft(minutes: request.minutesLeft) : request.isLocked ? "Answering" : SupportWords.time(minutes: request.minutesLeft))
                .monospacedDigit()
                .foregroundStyle(request.isNearlyDue ? SupportPaint.lamp : SupportPaint.quietText)
        }
        .fixedSize()
    }

    private var description: String {
        var parts = [request.subject, "\(request.customer) asks about \(request.topic.words)", SupportWords.timeLeft(minutes: request.minutesLeft)]
        if request.isImportant { parts.append("Important") }
        if let answerer = request.answeredBy { parts.append("\(answerer) is answering it, so it stays where it is") }
        parts.append("Request \(request.id), \(request.plan) plan")
        return parts.joined(separator: ". ")
    }
}

/// Six dots: here one can take it.
private struct SupportGrip: View {
    /// The size of a dot, and the space between two of them.
    private static let gap: CGFloat = 2

    var body: some View {
        HStack(spacing: Self.gap) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: Self.gap) { ForEach(0..<3, id: \.self) { _ in Circle().frame(width: Self.gap, height: Self.gap) } }
            }
        }
        .foregroundStyle(SupportPaint.quietText)
        .allowsHitTesting(false)
    }
}

/// The ground of a row under the pointer and of the selected one, which VoiceOver is told of too. A modifier of its own:
/// a new selection evaluates these, and no row.
private struct SupportRowGround: ViewModifier {
    let requestID: SupportRequest.ID
    let isHovered: Bool
    let desk: SupportDeskModel

    func body(content: Content) -> some View {
        let isSelected = desk.selectedID == requestID
        content
            .background {
                RoundedRectangle(cornerRadius: SupportCorner.control)
                    .fill(SupportPaint.text.opacity(isSelected ? 0.12 : isHovered ? 0.06 : 0))
            }
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// SwiftUI builds this together with each row, so the rules are asked in the action and not here.
private struct SupportRequestMenu: View {
    let requestID: SupportRequest.ID
    let desk: SupportDeskModel

    var body: some View {
        ForEach(desk.people) { person in
            Button("Give to \(person.firstName)") { desk.send(requestID, to: .person(person.id)) }
        }
        Divider()
        Button("Put back in the queue") { desk.send(requestID, to: .queue) }
    }
}
