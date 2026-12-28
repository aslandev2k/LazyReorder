import Testing
@testable import LazyReorderExamples

/// What the menu and the keys do, with no view.
struct FormEditorTests {
    private func ids(_ editor: FormEditor, _ groupID: FormGroupID) -> [String] { editor.questionnaire.blocks(in: groupID).map(\.id) }

    @Test func theMenuMovesIntoTheFormBetweenSectionsAndBackAndEachIsUndoneAndRedone() {
        let editor = FormEditor(), start = editor.questionnaire
        var steps = [start]
        editor.performIfAllowed(editor.move(ofBlockID: "machine", toEndOfGroupID: .closing))
        #expect(ids(editor, .closing) == ["read out", "own room", "again", "machine", "consent"], "before the consent")
        steps.append(editor.questionnaire)
        editor.performIfAllowed(editor.move(ofBlockID: "machine", toEndOfGroupID: .yourVisit))
        #expect(ids(editor, .yourVisit).last == "machine")
        steps.append(editor.questionnaire)
        editor.performIfAllowed(editor.move(ofBlockID: "machine", toEndOfGroupID: .bank))
        #expect(ids(editor, .bank).last == "machine")
        steps.append(editor.questionnaire)

        for step in steps.dropLast().reversed() {
            editor.undo()
            #expect(editor.questionnaire == step)
        }
        #expect(!editor.canUndo)
        for step in steps.dropFirst() {
            editor.redo()
            #expect(editor.questionnaire == step)
        }
        #expect(!editor.canRedo)
    }

    @Test func aStepAtTheEndOfASectionLeadsIntoTheNextOne() {
        let editor = FormEditor()
        editor.select("class")
        editor.moveSelected(stepsForward: 1)
        #expect(ids(editor, .yourVisit).first == "class")
        editor.moveSelected(stepsForward: -1)
        #expect(ids(editor, .aboutYou).last == "class")
        editor.moveSelected(stepsForward: -1)
        #expect(ids(editor, .aboutYou).last == "class" && editor.lastAction.contains("comes after it"), "and it says why not further")
    }

    @Test func aBlockOfTheBankGoesIntoTheFirstSectionThatTakesIt() {
        let editor = FormEditor()
        editor.select("machine")
        editor.moveSelectedIntoForm()
        #expect(ids(editor, .aboutYou).last == "machine")
        for blockID in ["birthday", "town", "travel"] {
            editor.select(blockID)
            editor.moveSelectedIntoForm()
        }
        #expect(editor.questionnaire.questionCount(in: .aboutYou) == 6)
        #expect(ids(editor, .yourVisit).last == "town")
        editor.select("school")
        editor.moveSelectedToBank()
        #expect(ids(editor, .aboutYou).contains("school") && editor.lastAction.hasPrefix("Question 4 is shown"))
    }

    @Test func aStepInTheBoxIsOneBlockThatIsSeen() {
        let editor = FormEditor()
        editor.bankKind = .shortText
        #expect(editor.shownBankBlocks.map(\.id) == ["machine", "scientist", "town"])
        editor.select("machine")
        editor.moveSelected(stepsForward: 1)
        #expect(editor.shownBankBlocks.map(\.id) == ["scientist", "machine", "town"])
        editor.undo()
        #expect(editor.questionnaire == FormData.start)
    }

    @Test func theGroupsWithRoomAreThoseWithOnePlaceAtLeast() {
        let editor = FormEditor()
        #expect(editor.groupIDsWithRoom(forBlockID: "machine") == [.bank, .aboutYou, .yourVisit, .closing], "closing has room before the consent")
        #expect(editor.groupIDsWithRoom(forBlockID: "meal") == [.bank], "it waits for another question")
        #expect(editor.groupIDsWithRoom(forBlockID: "school") == [.aboutYou])
        editor.performIfAllowed(editor.move(ofBlockID: "town", toEndOfGroupID: .yourVisit))
        #expect(editor.groupIDsWithRoom(forBlockID: "machine") == [.bank, .aboutYou, .closing])
    }

    @Test func aDeletedBlockComesBackWithWhatWasTyped() {
        let editor = FormEditor()
        editor.text(\.title, ofBlockID: "name").wrappedValue = "Who are you?"
        let typed = editor.questionnaire
        editor.delete("name")
        #expect(editor.questionnaire.block(withID: "name") == nil && editor.questionnaire.questionNumbersByBlockID["age"] == 1)
        editor.undo()
        #expect(editor.questionnaire == typed)
        editor.redo()
        #expect(editor.questionnaire.block(withID: "name") == nil)
        editor.delete("welcome")
        #expect(editor.questionnaire.block(withID: "welcome") != nil)
    }

    @Test func aCopyComesRightBelowAndAFullSectionTakesNone() throws {
        let editor = FormEditor()
        editor.duplicate("fun")
        let copyID = try #require(editor.selectedBlockID)
        #expect(ids(editor, .yourVisit)[3...4] == ["fun", copyID])
        editor.text(\.title, ofBlockID: copyID).wrappedValue = "How much fun was the café?"
        let typed = editor.questionnaire
        editor.undo()
        #expect(editor.questionnaire == FormData.start && editor.selectedBlockID == nil)
        editor.redo()
        #expect(editor.questionnaire == typed, "with what was typed")
        editor.duplicate("fun")
        #expect(editor.questionnaire == typed && editor.lastAction.contains("six questions"))
    }

    @Test func optionsComeAndGoAndNineAreTheMost() throws {
        let editor = FormEditor()
        let added = (0..<9).compactMap { _ in editor.addOption(toBlockID: "school") }
        #expect(added.count == 7 && editor.questionnaire.block(withID: "school")?.options.count == 9)
        for _ in added { editor.undo() }
        #expect(editor.questionnaire == FormData.start)
        editor.removeOption(withID: "5 to 7", fromBlockID: "age")
        #expect(editor.questionnaire.block(withID: "age")?.options.map(\.text) == ["Under 5", "8 to 10", "11 to 13", "14 or older"])
        editor.undo()
        #expect(editor.questionnaire == FormData.start)
        editor.removeOption(withID: "Yes", fromBlockID: "school")
        #expect(editor.questionnaire == FormData.start)
    }

    @Test func startingOverCanBeUndone() {
        let editor = FormEditor()
        editor.performIfAllowed(editor.move(ofBlockID: "machine", toEndOfGroupID: .aboutYou))
        let changed = editor.questionnaire
        editor.startOver()
        #expect(editor.questionnaire == FormData.start)
        editor.undo()
        #expect(editor.questionnaire == changed)
        editor.undo()
        #expect(editor.questionnaire == FormData.start)
    }

    @Test func aBlockThatGoesBackIsSeenInTheBankWhateverItShows() {
        let editor = FormEditor()
        editor.bankKind = .date
        #expect(editor.shownBankBlocks.map(\.id) == ["birthday", "last visit"])
        editor.performIfAllowed(editor.move(ofBlockID: "day", toEndOfGroupID: .bank))
        #expect(editor.bankKind == .date && editor.shownBankBlocks.map(\.id).contains("day"))
        editor.performIfAllowed(editor.move(ofBlockID: "name", toEndOfGroupID: .bank))
        #expect(editor.bankKind == nil)
    }

    @Test func previewOnlyLeavesAllAsItIs() {
        let editor = FormEditor()
        editor.select("name")
        editor.isPreviewOnly = true
        editor.moveSelected(stepsForward: 1)
        editor.moveSelectedToBank()
        editor.duplicate("name")
        editor.delete("name")
        #expect(editor.questionnaire == FormData.start)
    }
}
