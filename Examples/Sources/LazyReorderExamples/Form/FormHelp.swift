import SwiftUI

/// "What to try", on a sheet of bare wood. A click beside it or Esc takes it away.
struct FormHelp: View {
    let close: () -> Void
    @FocusState private var isFocused: Bool

    private static let lines: [(kind: FormBlockKind, text: String)] = [
        (.shortText, "Take a block out of the box by its colored piece and hold it over the form. Each section says if it fits."),
        (.date, "Hold question 4 above question 3. It is shown by an answer to that one, so it stays below."),
        (.choice, "Add an option to a choice: its edge gets a tooth more, here and in the tower."),
        (.longText, "Click into a question of the box, type, and drag it into the form. You can go on typing."),
        (.rating, "Click a block, then use the arrow keys. With Option they move it, Delete takes it out."),
        (.picture, "Answer the form at the right. “Yes” to question 3 brings up question 4."),
    ]

    var body: some View {
        ZStack {
            FormColor.recess.opacity(0.82)
                .contentShape(.rect)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("What to try").font(.form(28, .black)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: close) { Image(systemName: "xmark").font(.form(14, .black)).frame(width: 28, height: 28).contentShape(.rect) }
                        .buttonStyle(FormInkButtonStyle())
                        .help("Close")
                        .accessibilityLabel("Close")
                }
                ForEach(Self.lines, id: \.text) { line in
                    HStack(alignment: .top, spacing: 16) {
                        FormPiece(kind: line.kind, partCount: 3, isCutOnBothSides: true, cornerRadius: 1.5, sideHeight: 3)
                            .frame(width: 32, height: 34)
                        Text(line.text).font(.form(14, .bold)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .foregroundStyle(FormColor.ink)
            .padding(28)
            .frame(width: 460)
            .background(FormColor.bone, in: .rect(cornerRadius: 14))
            .background(Color.black.opacity(0.5), in: .rect(cornerRadius: 14).offset(x: 10, y: 12))
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onExitCommand(perform: close)
    }
}
