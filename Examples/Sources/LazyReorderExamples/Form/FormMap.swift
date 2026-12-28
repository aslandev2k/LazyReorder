import SwiftUI

/// The whole form seen small, beside it: a mark for each block, in the order of the form and in the color of its side. The
/// one that is selected is lit, the title of each is its tooltip, and a click shows the block. While a block is held, the sections that can't take
/// it step back here too, also those that are out of view.
struct FormMap: View {
    let questionnaire: FormQuestionnaire
    let selectedBlockID: String?
    let drag: FormDragState
    let show: (String) -> Void

    var body: some View {
        let numbers = questionnaire.questionNumbersByBlockID
        VStack(spacing: FormSpace.part) {
            ForEach(FormGroupID.sections, id: \.self) { section in
                VStack(spacing: 0) {
                    ForEach(questionnaire.blocks(in: section)) { block in
                        FormMapMark(block: block, number: numbers[block.id], isSelected: block.id == selectedBlockID) { show(block.id) }
                    }
                }
                .modifier(FormStepBack(groupID: section, drag: drag))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("All blocks of the form")
    }
}

private struct FormMapMark: View {
    let block: FormBlock
    let number: Int?
    let isSelected: Bool
    let show: () -> Void
    @State private var isHovered = false

    var body: some View {
        let name = number.map { "\($0). \(block.title)" } ?? block.title
        Button(action: show) {
            Capsule()
                .fill(isSelected ? FormColor.bone : isHovered ? block.kind.paint.face : block.kind.paint.shade)
                .frame(width: isHovered ? 8 : 4, height: 12)
                .frame(width: FormSpace.inset, height: FormSpace.inset)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onHover { isHovered = $0 }
        .help(name)
        .accessibilityLabel("Show \(name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
