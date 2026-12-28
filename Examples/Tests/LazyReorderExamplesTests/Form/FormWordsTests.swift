import SwiftUI
import Testing
@testable import LazyReorderExamples

/// What the page says of the form, and the shape of its blocks, with no window.
struct FormWordsTests {
    private let start = FormData.start

    private func note(on blockID: String) throws -> String? {
        let block = try #require(start.block(withID: blockID)), numbers = start.questionNumbersByBlockID
        return start.note(on: block, askedQuestionNumber: block.condition.flatMap { numbers[$0.questionID] })
    }

    @Test func aNoteIsOnlyWhereThereIsSomethingToKnow() throws {
        #expect(try note(on: "class") == "Only after “Yes” to question 3")
        #expect(try note(on: "welcome") == "Always comes first" && note(on: "consent") == "Always comes last")
        #expect(try note(on: "age") == nil && note(on: "museum") == nil)
    }

    @Test func aQuestionOfTheLibrarySaysHowItIsAnsweredAndWhatItGoesWith() throws {
        #expect(start.answerSentence(for: try #require(start.block(withID: "machine"))) == "Short answer")
        #expect(start.answerSentence(for: try #require(start.block(withID: "age"))) == "Pick one of 5")
        #expect(start.answerSentence(for: try #require(start.block(withID: "class"))) == "Short answer, goes with “Did you come with your school?”")
    }

    @Test func aSectionSaysHowManyQuestionsStillFitIn() {
        #expect(start.roomSentence(for: .aboutYou) == "Room for 2 more questions")
        #expect(start.roomSentence(for: .yourVisit) == "Room for 1 more question")
        let editor = FormEditor()
        editor.performIfAllowed(editor.move(ofBlockID: "town", toEndOfGroupID: .yourVisit))
        #expect(editor.questionnaire.roomSentence(for: .yourVisit) == "Full, with six questions")
    }

    @Test func theFormIsReadyWhenAllOfItHasWords() {
        let editor = FormEditor()
        #expect(editor.questionnaire.blockIDsMissingWords.isEmpty)
        _ = editor.addOption(toBlockID: "age")
        editor.text(\.title, ofBlockID: "fun").wrappedValue = " "
        editor.text(\.title, ofBlockID: "machine").wrappedValue = ""
        #expect(editor.questionnaire.blockIDsMissingWords == ["age", "fun"], "a question of the library is no part of the form")
        editor.undo()
        #expect(editor.questionnaire.blockIDsMissingWords == ["fun"])
    }

    @Test func thePegOfABlockLiesInTheNotchOfTheNextOne() throws {
        let below = 80 + FormSpace.part
        let upper = FormBlockShape(try #require(start.block(withID: "school")), isInBank: false).path(in: CGRect(x: 0, y: 0, width: 300, height: 80))
        let lower = FormBlockShape(try #require(start.block(withID: "class")), isInBank: false).path(in: CGRect(x: 0, y: below, width: 300, height: 80))
        #expect(upper.contains(CGPoint(x: FormJoint.center, y: below + 3)), "the peg reaches into the next block")
        let points = (0...300).flatMap { x in (150...230).map { CGPoint(x: Double(x), y: Double($0) / 2) } }
        #expect(!points.contains { upper.contains($0) && lower.contains($0) }, "and does not touch it")
    }

    @Test func nothingClicksInAboveTheWelcomeAndBelowTheConsent() throws {
        let area = CGRect(x: 0, y: 0, width: 300, height: 80)
        let welcome = FormBlockShape(try #require(start.block(withID: "welcome")), isInBank: false).path(in: area)
        let consent = FormBlockShape(try #require(start.block(withID: "consent")), isInBank: false).path(in: area)
        #expect(welcome.contains(CGPoint(x: FormJoint.center, y: 2)) && welcome.boundingRect.maxY > 80)
        #expect(!consent.contains(CGPoint(x: FormJoint.center, y: 2)) && consent.boundingRect.maxY <= 80)
    }
}
