import SwiftUI

/// The place below the lists where the page says what was done, with Undo beside it. It is kept free also while there is
/// nothing to say: a block that was just dropped at the end of the list would lie below it else.
struct FormMessage: View {
    let editor: FormEditor
    let drag: FormDragState
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        ZStack(alignment: .leading) {
            if let notice = editor.notice, !drag.isBlockHeld {
                HStack(spacing: FormSpace.inset) {
                    FormMessageText(text: notice.text)
                    if notice.tellsOfChange, editor.canUndo {
                        Button("Undo") { editor.keepingFocus($focus) { editor.undo() } }
                            .buttonStyle(FormButtonStyle())
                            .accessibilityLabel("Undo this")
                    }
                }
                .foregroundStyle(FormColor.bone)
                .padding(.leading, FormSpace.textEdge)
            }
        }
        .frame(maxWidth: .infinity, minHeight: FormSize.message, maxHeight: FormSize.message, alignment: .leading)
    }
}

/// Two lines at most, for which there is room. A very long title of one's own is whole in the tooltip.
private struct FormMessageText: View {
    let text: String

    var body: some View {
        Text(text).font(.formText).lineLimit(2).formWrappedText().help(text)
    }
}
