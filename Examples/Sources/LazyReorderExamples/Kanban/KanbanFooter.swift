import SwiftUI

/// What the last step did, with the way back beside it, and what is seldom needed.
struct KanbanFooter: View {
    let board: KanbanBoard
    let grid: KanbanGrid
    @Binding var isHelpShown: Bool

    var body: some View {
        HStack(spacing: KanbanSpace.near) {
            KanbanLastActionText(board: board)
                .padding(.trailing, KanbanSpace.near)
            if board.canUndo || board.canRedo {
                Button("Undo", action: board.undo).disabled(!board.canUndo).help("Take back the last step (⌘Z)")
                Button("Redo", action: board.redo).disabled(!board.canRedo).help("Do it again (⇧⌘Z)")
            }
            Spacer(minLength: KanbanSpace.near)
            Group {
                Button("Start over", action: board.startOver).disabled(board.isReadOnly).help("Put all cards back where they started")
                KanbanReadOnlySwitch(board: board)
                Button("What to try") { isHelpShown.toggle() }.help("A few things worth a try")
            }
            .buttonStyle(KanbanPlainWordButtonStyle())
        }
        .buttonStyle(KanbanWordButtonStyle())
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, grid.margin)
        // The last word stands on the edge of the page, and not the ground it gets under the pointer.
        .padding(.trailing, grid.margin - KanbanSpace.part)
        .frame(maxHeight: .infinity)
    }
}

/// Two lines, as it names the card with its whole title.
private struct KanbanLastActionText: View {
    let board: KanbanBoard

    var body: some View {
        Text(board.lastAction.text)
            .font(.kanbanText)
            .lineSpacing(KanbanSpace.betweenWrappedLines)
            .foregroundStyle(KanbanColor.bone)
            .lineLimit(2)
            .help(board.lastAction.text)
            // Who moves cards with the keys and VoiceOver does not see that nothing has moved.
            .onChange(of: board.lastAction) { _, action in
                if action.isRefusal { AccessibilityNotification.Announcement(action.text).post() }
            }
    }
}

private struct KanbanReadOnlySwitch: View {
    let board: KanbanBoard

    var body: some View {
        Button(action: board.toggleReadOnly) {
            HStack(spacing: KanbanSpace.near) {
                Text("Read only")
                Capsule().fill(board.isReadOnly ? KanbanColor.lamp : KanbanColor.bone.opacity(0.2))
                    .frame(width: 28, height: 16)
                    .overlay {
                        Circle().fill(board.isReadOnly ? KanbanColor.dark : KanbanColor.bone).frame(width: 12, height: 12)
                            .offset(x: board.isReadOnly ? 6 : -6)
                    }
            }
        }
        .help(board.isReadOnly ? "Let cards be moved again" : "Keep all cards where they are")
        .accessibilityLabel("Read only")
        .accessibilityAddTraits(board.isReadOnly ? .isSelected : [])
    }
}
