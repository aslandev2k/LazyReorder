/// What may go where. The drag, the menu and the keys all ask here.
enum FormRules {
    static let questionLimitPerSection = 6

    /// Why a block can't go to a place, in words for the person who holds it. `nil`: it can.
    /// - Parameter indexInGroup: counted without the block itself, as in the library's moves.
    static func refusalReason(
        forMovingBlockID blockID: String, toGroupID groupID: FormGroupID, indexInGroup: Int, in questionnaire: FormQuestionnaire
    ) -> String? {
        guard let block = questionnaire.block(withID: blockID), let source = questionnaire.place(ofBlockID: blockID) else {
            return "This block is gone."
        }
        if block.kind == .welcome { return "The welcome always comes first." }
        if block.kind == .consent { return "The consent always comes last." }

        let form = questionnaire.formBlocks
        let numbers = questionnaire.questionNumbersByBlockID
        let dependents = form.filter { $0.condition?.questionID == blockID }
        if groupID == .bank {
            return dependents.first.map { "\(name(of: $0, numbers)) is shown by an answer given here. Take that one out first." }
        }

        let others = questionnaire.blocks(in: groupID).filter { $0.id != blockID }
        if let welcome = others.firstIndex(where: { $0.kind == .welcome }), indexInGroup <= welcome { return "Nothing goes before the welcome." }
        if let consent = others.firstIndex(where: { $0.kind == .consent }), indexInGroup > consent { return "Nothing goes after the consent." }
        if source.groupID != groupID, let reason = refusalReason(forAddingBlockOfKind: block.kind, toGroupID: groupID, in: questionnaire) {
            return reason
        }

        // Both sides of a pair, over all sections: where the block would stand among all the others.
        let formWithoutBlock = form.filter { $0.id != blockID }
        let earlierSections = FormGroupID.sections.prefix { $0 != groupID }
        let index = earlierSections.reduce(indexInGroup) { $0 + questionnaire.blocks(in: $1).count { $0.id != blockID } }
        if let condition = block.condition {
            guard let asked = formWithoutBlock.firstIndex(where: { $0.id == condition.questionID }) else {
                let title = questionnaire.block(withID: condition.questionID)?.title ?? "another question"
                return "This is shown by an answer to “\(title)”. Put that one into the form first."
            }
            if asked >= index { return "This is shown by an answer to question \(numbers[condition.questionID] ?? 0), so it comes after it." }
        }
        if let dependent = dependents.first(where: { dependent in
            formWithoutBlock.firstIndex { $0.id == dependent.id }.map { $0 < index } ?? false
        }) {
            return "\(name(of: dependent, numbers)) is shown by an answer given here, so this one comes before it."
        }
        return nil
    }

    /// Why a section takes no further block of a kind, as one that comes from elsewhere or a copy. `nil`: it does.
    static func refusalReason(
        forAddingBlockOfKind kind: FormBlockKind, toGroupID groupID: FormGroupID, in questionnaire: FormQuestionnaire
    ) -> String? {
        guard groupID != .bank, kind.asksQuestion, questionnaire.questionCount(in: groupID) >= questionLimitPerSection else { return nil }
        return "“\(groupID.title)” has six questions already. Take one out first."
    }

    /// Why a block can't be deleted. `nil`: it can.
    static func refusalReason(forDeletingBlockID blockID: String, in questionnaire: FormQuestionnaire) -> String? {
        guard let block = questionnaire.block(withID: blockID) else { return "This block is gone." }
        if block.kind.isLocked { return "The \(block.kind.name.lowercased()) stays in the form." }
        guard let dependent = questionnaire.groups.flatMap(\.blocks).first(where: { $0.condition?.questionID == blockID }) else { return nil }
        return "\(name(of: dependent, questionnaire.questionNumbersByBlockID)) is shown by an answer given here. Delete that one first."
    }

    /// Why an option can't be taken away. `nil`: it can.
    static func refusalReason(forRemovingOptionID optionID: String, ofBlockID blockID: String, in questionnaire: FormQuestionnaire) -> String? {
        guard let block = questionnaire.block(withID: blockID) else { return "This block is gone." }
        if block.options.count <= FormBlock.optionCounts.lowerBound { return "A choice needs two options." }
        let condition = FormCondition(questionID: blockID, optionID: optionID)
        guard let dependent = questionnaire.groups.flatMap(\.blocks).first(where: { $0.condition == condition }) else { return nil }
        return "\(name(of: dependent, questionnaire.questionNumbersByBlockID)) is shown by this answer."
    }

    private static func name(of block: FormBlock, _ numbers: [String: Int]) -> String {
        numbers[block.id].map { "Question \($0)" } ?? "“\(block.title)”"
    }
}
