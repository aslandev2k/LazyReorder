import SwiftUI

/// "What to try": a bone sheet over the right of the page. A click beside it, or Esc, takes it away.
struct KanbanHelp: View {
    let close: () -> Void
    @FocusState private var isFocused: Bool

    private static let lines = [
        "Take a card and look at the columns. Those with a frame take it, the others are struck out.",
        "Bring a card to Testing that is not from Review. The column says why not.",
        "Fill In Progress: the figure fills up with each card. At four it is full and takes no more.",
        "Hold a card from Testing on Done, which is folded. It opens for the time of the drag.",
        "Pin, lock or block a card with a right click, then drag it, or drag others past it.",
        "Show one person's cards, move one, and clear the filter: it stands right among the others.",
    ]

    var body: some View {
        ZStack(alignment: .topTrailing) {
            KanbanColor.ink.opacity(0.7)
                .contentShape(.rect)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            sheet
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onExitCommand(perform: close)
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                let title = KanbanLettering("Try this", fontSize: 64)
                title.frame(width: title.size.width, height: title.size.height)
                    .accessibilityElement()
                    .accessibilityLabel("What to try")
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .heavy)).frame(width: 28, height: 28).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Close")
                .accessibilityLabel("Close")
            }
            .padding(.bottom, 26)
            ForEach(Array(Self.lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .top, spacing: 14) {
                    Text("\(index + 1)").font(.kanbanBold(46)).tracking(-1).frame(width: 34, alignment: .leading).padding(.top, -8)
                    Text(line).font(.kanbanBold(14)).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { Rectangle().frame(height: 1) }
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 58, leading: KanbanGrid.margin, bottom: 20, trailing: KanbanGrid.margin))
        .frame(width: 400)
        .frame(maxHeight: .infinity)
        .foregroundStyle(KanbanColor.ink)
        .background(KanbanColor.bone)
    }
}
