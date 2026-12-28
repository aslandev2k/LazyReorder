import LazyReorder
import SwiftUI

/// The library of questions that are not in the form.
struct FormBank: View {
    let editor: FormEditor
    let drag: FormDragState
    let refusals: RefusalReasons<FormGroupID>
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: FormSpace.part) {
            // It says how to begin until somebody has.
            FormHeading(title: FormGroupID.bank.title) {
                Text(editor.hasMovedABlock || editor.isFormLocked ? editor.bankCountSentence : "Drag one into the form")
                    .modifier(FormRefusalInPlace(groupID: .bank, refusals: refusals))
            }
            FormKindFilter(editor: editor).modifier(FormClearWhileRefused(groupID: .bank))
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: FormSpace.part) {
                        LazyReorderForEach(editor.shownBankBlocks, in: FormGroupID.bank) { block in
                            FormBlockRow(block: block, groupID: .bank, editor: editor, drag: drag, focus: $focus)
                        } empty: {
                            FormEmptySpace(
                                groupID: .bank, text: editor.bankKind == nil ? "All questions are in the form" : "No more of this kind",
                                advice: editor.isFormLocked ? nil : "Drop one here to keep it for later."
                            )
                        }
                    }
                }
                .contentMargins(.bottom, FormSpace.section, for: .scrollContent)
                .overlay(alignment: .bottom) { FormListEnd(ground: FormColor.ground) }
                .onChange(of: editor.blockToShow) { _, shown in
                    if let shown { Task { proxy.scrollTo(shown.blockID) } }
                }
            }
        }
    }
}

/// Where a list goes on below its end, it goes into the dark instead of being cut.
struct FormListEnd: View {
    let ground: Color

    var body: some View {
        LinearGradient(colors: [ground.opacity(0), ground], startPoint: .top, endPoint: .bottom)
            .frame(height: FormSpace.section)
            .allowsHitTesting(false)
    }
}

/// The heading of a column or of a section, on the edge of the texts below it.
struct FormHeading<Sentence: View>: View {
    let title: String
    var textEdge = FormSpace.textEdge
    @ViewBuilder let sentence: Sentence

    var body: some View {
        VStack(alignment: .leading, spacing: FormSpace.line) {
            Text(title).font(.formSection).foregroundStyle(FormColor.bone).fixedSize().accessibilityAddTraits(.isHeader)
            sentence.font(.formText).monospacedDigit().foregroundStyle(FormColor.quiet).lineLimit(1)
        }
        .padding(.leading, textEdge)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension FormHeading where Sentence == Text {
    init(title: String, textEdge: CGFloat = FormSpace.textEdge, sentence: String) {
        self.init(title: title, textEdge: textEdge) { Text(sentence) }
    }
}

/// Shows one kind of question only. The choices open below the button, each with the sign of its kind.
private struct FormKindFilter: View {
    let editor: FormEditor
    @State private var isOpen = false

    private static let kinds = [nil] + FormBlockKind.allCases.filter { !$0.isLocked }.map(Optional.some)

    var body: some View {
        VStack(spacing: 0) {
            FormKindChoice(
                name: isOpen ? "Which kind?" : editor.bankKind?.name ?? "Every kind", kind: isOpen ? nil : editor.bankKind,
                symbol: isOpen ? "chevron.up" : "chevron.down"
            ) { isOpen.toggle() }
                .help("Choose which kind of question to show")
                .accessibilityLabel("Show \(editor.bankKind?.name ?? "every kind")")
            if isOpen {
                ForEach(Self.kinds, id: \.self) { kind in
                    FormKindChoice(name: kind?.name ?? "Every kind", kind: kind, symbol: kind == editor.bankKind ? "checkmark" : nil) {
                        editor.bankKind = kind
                        isOpen = false
                    }
                    .accessibilityLabel(kind.map { "Show only \($0.name)" } ?? "Show all questions")
                }
            }
        }
        .background(FormColor.recess, in: .rect(cornerRadius: FormSize.corner))
    }
}

/// One line of the filter: the sign hangs left of the text, as it does in the blocks.
private struct FormKindChoice: View {
    let name: String
    let kind: FormBlockKind?
    let symbol: String?
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: choose) {
            HStack(spacing: FormSpace.word) {
                Text(name).foregroundStyle(FormColor.bone)
                Spacer(minLength: 0)
                if let symbol { Image(systemName: symbol).foregroundStyle(FormColor.quiet) }
            }
            .font(.formText)
            .padding(.leading, FormSpace.textEdge)
            .padding(.trailing, FormSpace.inset)
            .frame(height: FormSize.control)
            .overlay(alignment: .leading) {
                if let kind { FormKindSign(kind: kind).frame(width: FormSize.blockSide) }
            }
            .background(isHovered ? FormColor.surface : .clear, in: .rect(cornerRadius: FormSize.corner))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
