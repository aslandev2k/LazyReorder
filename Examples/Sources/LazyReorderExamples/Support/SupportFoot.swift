import SwiftUI

/// What the last move did, with the way back beside it.
struct SupportFoot: View {
    /// Three lines of a sentence and one about the save.
    private static let height: CGFloat = 76
    let desk: SupportDeskModel

    var body: some View {
        HStack(spacing: SupportSpace.word) {
            VStack(alignment: .leading, spacing: SupportSpace.line) {
                Text(desk.message).foregroundStyle(SupportPaint.text).lineLimit(3).help(desk.message)
                if let saveWords { Text(saveWords).foregroundStyle(desk.saveState == .failed ? SupportPaint.lamp : SupportPaint.quietText) }
            }
            .font(SupportFont.text)
            Spacer(minLength: 0)
            if showsSteps, desk.undoStack.canRedo { Button("Redo") { desk.redo() }.help("Do it again (Shift-Command-Z)") }
            if showsSteps, desk.undoStack.canUndo { Button("Undo") { desk.undo() }.help("Take back the last step (Command-Z)") }
        }
        .buttonStyle(SupportButtonStyle())
        .padding(.leading, SupportSpace.card)
        // The words end where the words above do. The ground of a button reaches out by its own padding.
        .padding(.trailing, showsSteps && (desk.undoStack.canRedo || desk.undoStack.canUndo) ? 0 : SupportSpace.card)
        .frame(height: Self.height, alignment: .bottom)
    }

    /// After a move that was not saved, what there is to undo is another one, so that is left to the keys.
    private var showsSteps: Bool { desk.saveState != .failed }

    private var saveWords: String? {
        switch desk.saveState {
        case .saving: "Saving\u{2026}"
        case .failed: "Not saved"
        case .saved: desk.undoStack.canUndo || desk.undoStack.canRedo ? "Saved" : nil
        }
    }
}
