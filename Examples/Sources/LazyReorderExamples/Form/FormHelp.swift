import SwiftUI

/// "What to try". A click beside it or Esc takes it away.
struct FormHelp: View {
    let close: () -> Void
    @FocusState private var isFocused: Bool

    private static let lines = [
        "Take a question from the library by its colored side and hold it over the form. Each section says if it fits in.",
        "Hold question 4 above question 3. Only visitors who came with their school are asked it, so it has to come after.",
        "Point at a question and click any of its texts to edit it. The plus adds an option.",
        "Edit a question in the library, then drag it into the form. You can go on typing.",
        "Click a block and use the arrow keys. With Option they move it, and Delete takes it out.",
        "Fill in the form at the right. “Yes” to question 3 brings up question 4.",
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.6)
                .contentShape(.rect)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: FormSpace.inset) {
                HStack {
                    Text("What to try").font(.formSection).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: close) { Image(systemName: "xmark").font(.formText).frame(width: FormSize.smallButton, height: FormSize.smallButton).contentShape(.rect) }
                        .buttonStyle(FormQuietButtonStyle())
                        .help("Close")
                        .accessibilityLabel("Close")
                }
                ForEach(Self.lines, id: \.self) { line in
                    Text(line).font(.formText).formWrappedText()
                }
            }
            .foregroundStyle(FormColor.bone)
            .padding(FormSpace.area)
            .frame(width: 480)
            .background(FormColor.surface, in: .rect(cornerRadius: FormSize.corner))
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onExitCommand(perform: close)
    }
}
