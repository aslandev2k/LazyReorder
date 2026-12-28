import Testing
@testable import LazyReorderExamples

/// The rules with no view: each reason, and beside it the move that is allowed.
struct FormRulesTests {
    private let start = FormData.start

    private func reason(_ blockID: String, to groupID: FormGroupID, at index: Int, in questionnaire: FormQuestionnaire? = nil) -> String? {
        FormRules.refusalReason(forMovingBlockID: blockID, toGroupID: groupID, indexInGroup: index, in: questionnaire ?? start)
    }

    /// The start with one block moved, whatever the rules say.
    private func start(moving blockID: String, to groupID: FormGroupID, at index: Int) -> FormQuestionnaire {
        var questionnaire = start
        if let block = questionnaire.removeBlock(withID: blockID) { questionnaire.insert(block, at: FormPlace(groupID: groupID, indexInGroup: index)) }
        return questionnaire
    }

    @Test func theFirstFormKeepsItsOwnRules() {
        for groupID in FormGroupID.sections {
            #expect(start.questionCount(in: groupID) <= FormRules.questionLimitPerSection)
        }
        #expect(start.formBlocks.first?.kind == .welcome && start.formBlocks.last?.kind == .consent)
        let form = start.formBlocks
        for (index, block) in form.enumerated() {
            guard let condition = block.condition else { continue }
            #expect(form[..<index].contains { $0.id == condition.questionID && $0.options.contains { $0.id == condition.optionID } })
        }
        let all = start.groups.flatMap(\.blocks)
        #expect((25...60).contains(all.count) && Set(all.map(\.id)).count == all.count)
        #expect(all.filter { $0.kind == .choice }.allSatisfy { FormBlock.optionCounts.contains($0.options.count) })
    }

    @Test func nothingGoesBeforeTheWelcome() {
        #expect(reason("machine", to: .aboutYou, at: 0) == "Nothing goes before the welcome.")
        #expect(reason("age", to: .aboutYou, at: 0) == "Nothing goes before the welcome.")
        #expect(reason("machine", to: .aboutYou, at: 1) == nil)
        #expect(reason("fun", to: .yourVisit, at: 0) == nil, "the welcome is in the first section only")
    }

    @Test func nothingGoesAfterTheConsent() {
        #expect(reason("machine", to: .closing, at: 4) == "Nothing goes after the consent.")
        #expect(reason("again", to: .closing, at: 3) == "Nothing goes after the consent.", "the index counts without the block itself")
        #expect(reason("machine", to: .closing, at: 3) == nil)
        #expect(reason("again", to: .closing, at: 1) == nil)
    }

    @Test func theWelcomeAndTheConsentStay() {
        #expect(reason("welcome", to: .yourVisit, at: 1) == "The welcome always comes first.")
        #expect(reason("consent", to: .aboutYou, at: 1) == "The consent always comes last.")
        #expect(reason("welcome", to: .bank, at: 0) != nil && reason("consent", to: .bank, at: 0) != nil)
    }

    @Test func aSectionTakesSixQuestionsAtMost() {
        #expect(start.questionCount(in: .yourVisit) == 5)
        #expect(reason("machine", to: .yourVisit, at: 2) == nil, "the sixth")
        let full = start(moving: "machine", to: .yourVisit, at: 2)
        #expect(full.questionCount(in: .yourVisit) == 6)
        #expect(reason("birthday", to: .yourVisit, at: 2, in: full) == "“Your visit” has six questions already. Take one out first.")
        #expect(reason("name", to: .yourVisit, at: 2, in: full) != nil, "from another section too")
        #expect(reason("machine", to: .yourVisit, at: 0, in: full) == nil, "within a full section all can move")
        #expect(reason("lost", to: .yourVisit, at: 0, in: full) == nil, "what asks nothing does not count")
    }

    @Test func aQuestionComesAfterTheOneItDependsOn() {
        let after = "This is shown by an answer to question 3, so it comes after it."
        #expect(reason("class", to: .aboutYou, at: 1) == after)
        #expect(reason("class", to: .aboutYou, at: 3) == after, "right before it")
        #expect(reason("class", to: .aboutYou, at: 4) == nil, "right after it")
        #expect(reason("class", to: .yourVisit, at: 0) == nil, "in a later section")
        #expect(reason("what broke", to: .aboutYou, at: 5) == "This is shown by an answer to question 8, so it comes after it.", "in an earlier one")
    }

    @Test func aQuestionComesBeforeThoseThatDependOnIt() {
        let before = "Question 4 is shown by an answer given here, so this one comes before it."
        #expect(reason("school", to: .aboutYou, at: 4) == before)
        #expect(reason("school", to: .aboutYou, at: 1) == nil)
        #expect(reason("school", to: .closing, at: 0) == before, "over all sections")
        let apart = start(moving: "class", to: .closing, at: 0)
        #expect(reason("school", to: .yourVisit, at: 3, in: apart) == nil, "the other one is further down now")
        #expect(reason("school", to: .closing, at: 1, in: apart) != nil)
        #expect(reason("school", to: .closing, at: 0, in: apart) == nil)
    }

    @Test func aQuestionWaitsUntilTheOneItDependsOnIsInTheForm() {
        #expect(reason("meal", to: .closing, at: 1) == "This is shown by an answer to “Did you eat at the café?”. Put that one into the form first.")
        #expect(reason("meal", to: .closing, at: 1, in: start(moving: "café", to: .aboutYou, at: 1)) == nil)
    }

    @Test func theBankTakesAllButWhatOthersDependOn() {
        #expect(reason("name", to: .bank, at: 0) == nil)
        #expect(reason("museum", to: .bank, at: 3) == nil)
        #expect(reason("class", to: .bank, at: 0) == nil)
        #expect(reason("school", to: .bank, at: 0) == "Question 4 is shown by an answer given here. Take that one out first.")
        #expect(reason("school", to: .bank, at: 0, in: start(moving: "class", to: .bank, at: 0)) == nil)
    }

    @Test func whatOthersDependOnIsNotDeleted() {
        #expect(FormRules.refusalReason(forDeletingBlockID: "school", in: start) == "Question 4 is shown by an answer given here. Delete that one first.")
        #expect(FormRules.refusalReason(forDeletingBlockID: "café", in: start) == "“What did you have?” is shown by an answer given here. Delete that one first.")
        #expect(FormRules.refusalReason(forDeletingBlockID: "welcome", in: start) != nil)
        #expect(FormRules.refusalReason(forDeletingBlockID: "class", in: start) == nil)
        #expect(FormRules.refusalReason(forRemovingOptionID: "Yes", ofBlockID: "broken", in: start) == "Question 9 is shown by this answer.")
        #expect(FormRules.refusalReason(forRemovingOptionID: "No", ofBlockID: "broken", in: start) == nil)
        #expect(FormRules.refusalReason(forRemovingOptionID: "No", ofBlockID: "school", in: start) == "A choice needs two options.")
    }

    @Test func onlyWhatAsksInTheFormHasANumber() {
        let numbers = start.questionNumbersByBlockID
        #expect(numbers["name"] == 1 && numbers["class"] == 4 && numbers["day"] == 5 && numbers["again"] == 11)
        #expect(numbers.count == 11 && numbers["museum"] == nil && numbers["welcome"] == nil && numbers["travel"] == nil)
        #expect(start(moving: "day", to: .aboutYou, at: 1).questionNumbersByBlockID["name"] == 2)
    }
}
