import SwiftUI

/// A card at rest: its title, the one thing to know today, and who does it. The selected card tells the rest.
struct KanbanCardFace: View {
    let card: KanbanCard
    let columnID: KanbanColumnID
    let board: KanbanBoard
    var showsSteps = true

    var body: some View {
        VStack(alignment: .leading, spacing: KanbanSpace.part) {
            VStack(alignment: .leading, spacing: KanbanSpace.line) {
                Text(card.title)
                    .font(.kanbanCardTitle)
                    .foregroundStyle(KanbanColor.bone)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, card.isPinned || card.isLocked ? KanbanCardSign.width + KanbanSpace.near : 0)
                    .overlay(alignment: Alignment(horizontal: .trailing, vertical: .firstTextBaseline)) { KanbanCardSign(card: card) }
                KanbanCardFact(card: card, columnID: columnID)
            }
            .fixedSize(horizontal: false, vertical: true)
            KanbanCardDetails(card: card, columnID: columnID, showsSteps: !showsSteps, board: board)
            person
        }
        .font(.kanbanText)
        .lineSpacing(KanbanSpace.betweenWrappedLines)
        .foregroundStyle(KanbanColor.ash)
        .padding(KanbanSpace.inside)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var person: some View {
        HStack(spacing: KanbanSpace.near) {
            KanbanPersonCircle(name: card.personName, size: 20, font: .kanbanCardInitials)
            Text(KanbanWords.firstName(of: card.personName)).foregroundStyle(KanbanColor.bone)
            Spacer(minLength: 0)
            if showsSteps, let steps = card.stepsText(in: columnID) { Text(steps).monospacedDigit() }
        }
        .font(.kanbanSmall)
        .lineLimit(1)
    }
}

/// The pin or the lock of a card, at the right edge of its words. A pin goes in with a short press and comes loose again.
private struct KanbanCardSign: View {
    let card: KanbanCard
    static let width: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        ZStack(alignment: .trailing) {
            // Both can be: then the lock is the one to know.
            if card.isLocked {
                sign("lock.fill").foregroundStyle(KanbanColor.ash)
            } else if card.isPinned {
                sign("pin.fill")
                    .rotationEffect(.degrees(18))
                    // Turned, it is a little wider: its tip is on the edge then.
                    .offset(x: -1)
                    .foregroundStyle(KanbanColor.lamp)
                    .transition(.asymmetric(insertion: .scale(scale: 1.7).combined(with: .opacity), removal: .offset(y: -6).combined(with: .opacity)))
            }
        }
        .frame(width: Self.width, height: Self.width, alignment: .trailing)
        // Of the sign alone: the words beside it take their new place at once.
        .animation(reducesMotion ? nil : .spring(duration: 0.3, bounce: 0.25), value: card.isPinned)
        .alignmentGuide(.firstTextBaseline) { ($0.height + KanbanSpace.cardTitleCapHeight) / 2 }
        .allowsHitTesting(false)
    }

    /// By their height, as the two are not equally large in a font.
    private func sign(_ name: String) -> some View { Image(systemName: name).resizable().scaledToFit().frame(height: 12) }
}

/// The one thing to know of a card today: that it is late, what it waits for, or its day.
private struct KanbanCardFact: View {
    let card: KanbanCard
    let columnID: KanbanColumnID

    var body: some View {
        if card.isLate(in: columnID), let due = card.dueText(in: columnID) {
            // The only ground in ember, and so the first thing one sees of the board.
            Text(due)
                .font(.kanbanSmall)
                .foregroundStyle(KanbanColor.dark)
                .padding(.horizontal, KanbanSpace.near)
                .frame(height: 20)
                .background(KanbanColor.ember, in: .capsule)
        }
        if let words = card.factText(in: columnID) { Text(words) }
    }
}

/// The rest, on the selected card. Where one looks for a key, it is on each card that has it.
private struct KanbanCardDetails: View {
    let card: KanbanCard
    let columnID: KanbanColumnID
    let showsSteps: Bool
    let board: KanbanBoard

    var body: some View {
        if board.selectedCardID == card.id {
            VStack(alignment: .leading, spacing: KanbanSpace.line) {
                ForEach(card.details(in: columnID, withSteps: showsSteps), id: \.self) { Text($0) }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if !board.search.isEmpty, card.id.localizedStandardContains(board.search) {
            Text(card.id)
        }
    }
}

/// A person, in their color.
struct KanbanPersonCircle: View {
    let name: String
    var size: CGFloat = 24
    var font = Font.kanbanInitials

    var body: some View {
        PersonPicture(name: name) { initials in
            Text(initials)
                .font(font)
                .foregroundStyle(KanbanColor.dark)
                .frame(width: size, height: size)
                .background(KanbanColor.person(name), in: .circle)
        }
    }
}
