import AppKit
import Testing
@testable import LazyReorderExamples

/// The sentences of the page, and that there is room for them.
struct SupportWordsTests {
    private static let people = SupportStartData.people

    private static func width(of text: String, _ font: String, _ size: CGFloat) throws -> CGFloat {
        (text as NSString).size(withAttributes: [.font: try #require(NSFont(name: font, size: size))]).width
    }

    @Test func theTimeLeftIsSaidInWordsAndNeverPromisesMoreThanThereIs() {
        let minutes = [4, 73, 99, 100, 180, 2_879, 2_880, 5_903]
        #expect(minutes.map(SupportWords.time) == ["4 min", "73 min", "99 min", "1 h", "3 h", "47 h", "2 days", "4 days"])
        #expect(minutes.map(SupportWords.timeLeft) == minutes.map { SupportWords.time(minutes: $0) + " left" }, "the same time in the queue and with a person")
    }

    @Test func aDayIsRoomOrAFullPlateOrAway() {
        #expect(SupportWords.day(of: Self.people[0], whoHas: 4) == "Room for 4 more")
        #expect(SupportWords.day(of: Self.people[0], whoHas: 0) == "Room for 8")
        #expect(SupportWords.day(of: Self.people[0], whoHas: 8) == "A full plate")
        #expect(SupportWords.day(of: Self.people[4], whoHas: 2) == "Away until 13:00")
        #expect(SupportWords.topics(of: Self.people[2]) == "Shipping, refunds, billing")
        #expect(SupportWords.topics(of: Self.people[3]) == "API, login, billing")
    }

    @Test func oneSentenceSaysWhoHasRoomAndWhatIsWithTheOthers() {
        func words(_ counts: [Int]) -> [String] {
            let day = SupportWords.day(of: Self.people) { counts[$0.id - 1] }
            return [day.headline, day.detail]
        }
        #expect(words([4, 3, 0, 5, 2]) == ["Priya, Tomás and Ada have room", "Kwame has a full plate. Yuki is away until 13:00."])
        #expect(words([8, 6, 0, 5, 2]) == ["Only Ada has room", "Priya, Tomás and Kwame have a full plate. Yuki is away until 13:00."])
        #expect(words([8, 6, 8, 5, 2])[0] == "Nobody has room right now")
        let here = SupportWords.day(of: Array(Self.people.prefix(2))) { _ in 0 }
        #expect(here.detail == "Everybody is here.")
    }

    @Test func sharingOutSaysHowManyStay() {
        #expect(SupportWords.sharedOut(10, of: 10) == "Shared out the 10 most important")
        #expect(SupportWords.sharedOut(7, of: 10) == "Shared out 7 of the 10 most important. Nobody can take the other 3 right now")
        #expect(SupportWords.sharedOut(0, of: 10) == "Nobody can take any of the 10 most important right now")
    }

    @Test func whileARequestIsHeldTheSentenceSaysWhoCanTakeIt() {
        #expect(SupportWords.help(from: ["Priya", "Ada"]).headline == "Priya and Ada can take this")
        #expect(SupportWords.help(from: ["Priya", "Ada"]).detail == "Let go on Priya or Ada, or press Esc.")
        #expect(SupportWords.help(from: []).headline == "Nobody else can take this now")
        #expect(SupportWords.otherHelp(from: ["Priya", "Ada"]) == "Priya or Ada can take it.")
        #expect(SupportWords.otherHelp(from: []) == "Nobody else can take it right now.")
    }

    @Test func theQueueSaysHowManyWaitAndHowManyAreDueSoon() {
        #expect(SupportWords.queue(waitingCount: 10_000, dueSoonCount: 45) == "10,000 waiting, 45 due within half an hour")
        #expect(SupportWords.queue(waitingCount: 12, dueSoonCount: 0) == "12 waiting, none due within half an hour")
        #expect(SupportWords.queue(waitingCount: 0, dueSoonCount: 0) == "Nobody is waiting")
    }

    private static let regular = "AvenirNext-Regular", strong = "AvenirNext-DemiBold"
    nonisolated static let pageSizes = [CGSize(width: 870, height: 720), CGSize(width: 1_050, height: 800), CGSize(width: 1_600, height: 1_000)]

    @Test(arguments: pageSizes) func everySubjectNameAndTopicIsShownWhole(size: CGSize) throws {
        let page = SupportPageLayout(size: size), card = SupportCardLayout(size: page.cardSize, isNarrow: page.isNarrow)
        let store = SupportStartData.make(), requests = store.requestsByID.values, subjects = Set(requests.map(\.subject))
        #expect(subjects.count > 60)
        let time = try Self.width(of: "99 min", Self.regular, 13)
        let sign: CGFloat = 8
        let queueRoom = try page.queueWordsWidth - SupportSpace.part - Self.width(of: "99 min left", Self.regular, 13)
        let customers = try card.showsCustomers ? requests.map { try Self.width(of: $0.customer, Self.regular, 13) }.max() ?? 0 : 0
        let lineRoom = card.rowWordsWidth - time - sign - SupportSpace.line - SupportSpace.part - (customers > 0 ? customers + SupportSpace.part : 0)
        for subject in subjects {
            #expect(try Self.width(of: subject, Self.strong, page.isNarrow ? 14 : 15) < queueRoom, "\(subject), in the queue")
            #expect(try Self.width(of: subject, Self.regular, 13) < lineRoom, "\(subject), with a person")
        }
        for locked in requests.filter({ $0.isLocked && store.listID(of: $0.id) != .queue }) {
            let words = try Self.width(of: locked.subject, Self.regular, 13) + Self.width(of: "Answering", Self.regular, 13)
            #expect(words + SupportSpace.part + (customers > 0 ? customers + SupportSpace.part : 0) < card.rowWordsWidth, "\(locked.subject)")
        }
        let personRoom = card.personWidth - SupportSpace.card - SupportSpace.word - card.circleSize - SupportSpace.part
        for person in Self.people {
            #expect(try Self.width(of: person.name, Self.strong, page.isNarrow ? 14 : 15) < personRoom, "\(person.name)")
            #expect(try Self.width(of: SupportWords.topics(of: person), Self.regular, page.isNarrow ? 12 : 13) < personRoom, "what \(person.name) knows")
        }
    }

    @Test(arguments: pageSizes) func bothSidesEndAtTheMarginsAndCardsShowWholeRows(size: CGSize) {
        let page = SupportPageLayout(size: size), card = SupportCardLayout(size: page.cardSize, isNarrow: page.isNarrow)
        let leftOver = size.width - 2 * page.leadingSpace - page.queueWordsWidth - SupportSpace.area - page.cardSize.width
        #expect((0...1).contains(leftOver), "as much ground at the right as at the left")
        #expect(page.leadingSpace >= page.margin)
        let below = size.height - page.margin - SupportSize.heading - SupportSpace.card - 5 * page.cardSize.height - 4 * SupportSpace.part
        // In a high window the cards are only as high as what is in them.
        #expect(page.cardSize.height == 152 ? below >= page.margin : (page.margin...(page.margin + 5)).contains(below))
        #expect(card.wholeRowCount == (page.isNarrow ? 3 : size.width < 1_600 ? 4 : 5))
        for rowCount in [card.wholeRowCount, card.wholeRowCount + 1, 8] {
            let hasMore = rowCount > card.wholeRowCount
            #expect(card.seenRowCount(of: rowCount) == card.wholeRowCount - (hasMore ? 1 : 0), "the last place says how many more there are")
            #expect(card.marginBelowRows(of: rowCount) + card.airInRow >= SupportSpace.part + (hasMore ? SupportCardLayout.rowHeight : 0))
        }
    }

    /// The foot has three lines beside "Redo" and "Undo", and all the width of the words above where neither is shown.
    @Test func theLongestSentenceOfTheFootIsShownWhole() throws {
        let page = SupportPageLayout(size: Self.pageSizes[0]), font = try #require(NSFont(name: Self.regular, size: 13))
        func lineCount(_ text: String, width: CGFloat) -> Int {
            let box = (text as NSString).boundingRect(with: CGSize(width: width, height: 1_000), options: .usesLineFragmentOrigin, attributes: [.font: font])
            return Int((box.height / (font.ascender - font.descender + font.leading)).rounded())
        }
        let room = page.queueWordsWidth + SupportSpace.card
        let buttons = try ["Redo", "Undo"].map { try Self.width(of: $0, Self.regular, 13).rounded(.up) + 2 * SupportSpace.card + SupportSpace.word }.reduce(0, +)
        for request in SupportStartData.make().requestsByID.values {
            #expect(lineCount(SupportWords.undone(request, isNowWith: nil), width: room - buttons) <= 3, "\(request.subject)")
            #expect(lineCount(SupportWords.redone(request, isNowWith: Self.people[2]), width: room - buttons) <= 3, "\(request.subject)")
            #expect(lineCount(SupportWords.notSaved(request, isAgainWith: nil), width: page.queueWordsWidth) <= 3, "\(request.subject)")
        }
    }
}
