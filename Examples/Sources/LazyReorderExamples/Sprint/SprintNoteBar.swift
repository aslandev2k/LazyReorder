import SwiftUI

/// The line at the bottom: what the last move did, with Undo beside it, and at the right the two buttons that are
/// seldom needed.
struct SprintNoteBar: View {
    let planner: SprintPlanner
    @Binding var isShowingWhatToTry: Bool

    var body: some View {
        HStack(spacing: SprintSpace.pair) {
            Text(planner.note.text)
                .font(SprintType.text)
                .foregroundStyle(SprintColor.text)
                .lineLimit(2)
                .help(planner.note.text)
                .sprintHangingMark { if let symbolName { Image(systemName: symbolName).font(SprintType.symbol).foregroundStyle(symbolColor) } }
                .padding(.leading, SprintSpace.beforeText)
                .padding(.trailing, SprintSpace.pair)
            if planner.canUndo {
                Button("Undo", action: planner.undo).help("Take the last change back (⌘Z)").sprintFocusRing()
            }
            if planner.canRedo {
                Button("Redo", action: planner.redo).help("Make the change again (⇧⌘Z)").sprintFocusRing()
            }
            Spacer(minLength: SprintSpace.inset)
            Button("What to try") { isShowingWhatToTry.toggle() }
                .buttonStyle(SprintButtonStyle(isFilled: isShowingWhatToTry))
                .sprintFocusRing()
            Button("Start over", action: planner.startOver).help("Bring back the plan as it was at the start").sprintFocusRing()
        }
        .buttonStyle(SprintButtonStyle())
        .frame(height: SprintLayout.noteBarHeight)
    }

    private var symbolName: String? {
        switch planner.note.kind {
        case .hint: nil
        case .done: "checkmark.circle.fill"
        case .refusal: "hand.raised.fill"
        }
    }

    private var symbolColor: Color { planner.note.kind == .refusal ? SprintColor.attention : SprintColor.lamp }
}

struct SprintWhatToTry: View {
    let close: () -> Void

    private static let steps = [
        "Sprint 25 starts with too much in it. Drag one of its issues down to Sprint 26.",
        "Hold an issue over Sprint 26 for a moment: the sprint opens.",
        "Drag “Turn away a ticket that was used” to the top of its sprint. It has to wait, and says for what.",
        "Drag “Sales report for the harbour office” into a sprint. It needs an estimate first.",
        "Select an issue, then hold Option and press the arrows to move it. A right click has all the moves too.",
        "Finish Sprint 24, then take it back with Undo.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: SprintSpace.cards) {
            Text("What to try").font(SprintType.section).foregroundStyle(SprintColor.text)
            ForEach(Self.steps, id: \.self) { step in
                Text(step).font(SprintType.text).foregroundStyle(SprintColor.text).fixedSize(horizontal: false, vertical: true)
            }
            Button("Got it", action: close).buttonStyle(SprintButtonStyle(isFilled: true)).sprintFocusRing().padding(.top, SprintSpace.line)
        }
        .padding(SprintSpace.section)
        .frame(width: 360, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: SprintCorner.panel).fill(SprintColor.raisedCard).shadow(color: .black.opacity(0.45), radius: 24, y: 12)
        }
    }
}
