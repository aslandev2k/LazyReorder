import SwiftUI

/// The row of both lists: a compartment of the box, or a block of the form. It is one type of view for all, as the
/// library asks.
struct FormBlockRow: View {
    let block: FormBlock
    let isInBank: Bool
    var number: Int?
    /// What has to be answered for this question to be shown.
    var conditionNote: String?
    var isNotchedIntoBlockAbove = false
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Group {
            if isInBank { compartment } else { wideBlock }
        }
        .contentShape(.rect)
        .onTapGesture {
            editor.select(block.id)
            focus = .lists
        }
        .contextMenu { FormBlockMenu(block: block, isInBank: isInBank, editor: editor, focus: $focus) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(block.id)
    }

    // MARK: In the box

    private var compartment: some View {
        HStack(alignment: .top, spacing: 0) {
            FormPiece(kind: block.kind, partCount: block.edgePartCount, isCutOnBothSides: true, cornerRadius: 2, sideHeight: 4)
                .frame(width: 36, height: 38)
                .padding(.top, 2)
                .padding(.leading, FormColumns.margin)
                .frame(maxHeight: .infinity, alignment: .top)
                .modifier(FormBlockHandle(width: 72, isInBank: true, block: block, number: nil, editor: editor, focus: $focus))
            VStack(alignment: .leading, spacing: 4) {
                field(\.title, name: "Question", size: 14, weight: .bold, focusID: .title(blockID: block.id), color: FormColor.bone)
                Text(compartmentNote).font(.form(12)).foregroundStyle(FormColor.quiet).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.trailing, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { FormColor.raised.frame(height: 2) }
        .overlay { FormCompartmentMark() }
        .overlay { FormSelectionMark(block: block, isInBank: true, editor: editor, focus: $focus) }
    }

    private var compartmentNote: String {
        if let condition = block.condition, let title = editor.questionnaire.block(withID: condition.questionID)?.title {
            return "Shown for an answer to “\(title)”"
        }
        return block.kind == .choice ? "\(block.options.count) options" : block.kind.name
    }

    // MARK: In the form

    private var wideBlock: some View {
        HStack(alignment: .top, spacing: 0) {
            FormBlockFace(block: block, number: number)
                .modifier(FormBlockHandle(width: FormBlock.edgeWidth, block: block, number: number, editor: editor, focus: $focus))
            VStack(alignment: .leading, spacing: 6) {
                if let conditionNote { Text(conditionNote).font(.form(12, .heavy)).foregroundStyle(FormColor.ink) }
                field(
                    \.title, name: block.kind == .picture ? "Caption" : "Question", size: titleSize, weight: .heavy,
                    focusID: .title(blockID: block.id)
                )
                .padding(.trailing, 24)
                if block.kind != .picture {
                    field(\.helpText, name: "Help text", size: 14, weight: .semibold, focusID: .helpText(blockID: block.id))
                }
                FormBlockParts(block: block, editor: editor, focus: $focus)
            }
            .padding(EdgeInsets(top: 16, leading: 12, bottom: 18, trailing: 16))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay(alignment: .topTrailing) { menuButton }
        .padding(.bottom, 6)
        .fixedSize(horizontal: false, vertical: true)
        .background { FormPiece(kind: block.kind, partCount: block.edgePartCount) }
        .overlay(alignment: .topLeading) { if isNotchedIntoBlockAbove { tongue } }
        .overlay { FormPegHoles(block: block).padding(.bottom, 6) }
        .overlay { FormLandingMark(block: block, editor: editor).padding(.bottom, 6) }
        .overlay { FormSelectionMark(block: block, isInBank: false, editor: editor, focus: $focus) }
        .padding(.leading, block.indentInForm)
    }

    private var titleSize: CGFloat { block.kind == .welcome ? 28 : 19 }

    /// Reaches up into the block of the question this one depends on.
    private var tongue: some View {
        UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
            .fill(block.kind.paint.face)
            .frame(width: 44, height: 30)
            .background { UnevenRoundedRectangle(topLeadingRadius: 11, topTrailingRadius: 11).fill(FormColor.ground).padding([.horizontal, .top], -3).padding(.bottom, 4) }
            .offset(x: FormBlock.tongueInset, y: -26)
            .allowsHitTesting(false)
    }

    private var menuButton: some View {
        Menu {
            FormBlockMenu(block: block, isInBank: isInBank, editor: editor, focus: $focus)
        } label: {
            Image(systemName: "ellipsis").font(.form(15, .black)).foregroundStyle(FormColor.ink).frame(width: 28, height: 28).contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .padding(8)
        .opacity(isEnabled ? 1 : 0)
        .help("Move, duplicate or delete")
        .accessibilityLabel("Menu of the block")
    }

    private func field(
        _ keyPath: WritableKeyPath<FormBlock, String>, name: String, size: CGFloat, weight: Font.Weight, focusID: FormFocus, color: Color = FormColor.ink
    ) -> some View {
        FormTextField(name: name, text: editor.text(keyPath, ofBlockID: block.id), font: .form(size, weight), color: color, focusID: focusID, focus: $focus)
    }
}

/// The number of a question on the cut end of its block.
private struct FormBlockFace: View {
    let block: FormBlock
    let number: Int?

    var body: some View {
        VStack(spacing: 6) {
            if block.kind.isLocked { FormScrew() }
            if let number { Text("\(number)").font(.form(number < 10 ? 32 : 28, .black)).monospacedDigit().tracking(-1).frame(height: 32) }
        }
        .foregroundStyle(FormColor.ink)
        .padding(.top, block.kind == .shortText ? 0 : block.kind == .welcome ? 24 : block.kind == .consent ? 18 : 14)
        .padding(.leading, block.kind == .rating ? 32 : 26)
        // On a half circle the middle is the widest.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: block.kind == .shortText ? .center : .top)
    }
}

/// The welcome and the consent are screwed to the floor.
private struct FormScrew: View {
    var body: some View {
        Circle()
            .fill(FormBlockKind.welcome.paint.shade)
            .overlay { FormColor.ink.frame(width: 14, height: 3).rotationEffect(.degrees(-35)) }
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
    }
}

/// Makes the cut edge of a block what it is dragged by. A view, not a `Button`, which would keep the drag to itself.
struct FormBlockHandle: ViewModifier {
    let width: CGFloat
    var isInBank = false
    let block: FormBlock
    let number: Int?
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func body(content: Content) -> some View {
        let canDrag = isEnabled && !block.kind.isLocked
        content
            .frame(width: width, alignment: .leading)
            .overlay(alignment: .bottomTrailing) {
                // Without a number the edge would say nothing of what it is for.
                if canDrag, isHovered || block.kind == .statement && !isInBank { grip }
            }
            .contentShape(.rect)
            .onHover { isHovered = $0 }
            .pointerStyle(canDrag ? .grabIdle : nil)
            .lazyReorderHandle()
            .help(block.kind.isLocked ? "The \(block.kind.name.lowercased()) stays where it is" : "\(block.kind.name): drag it by this edge")
            .accessibilityElement()
            .accessibilityIdentifier("edge of \(block.id)")
            .accessibilityLabel([number.map { "Question \($0)" }, block.kind.name].compactMap(\.self).joined(separator: ", "))
            .accessibilityActions {
                if canDrag {
                    Button("Move up") { move(-1) }
                    Button("Move down") { move(1) }
                }
            }
    }

    private var grip: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<3, id: \.self) { _ in GridRow { Circle(); Circle() } }
        }
        .foregroundStyle(FormColor.ink)
        .frame(width: 12, height: 20)
        .padding(12)
    }

    private func move(_ steps: Int) {
        editor.keepingFocus($focus) { editor.performIfAllowed(editor.move(ofBlockID: block.id, stepsForward: steps)) }
    }
}

/// A line around the selected block, along its cut. It is full while the keys work on it.
private struct FormSelectionMark: View {
    let block: FormBlock
    let isInBank: Bool
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        if editor.selectedBlockID == block.id {
            let color = FormColor.bone.opacity(focus == .lists ? 1 : 0.5)
            Group {
                if isInBank {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(color, lineWidth: 3).padding(4)
                } else {
                    FormPieceShape(kind: block.kind, partCount: block.edgePartCount)
                        .stroke(color, style: StrokeStyle(lineWidth: 4, lineJoin: .round))
                        .padding(.bottom, 6)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

/// The same for a right click and for the button on the block. What the rules refuse can't be chosen.
struct FormBlockMenu: View {
    let block: FormBlock
    let isInBank: Bool
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        entry("Move up", editor.move(ofBlockID: block.id, stepsForward: -1))
        entry("Move down", editor.move(ofBlockID: block.id, stepsForward: 1))
        Divider()
        ForEach(FormGroupID.sections, id: \.self) { section in
            entry("Move to “\(section.title)”", editor.move(ofBlockID: block.id, toEndOfGroupID: section))
        }
        if !isInBank { entry("Put back into the box", editor.move(ofBlockID: block.id, toEndOfGroupID: .bank)) }
        Divider()
        Button("Duplicate") { editor.duplicate(block.id) }.disabled(block.kind.isLocked)
        Button("Delete") { editor.delete(block.id) }.disabled(block.kind.isLocked)
    }

    private func entry(_ title: String, _ move: FormMove?) -> some View {
        Button(title) { editor.keepingFocus($focus) { editor.performIfAllowed(move) } }
            .disabled(move.map { editor.refusalReason(for: $0) != nil } ?? true)
    }
}
