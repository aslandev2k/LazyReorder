/// What may go where. The drag, the menu and the keys all ask here.
enum FormRules {
    static let questionLimitPerSection = 6

    /// Why a block can't go to a place, in words for the person who holds it, short enough for the line below the name of a
    /// section. `nil`: it can.
    /// - Parameter indexInGroup: counted without the block itself, as in the library's moves.
    static func refusalReason(
        forMovingBlockID blockID: String, toGroupID groupID: FormGroupID, indexInGroup: Int, in questionnaire: FormQuestionnaire
    ) -> String? {
        guard let block = questionnaire.block(withID: blockID), let source = questionnaire.place(ofBlockID: blockID) else {
            return "This block is not there any more."
        }
        if block.kind == .welcome { return "The welcome always comes first, so it stays where it is." }
        if block.kind == .consent { return "The consent always comes last, so it stays where it is." }

        let form = questionnaire.formBlocks
        let dependents = form.filter { $0.condition?.questionID == blockID }
        if groupID == .bank {
            return dependents.first.map { "\(name(of: $0, in: questionnaire)) waits for it. Put that one back first." }
        }

        let others = questionnaire.blocks(in: groupID).filter { $0.id != blockID }
        if let welcome = others.firstIndex(where: { $0.kind == .welcome }), indexInGroup <= welcome { return "The welcome always comes first. Try below it." }
        if let consent = others.firstIndex(where: { $0.kind == .consent }), indexInGroup > consent { return "The consent always comes last. Try above it." }
        if source.groupID != groupID, let reason = refusalReason(forAddingBlockOfKind: block.kind, toGroupID: groupID, in: questionnaire) {
            return reason
        }

        // Both sides of a pair, over all sections: where the block would stand among all the others.
        let formWithoutBlock = form.filter { $0.id != blockID }
        let earlierSections = FormGroupID.sections.prefix { $0 != groupID }
        let index = earlierSections.reduce(indexInGroup) { $0 + questionnaire.blocks(in: $1).count { $0.id != blockID } }
        if let condition = block.condition {
            guard let asked = formWithoutBlock.firstIndex(where: { $0.id == condition.questionID }) else {
                // Which one that is, stands in the block itself.
                return "Put the question it goes with into the form first."
            }
            if asked >= index { return "It has to follow \(name(of: formWithoutBlock[asked], in: questionnaire).lowercased()). Try below that one." }
        }
        if let dependent = dependents.first(where: { dependent in
            formWithoutBlock.firstIndex { $0.id == dependent.id }.map { $0 < index } ?? false
        }) {
            return "\(name(of: dependent, in: questionnaire)) depends on it. Try above that one."
        }
        return nil
    }

    /// By its number, which stands at its side in the form: a title may be long, and a reason has one line.
    private static func name(of block: FormBlock, in questionnaire: FormQuestionnaire) -> String {
        questionnaire.questionNumbersByBlockID[block.id].map { "Question \($0)" } ?? "Another block"
    }

    /// Why a section takes no further block of a kind, as one that comes from elsewhere or a copy. `nil`: it does.
    static func refusalReason(
        forAddingBlockOfKind kind: FormBlockKind, toGroupID groupID: FormGroupID, in questionnaire: FormQuestionnaire
    ) -> String? {
        guard groupID != .bank, kind.asksQuestion, questionnaire.questionCount(in: groupID) >= questionLimitPerSection else { return nil }
        return "This section is full. Move a question out first."
    }

    /// Why a block can't be deleted. `nil`: it can.
    static func refusalReason(forDeletingBlockID blockID: String, in questionnaire: FormQuestionnaire) -> String? {
        guard let block = questionnaire.block(withID: blockID) else { return "This block is not there any more." }
        if block.kind.isLocked { return "The \(block.kind.name.lowercased()) always stays in the form." }
        guard let dependent = questionnaire.groups.flatMap(\.blocks).first(where: { $0.condition?.questionID == blockID }) else { return nil }
        return "“\(dependent.title)” waits for an answer to this question. Delete that one first."
    }

    /// Why an option can't be taken away. `nil`: it can.
    static func refusalReason(forRemovingOptionID optionID: String, ofBlockID blockID: String, in questionnaire: FormQuestionnaire) -> String? {
        guard let block = questionnaire.block(withID: blockID) else { return "This block is not there any more." }
        if block.options.count <= FormBlock.optionCounts.lowerBound { return "Visitors need at least two options to pick from." }
        let condition = FormCondition(questionID: blockID, optionID: optionID)
        guard let dependent = questionnaire.groups.flatMap(\.blocks).first(where: { $0.condition == condition }) else { return nil }
        return "“\(dependent.title)” is asked after this answer, so it has to stay."
    }
}
