import SwiftUI

/// The name of the form, its numbers, and what works on all of it. No control in the top 52 points: the window's title
/// bar lies there.
struct FormHeader: View {
    let editor: FormEditor
    @Binding var showsHelp: Bool
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Tell us about your day")
                .font(.form(38, .black))
                .tracking(-0.5)
                .foregroundStyle(FormColor.bone)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .frame(height: 46)
                .padding(.top, 14)
            HStack(spacing: 8) {
                numbers
                Spacer(minLength: 16)
                controls
            }
            .frame(height: 32)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .padding(.horizontal, FormColumns.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) { FormHeaderShelf() }
    }

    private var numbers: some View {
        let questionnaire = editor.questionnaire
        let count = questionnaire.questionNumbersByBlockID.count, minutes = questionnaire.minutesToAnswer
        return Text("\(count) \(count == 1 ? "question" : "questions"), about \(minutes) \(minutes == 1 ? "minute" : "minutes")")
            .font(.form(15, .bold))
            .monospacedDigit()
            .foregroundStyle(FormColor.quiet)
            .lineLimit(1)
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button { editor.keepingFocus($focus) { editor.undo() } } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!editor.canUndo)
                .help("Undo (Command-Z)")
                .accessibilityLabel("Undo")
            Button { editor.keepingFocus($focus) { editor.redo() } } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!editor.canRedo)
                .help("Redo (Shift-Command-Z)")
                .accessibilityLabel("Redo")
            Button("Start over") { editor.startOver() }
                .disabled(editor.isPreviewOnly)
                .help("Back to the first form. You can undo it.")
            Button("What to try") { showsHelp = true }
            Toggle("Preview only", isOn: Bindable(editor).isPreviewOnly)
                .toggleStyle(FormSwitchStyle())
                .help("Turns editing and dragging off")
                .padding(.leading, 8)
        }
        .buttonStyle(FormButtonStyle())
        .fixedSize()
    }
}

/// A shelf with blocks nearly the color of the ground, above the controls.
private struct FormHeaderShelf: View {
    private static let kinds: [FormBlockKind] = [.consent, .longText, .date, .shortText, .rating, .choice, .welcome]

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Self.kinds, id: \.self) { kind in
                FormPieceShape(kind: kind, partCount: 3, isCutOnBothSides: true, cornerRadius: 3)
                    .fill(FormColor.raised.opacity(0.7))
                    .frame(width: 40, height: kind == .consent ? 20 : 36)
            }
        }
        .padding(.top, 16)
        .padding(.trailing, FormColumns.margin)
        .accessibilityHidden(true)
    }
}

/// The floor all columns stand on: what was done last, and the keys.
struct FormGroundSlab: View {
    let editor: FormEditor

    var body: some View {
        HStack(spacing: 24) {
            LastActionText(message: editor.lastAction)
                .font(.form(13, .bold))
                .foregroundStyle(FormColor.bone)
            Spacer(minLength: 0)
            if !editor.isPreviewOnly {
                Text("Arrows select, Option-arrows move")
                    .font(.form(12, .semibold))
                    .foregroundStyle(FormColor.quiet)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, FormColumns.margin)
        .frame(height: FormColumns.groundHeight)
        .background(FormColor.raised)
        .overlay(alignment: .top) { FormColor.edge.frame(height: 3) }
    }
}
