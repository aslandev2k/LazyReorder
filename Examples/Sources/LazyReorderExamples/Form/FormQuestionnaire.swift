import Foundation

/// The lists of the page: the bank at the left, and the sections of the form from top to bottom.
nonisolated enum FormGroupID: String, Hashable, Sendable {
    case bank, aboutYou, yourVisit, closing

    static let sections: [Self] = [.aboutYou, .yourVisit, .closing]

    var title: String {
        switch self {
        case .bank: "The box"
        case .aboutYou: "About you"
        case .yourVisit: "Your visit"
        case .closing: "Closing"
        }
    }
}

nonisolated enum FormBlockKind: String, CaseIterable, Sendable {
    case shortText, longText, choice, rating, date
    case picture, statement, welcome, consent

    /// A block that asks has a number and counts for its section. The others only tell something.
    var asksQuestion: Bool {
        switch self {
        case .shortText, .longText, .choice, .rating, .date: true
        case .picture, .statement, .welcome, .consent: false
        }
    }

    /// The welcome and the consent have their place in the form.
    var isLocked: Bool { self == .welcome || self == .consent }

    var name: String {
        switch self {
        case .shortText: "Short answer"
        case .longText: "Long answer"
        case .choice: "Choice"
        case .rating: "Rating"
        case .date: "Date"
        case .picture: "Picture"
        case .statement: "Statement"
        case .welcome: "Welcome"
        case .consent: "Consent"
        }
    }

    /// How long a visitor takes for one, about.
    var secondsToAnswer: Int {
        switch self {
        case .shortText: 15
        case .longText: 45
        case .choice, .date: 12
        case .rating: 8
        case .picture, .welcome: 5
        case .statement, .consent: 15
        }
    }
}

struct FormOption: Identifiable, Equatable {
    let id: String
    var text: String
}

/// The answer to another question that a question is shown for.
struct FormCondition: Equatable {
    let questionID: String
    let optionID: String
}

/// All that a block holds is here and not in `@State`: a row that comes to another list is built anew.
struct FormBlock: Identifiable, Equatable {
    var id: String
    let kind: FormBlockKind
    var title: String
    var helpText = ""
    /// What can be chosen. The consent has one: what the box says.
    var options: [FormOption] = []
    var lowestGradeName = ""
    var highestGradeName = ""
    var condition: FormCondition?
    var scene = FormScene.museum

    static let optionCounts = 2...9
    static let gradeCount = 5
}

struct FormGroup: Identifiable, Equatable {
    let id: FormGroupID
    var blocks: [FormBlock]
}

struct FormPlace: Equatable {
    let groupID: FormGroupID
    let indexInGroup: Int
}

/// The form with its sections, and the bank of questions that are not in it.
struct FormQuestionnaire: Equatable {
    var groups: [FormGroup]

    /// All blocks of the form in the order a visitor meets them.
    var formBlocks: [FormBlock] { groups.filter { $0.id != .bank }.flatMap(\.blocks) }

    func blocks(in groupID: FormGroupID) -> [FormBlock] { groups.first { $0.id == groupID }?.blocks ?? [] }

    func place(ofBlockID blockID: String) -> FormPlace? {
        for group in groups {
            if let index = group.blocks.firstIndex(where: { $0.id == blockID }) { return FormPlace(groupID: group.id, indexInGroup: index) }
        }
        return nil
    }

    func block(withID blockID: String) -> FormBlock? {
        for group in groups { if let block = group.blocks.first(where: { $0.id == blockID }) { return block } }
        return nil
    }

    /// The block right below another one in its section, when an answer to that one shows it.
    func blockNotched(intoBlockID blockID: String) -> FormBlock? {
        guard let place = place(ofBlockID: blockID), place.groupID != .bank else { return nil }
        let below = blocks(in: place.groupID).dropFirst(place.indexInGroup + 1).first
        return below?.condition?.questionID == blockID ? below : nil
    }

    mutating func editBlock(withID blockID: String, _ edit: (inout FormBlock) -> Void) {
        for group in groups.indices {
            if let index = groups[group].blocks.firstIndex(where: { $0.id == blockID }) { return edit(&groups[group].blocks[index]) }
        }
    }

    mutating func insert(_ block: FormBlock, at place: FormPlace) {
        guard let group = groups.firstIndex(where: { $0.id == place.groupID }) else { return }
        groups[group].blocks.insert(block, at: min(place.indexInGroup, groups[group].blocks.count))
    }

    mutating func removeBlock(withID blockID: String) -> FormBlock? {
        for group in groups.indices {
            if let index = groups[group].blocks.firstIndex(where: { $0.id == blockID }) { return groups[group].blocks.remove(at: index) }
        }
        return nil
    }

    /// The number of each question of the form. What only tells something has none, and neither has the bank.
    var questionNumbersByBlockID: [String: Int] {
        let questionIDs = formBlocks.filter(\.kind.asksQuestion).map(\.id)
        return Dictionary(uniqueKeysWithValues: zip(questionIDs, 1...))
    }

    func questionCount(in groupID: FormGroupID) -> Int { blocks(in: groupID).count(where: \.kind.asksQuestion) }

    var minutesToAnswer: Int {
        max(1, Int((Double(formBlocks.map(\.kind.secondsToAnswer).reduce(0, +)) / 60).rounded()))
    }
}
