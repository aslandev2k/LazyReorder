/// What the page says of the form, in the words of the one who builds it.
extension FormQuestionnaire {
    /// Below the texts of a block of the form: where it has to stand, or for whom it is asked. `nil`: nothing to know.
    func note(on block: FormBlock, askedQuestionNumber: Int?) -> String? {
        switch block.kind {
        case .welcome: return "Always comes first"
        case .consent: return "Always comes last"
        default:
            guard let condition = block.condition, let askedQuestionNumber,
                  let answer = self.block(withID: condition.questionID)?.options.first(where: { $0.id == condition.optionID })
            else { return nil }
            return "Only after “\(answer.text)” to question \(askedQuestionNumber)"
        }
    }

    /// Below the title of a question of the library: how it is answered, and which one it goes with.
    func answerSentence(for block: FormBlock) -> String {
        let asked = block.condition.flatMap { self.block(withID: $0.questionID)?.title }
        let answer = switch block.kind {
        case .choice: "Pick one of \(block.options.count)"
        case .rating: "Rating, “\(block.lowestGradeName)” to “\(block.highestGradeName)”"
        default: block.kind.name
        }
        return asked.map { "\(answer), goes with “\($0)”" } ?? answer
    }

    func roomSentence(for sectionID: FormGroupID) -> String {
        switch FormRules.questionLimitPerSection - questionCount(in: sectionID) {
        case ...0: "Full, with six questions"
        case 1: "Room for 1 more question"
        case let room: "Room for \(room) more questions"
        }
    }

    var lengthSentence: String {
        let count = questionNumbersByBlockID.count, minutes = minutesToAnswer
        return "\(count) \(count == 1 ? "question" : "questions"), about \(minutes) \(minutes == 1 ? "minute" : "minutes")"
    }

    /// The blocks of the form that a visitor would find a gap in: a question or an option with no words.
    var blockIDsMissingWords: [String] {
        formBlocks.filter { block in
            ([block.title] + block.options.map(\.text)).contains { $0.allSatisfy(\.isWhitespace) }
        }.map(\.id)
    }
}
