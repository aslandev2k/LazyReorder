import SwiftUI

extension View {
    /// Command-Z and Shift-Command-Z for a page, however its own undo and redo buttons look. Give those buttons no
    /// shortcut.
    /// - Parameters:
    ///   - undo: `nil` while there is nothing to undo.
    ///   - redo: `nil` while there is nothing to redo.
    ///   - isEditingText: whether a text field of the page has the keyboard. The two keys are the field's then.
    func undoShortcuts(undo: (() -> Void)?, redo: (() -> Void)?, isEditingText: Bool = false) -> some View {
        background {
            // A shortcut needs a button. These are not seen, not clicked and not read out.
            ZStack {
                Button("Undo") { undo?() }
                    .keyboardShortcut("z", modifiers: .command)
                    .disabled(undo == nil || isEditingText)
                Button("Redo") { redo?() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(redo == nil || isEditingText)
            }
            .opacity(0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
