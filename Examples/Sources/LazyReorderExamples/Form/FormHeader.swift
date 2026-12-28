import SwiftUI

/// The name of the form, whether it is ready, and what works on all of it. No control in the top 52 points: the window's
/// title bar lies there.
struct FormHeader: View {
    let editor: FormEditor
    let margin: CGFloat
    @Binding var showsHelp: Bool
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        // The buttons are higher than the sentence, and stand on its baseline.
        HStack(alignment: .lastTextBaseline, spacing: FormSpace.word) {
            VStack(alignment: .leading, spacing: FormSpace.line) {
                Text("Tell us about your day")
                    .font(.formTitle)
                    .foregroundStyle(FormColor.bone)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                FormReadiness(editor: editor)
            }
            Spacer(minLength: 0)
            controls
        }
        .padding(.top, FormSpace.section)
        // The text stands on the edge of the library's texts below.
        .padding(.leading, margin + FormSpace.textEdge)
        .padding(.trailing, margin)
        .padding(.bottom, FormSpace.area)
    }

    private var controls: some View {
        HStack(spacing: FormSpace.word) {
            Button { editor.keepingFocus($focus) { editor.undo() } } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!editor.canUndo)
                .help("Undo (Command-Z)")
                .accessibilityLabel("Undo")
            Button { editor.keepingFocus($focus) { editor.redo() } } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!editor.canRedo)
                .help("Redo (Shift-Command-Z)")
                .accessibilityLabel("Redo")
            Button("Start over") { editor.startOver() }
                .disabled(editor.isFormLocked)
                .help("Go back to the form you started with. You can undo it.")
            Button(editor.isFormLocked ? "Unlock form" : "Lock form") { editor.isFormLocked.toggle() }
                .help(editor.isFormLocked ? "Lets you move and edit the questions again" : "Keeps the form as it is: nothing can be moved or edited")
            Button("What to try") { showsHelp = true }
        }
        .buttonStyle(FormButtonStyle())
        .fixedSize()
    }
}

/// How long the form is, and whether it can go out to visitors. Where words are missing, a click leads to the first such
/// place.
private struct FormReadiness: View {
    let editor: FormEditor

    var body: some View {
        let blockIDs = editor.questionnaire.blockIDsMissingWords
        HStack(alignment: .firstTextBaseline, spacing: FormSpace.line) {
            Text("A form with \(editor.questionnaire.lengthSentence).\(blockIDs.isEmpty ? " Ready for visitors." : "")").foregroundStyle(FormColor.quiet)
            if let first = blockIDs.first {
                Button {
                    editor.select(first)
                    editor.show(first)
                } label: {
                    Text(blockIDs.count == 1 ? "1 block still needs words" : "\(blockIDs.count) blocks still need words")
                        .underline()
                        .foregroundStyle(FormColor.needsYou)
                        // Easier to hit, and no higher than the words beside it.
                        .padding(.vertical, FormSpace.line)
                        .contentShape(.rect)
                        .padding(.vertical, -FormSpace.line)
                }
                .buttonStyle(FormQuietButtonStyle())
                .help("Show the first one")
            }
        }
        .font(.formText)
        .monospacedDigit()
        .lineLimit(1)
    }
}
