import SwiftUI

/// The whole form seen small: its blocks stand on each other as a tower, with a plank below each section. A click shows
/// that block in the form.
struct FormTower: View {
    let questionnaire: FormQuestionnaire
    let selectedBlockID: String?
    let show: (String) -> Void

    var body: some View {
        let numbers = questionnaire.questionNumbersByBlockID
        GeometryReader { geometry in
            let unit = Self.unitHeight(for: questionnaire, in: geometry.size.height)
            let width = min(geometry.size.width - 16, unit * 3.4)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ForEach(FormGroupID.sections, id: \.self) { section in
                    ForEach(questionnaire.blocks(in: section)) { block in
                        piece(block, number: numbers[block.id], width: width, unit: unit)
                    }
                    if section != .closing { plank(under: section, width: width) }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tower of the form")
    }

    private func piece(_ block: FormBlock, number: Int?, width: CGFloat, unit: CGFloat) -> some View {
        let name = number.map { "\($0). \(block.title)" } ?? block.title
        return FormPiece(kind: block.kind, partCount: block.edgePartCount, isCutOnBothSides: true, cornerRadius: 1.5, sideHeight: 2)
            .frame(width: block.condition == nil ? width : width * 0.66, height: (unit * block.towerUnits).rounded())
            .overlay {
                if block.id == selectedBlockID { Circle().fill(FormColor.ink).frame(width: 7, height: 7).offset(y: -1) }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
            .onTapGesture { show(block.id) }
            .help(name)
            .accessibilityElement()
            .accessibilityLabel("Show \(name)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { show(block.id) }
    }

    private func plank(under section: FormGroupID, width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(FormColor.quiet)
            .frame(width: width + 14, height: 4)
            .padding(.top, 1)
            .help(section.title)
            .accessibilityHidden(true)
    }

    /// So high that the whole form fits, and never so high that a short one looks like another form.
    static func unitHeight(for questionnaire: FormQuestionnaire, in height: CGFloat) -> CGFloat {
        let units = questionnaire.formBlocks.map(\.towerUnits).reduce(0, +)
        return min((height - 14) / max(units, 1), 44)
    }
}

extension FormBlock {
    /// How high the block stands in the tower, near what it is in the form.
    var towerUnits: CGFloat {
        switch kind {
        case .shortText, .statement: 1
        case .longText: 1.25
        case .choice: 0.7 + 0.2 * CGFloat(options.count)
        case .rating: 1.4
        case .date, .consent: 1.1
        case .picture: 1.8
        case .welcome: 1.2
        }
    }
}
