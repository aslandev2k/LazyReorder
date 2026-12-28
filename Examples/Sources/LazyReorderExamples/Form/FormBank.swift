import LazyReorder
import SwiftUI

/// The box of questions that are not in the form: a compartment for each, with its piece in it.
struct FormBank: View {
    let editor: FormEditor
    let refusals: RefusalReasons<FormGroupID>
    let drag: FormDragState
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        HStack(spacing: 0) {
            box
            FormGroupRim(groupID: .bank, drag: drag)
        }
        .background(FormColor.recess)
    }

    private var box: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
            FormKindFilter(shownKind: Bindable(editor).bankKind)
                .padding(.leading, FormColumns.margin)
                .padding(.trailing, 16)
                .padding(.bottom, 12)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        LazyReorderForEach(editor.shownBankBlocks, in: FormGroupID.bank) { block in
                            FormBlockRow(block: block, isInBank: true, editor: editor, focus: $focus)
                        } empty: {
                            FormEmptySpace(groupID: .bank, text: editor.bankKind.map { "No \($0.name.lowercased()) in the box" } ?? "The box is empty")
                        }
                    }
                }
                .onChange(of: editor.blockToShow) { _, shown in
                    if let shown { Task { proxy.scrollTo(shown.blockID) } }
                }
            }
            .overlay(alignment: .bottom) { FormRefusalSign(groupID: .bank, refusals: refusals) }
            .overlay(alignment: .top) { FormColor.edge.frame(height: 2) }
        }
    }

    private var heading: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(FormGroupID.bank.title).font(.form(20, .black)).foregroundStyle(FormColor.bone).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Text("\(editor.questionnaire.blocks(in: .bank).count)")
                .font(.form(20, .black))
                .monospacedDigit()
                .foregroundStyle(FormColor.quiet)
                .help("Blocks in the box")
        }
        .padding(.leading, FormColumns.margin)
        .padding(.trailing, 16)
        .frame(height: 48)
    }
}

/// Shows one kind of block only. A second click shows all again.
private struct FormKindFilter: View {
    @Binding var shownKind: FormBlockKind?

    var body: some View {
        HStack(spacing: 0) {
            ForEach(FormBlockKind.allCases.filter { !$0.isLocked }, id: \.self) { kind in
                if kind != .shortText { Spacer(minLength: 0).frame(maxWidth: 14) }
                FormKindButton(kind: kind, isShown: shownKind == nil || shownKind == kind, isChosen: shownKind == kind) {
                    shownKind = shownKind == kind ? nil : kind
                }
            }
        }
    }
}

private struct FormKindButton: View {
    let kind: FormBlockKind
    let isShown: Bool
    let isChosen: Bool
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: choose) {
            FormPiece(kind: kind, partCount: 3, isCutOnBothSides: true, cornerRadius: 1, sideHeight: 2)
                .frame(width: 20, height: 20)
                .opacity(isShown || isHovered ? 1 : 0.35)
                .frame(height: 32)
                // The pieces stand on the line of the texts, so their ground reaches over.
                .background { RoundedRectangle(cornerRadius: 6).fill(isChosen || isHovered ? FormColor.raised : .clear).padding(.horizontal, -4) }
                .overlay(alignment: .bottom) { if isChosen { FormColor.bone.frame(height: 2) } }
                .contentShape(Rectangle().inset(by: -2))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help("\(isChosen ? "Show all kinds" : "Show only: \(kind.name)")")
        .accessibilityLabel("Show only \(kind.name)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
