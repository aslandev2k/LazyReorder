import SwiftUI

/// "What to try": a sheet over the right of the page. A click beside it, or Esc, takes it away.
struct KanbanHelp: View {
    let close: () -> Void
    @FocusState private var isFocused: Bool

    private static let lines = [
        ("Pick up a card", "The columns that can take it light up. The others step back."),
        ("Try a place that says no", "Hold a card from Ready over Testing. A note says why, and what to do first."),
        ("Fill a column", "Drag cards into In Progress and watch it fill. With four it is full."),
        ("Finish a card", "Hold the card from Testing on Done. Done unfolds for it, and folds again after the drop."),
        ("Right-click a card", "Pin it to the top, lock it in place, or say that it waits for something."),
        ("Leave the mouse alone", "Click a card, then pick another with the arrows. With Option they move it."),
    ]

    var body: some View {
        ZStack(alignment: .topTrailing) {
            KanbanColor.dark.opacity(0.7)
                .contentShape(.rect)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            sheet.padding(KanbanSpace.area)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onExitCommand(perform: close)
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: KanbanSpace.inside) {
            HStack {
                Text("What to try").font(.kanbanSection).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.kanbanSmall).frame(width: 24, height: 24)
                }
                .buttonStyle(KanbanQuietButtonStyle())
                .modifier(KanbanFocusRing())
                .help("Close")
                .accessibilityLabel("Close")
            }
            ForEach(Self.lines, id: \.0) { title, words in
                VStack(alignment: .leading, spacing: KanbanSpace.line) {
                    Text(title).font(.kanbanCardTitle)
                    Text(words).font(.kanbanText).foregroundStyle(KanbanColor.ash)
                }
                .lineSpacing(KanbanSpace.betweenWrappedLines)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(KanbanSpace.section)
        .frame(width: 360, alignment: .leading)
        .foregroundStyle(KanbanColor.bone)
        .background {
            RoundedRectangle(cornerRadius: KanbanGrid.vesselCornerRadius, style: .continuous).fill(KanbanColor.card)
                .shadow(color: .black.opacity(0.5), radius: 30, y: 12)
        }
    }
}
