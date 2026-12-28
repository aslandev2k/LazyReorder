import SwiftUI

/// A request, on the board and on a sign: one view for the rows of all lists, as the library asks for.
struct SupportRequestRow: View {
    let request: SupportRequest
    let layout: SupportRowLayout
    let desk: SupportDeskModel
    let builtRows: SupportBuiltRowCounter?

    @State private var turn: SupportFlapTurn?
    @State private var isHovered = false
    @State private var presence = SupportBuiltRowCounter.Presence()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(request: SupportRequest, layout: SupportRowLayout, desk: SupportDeskModel, builtRows: SupportBuiltRowCounter? = nil) {
        self.request = request
        self.layout = layout
        self.desk = desk
        self.builtRows = builtRows
        // Right here, so that the first picture of a row that a filter brings is already the start of its turn.
        _turn = State(initialValue: desk.rowTurns.firstTurn(of: request.id))
    }

    var body: some View {
        SupportFlaps(fields: layout.fields(for: request, isHovered: isHovered), size: layout.flapSize, turn: reduceMotion ? nil : turn)
            .frame(maxWidth: .infinity)
            .frame(height: layout.rowHeight)
            .overlay(alignment: .leading) { mark }
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .onTapGesture { desk.select(request.id) }
            .contextMenu { SupportRequestMenu(requestID: request.id, desk: desk) }
            .help(description)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("\(request.id)")
            .accessibilityLabel(description)
            .accessibilityAction { desk.select(request.id) }
            .modifier(SupportSelectionMark(requestID: request.id, isOnSign: layout.ground == .sign, desk: desk))
            .task(id: turn) {
                guard let turn else { return }
                try? await Task.sleep(for: .seconds(max(turn.end.timeIntervalSinceNow, 0) + 0.02))
                if !Task.isCancelled { self.turn = nil }
            }
            .onAppear { if let builtRows { presence.noteAppeared(in: builtRows) } }
            .onDisappear { presence.noteDisappeared() }
    }

    @ViewBuilder private var mark: some View {
        if request.isLocked || request.isUrgent {
            Image(systemName: request.isLocked ? "lock.fill" : "exclamationmark")
                .font(.system(size: request.isLocked ? 9 : 12, weight: .heavy))
                .foregroundStyle((layout.ground == .sign ? SupportPaint.ink : layout.ground == .unlitSign ? .signal : request.isLocked ? .dimWhite : .amber).color)
                .frame(width: SupportRowLayout.markWidth - 4)
                .padding(.leading, (layout.columns.first?.x ?? 0) - SupportRowLayout.markWidth)
                .allowsHitTesting(false)
        }
    }

    private var description: String {
        var parts = ["\(request.id): \(request.subject)", "\(request.customer), \(request.plan)", request.topic.title, "\(request.timeLeft) left"]
        if request.isUrgent { parts.append("urgent") }
        if let answerer = request.answeredBy { parts.append("\(answerer) is answering it, so it is locked") }
        return parts.joined(separator: ". ")
    }
}

/// The border of the selected row, which VoiceOver is told of too. A modifier of its own: a new selection evaluates
/// these marks, and no row.
private struct SupportSelectionMark: ViewModifier {
    let requestID: SupportRequest.ID
    let isOnSign: Bool
    let desk: SupportDeskModel

    func body(content: Content) -> some View {
        let isSelected = desk.selectedID == requestID
        content
            .overlay {
                if isSelected {
                    Rectangle()
                        .strokeBorder((isOnSign ? SupportPaint.ink : .signal).color, lineWidth: 1.5)
                        .padding(.horizontal, isOnSign ? 0 : 12)
                        .allowsHitTesting(false)
                }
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
            Button("Give to \(person.firstName), gate \(person.id)") { desk.send(requestID, to: .person(person.id)) }
        }
        Divider()
        Button("Back to the queue") { desk.send(requestID, to: .queue) }
    }
}
