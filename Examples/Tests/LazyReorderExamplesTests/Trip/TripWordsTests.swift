import AppKit
import Testing
@testable import LazyReorderExamples

struct TripWordsTests {
    private func width(_ text: String, _ size: CGFloat, _ face: String = "AvenirNext-Regular") throws -> CGFloat {
        (text as NSString).size(withAttributes: [.font: try #require(NSFont(name: face, size: size))]).width
    }

    @Test func aTicketSaysWherePriceAndUntilWhenInOneLine() throws {
        let entries = TripStart.days.flatMap(\.entries)
        func words(_ id: String) throws -> String { TripWords.planned(try #require(entries.first { $0.id == id })) }
        #expect(try words("castle") == "Alfama, €15, open until 21:00")
        #expect(try words("viewpoint") == "Graça, free")
        #expect(try words("hotel") == "Baixa, booked")
        #expect(try words("fado") == "Alfama, €55, booked")
    }

    @Test func aWaySaysHowLongAndWhatFreeTimeIsGoodFor() {
        func words(opensAt opens: TripTime, area: TripArea = TripStart.alfama) -> String? {
            TripWords.way(to: tripVisits(of: [tripEntry("a"), tripEntry("b", area: area, opens: opens)], dayStarts: TripTime(9))[1])
        }
        #expect(words(opensAt: TripTime(9)) == "15 min walk")
        #expect(words(opensAt: TripTime(9), area: TripStart.belem) == "30 min by tram or metro")
        #expect(words(opensAt: TripTime(10, 25)) == "15 min walk, then a wait of 10 min")
        #expect(words(opensAt: TripTime(11, 55)) == "15 min walk, then 1 h 40 min for a coffee")
        #expect(words(opensAt: TripTime(14)) == "15 min walk, then 3 h 45 min to rest")
        #expect(TripWords.way(to: tripVisits(of: [tripEntry("a")], dayStarts: TripTime(9))[0]) == nil)
    }

    @Test func aDaySaysHowFullItIs() throws {
        func words(_ id: String, isRaining: Bool = false) throws -> String {
            let group = try #require(TripStart.days.first { $0.id == id })
            return TripWords.day(group, TripSchedule(entries: group.entries, day: try #require(group.day)), isRaining: isRaining)
        }
        #expect(try words("friday") == "A busy day until 22:00. €92 each, 1 h 10 min of walking.")
        #expect(try words("friday", isRaining: true) == "A busy day until 22:00. One visit would be out in the rain.")
        #expect(try words("sunday") == "The whole day is free.")
        #expect(try words("monday").hasPrefix("Planned until 16:30."))
    }

    @Test func theTripSaysWhatItCostsAndWhichDayIsStillFree() {
        #expect(TripWords.trip(TripStart.days) == "9 to 12 April, €191 each so far.")
        #expect(TripWords.whatIsLeft(of: TripStart.days) == "Sunday is still free.")
        var days = TripStart.days
        days[3].entries = []
        #expect(TripWords.whatIsLeft(of: days) == "Sunday and Monday are still free.")
        days[2].entries = [tripEntry("a")]
        days[3].entries = [tripEntry("b")]
        #expect(TripWords.whatIsLeft(of: days) == "There is something for every day.")
        for index in days.indices { days[index].entries = [] }
        #expect(TripWords.whatIsLeft(of: days) == "Nothing is planned yet.")
        #expect([0, 1, 19].map(TripWords.ideas) == ["Every idea has its day.", "One idea is waiting for a day.", "19 ideas are waiting for a day."])
    }

    @Test func aHeldEntrySaysWhatItWouldDoToTheDay() {
        func words(_ entries: [TripEntry], _ index: Int) -> String {
            let visits = tripVisits(of: entries, dayStarts: TripTime(9))
            return TripWords.day(with: .init(starts: visits[index].starts, ends: visits[index].ends, visits: visits))
        }
        #expect(words([tripEntry("a"), tripEntry("b")], 0) == "From 9:00 to 10:00, and the day ends at 11:05.")
        #expect(words([tripEntry("a"), tripEntry("b")], 1) == "From 10:05 to 11:05, and nothing after it.")
    }

    @Test func whatWouldWorkStaysOnOneLine() {
        #expect(TripWords.keepingLastSentenceTogether("It is closed. It would fit at 9:00.") == "It is closed. It\u{A0}would\u{A0}fit\u{A0}at\u{A0}9:00.")
        #expect(TripWords.keepingLastSentenceTogether("It is booked.") == "It is booked.")
    }

    @Test func aTooltipSaysWhenItIsOpen() throws {
        func words(_ id: String) throws -> String { TripWords.tooltip(of: try #require(TripStart.groups.flatMap(\.entries).first { $0.id == id })) }
        #expect(try words("carmo").hasSuffix("Open 10:00 to 19:00, closed on Sundays."))
        #expect(try words("flea-market").hasSuffix("Open 9:00 to 18:00, on Tuesdays and Saturdays only."))
        #expect(try words("viewpoint").hasSuffix("Always open."))
        #expect(try words("hotel").hasSuffix("Booked, so it stays at this time."))
    }

    /// On the smallest page, 870 wide, no line of a ticket is longer than the ticket has room for, wherever an entry goes.
    @Test func noWordOfATicketIsCutOnTheSmallestPage() throws {
        let ticket = min(TripRowLayout.widestTicket, 870 - 288 - TripSpace.group * 2 - TripRowLayout.timeWidth)
        let room = ticket - TripSpace.inset * 2 - TripTicketShape.stubWidth
        for entry in TripStart.groups.flatMap(\.entries) {
            #expect(try width(entry.name, 15, "AvenirNext-DemiBold") <= room, "\(entry.name)")
            for line in [TripWords.planned(entry), TripWords.inTheRain(entry), entry.tip] { #expect(try width(line, 13) <= room, "\(line)") }
        }
    }

    /// The words between two tickets lie on the bare sky, and the glow must not reach far under them: the longest there can
    /// be, on the smallest page, at every hour.
    @Test func theLongestWayIsReadOnTheSkyOfTheSmallestPage() throws {
        let edge = TripSpace.group + TripRowLayout.timeWidth + TripSpace.inset, sky = 870.0 - 288
        let far = TripWay(from: TripStart.belem, to: TripStart.alfama)
        let longest = try [0, 25, 115, 595].map { spare in
            let arrives = TripTime(9), starts = arrives + spare
            let visit = TripVisit(entryID: "a", way: far, arrives: arrives, starts: starts, ends: starts + 30)
            return try width(try #require(TripWords.way(to: visit)), 13)
        }.max()
        let share = TripSky.glowShare(at: (edge + (try #require(longest))) / sky)
        for time in stride(from: 6 * 60, through: 23 * 60, by: 5).map({ TripTime(minutes: $0) }) {
            for isRaining in [false, true] {
                let ground = TripLight.sky(at: time, isRaining: isRaining).mixed(with: TripLight.glow(at: time, isRaining: isRaining), share: share)
                #expect(ground.contrast(with: TripInk.text) >= 4.5, "\(time.text), \(isRaining ? "rain" : "sun"): \(share)")
            }
        }
    }

    /// Every refusal there can be, on the trip as it is at the start, is read whole on the smallest page: in one line in the
    /// heading of the day, and in two on the card in the hand.
    @Test func noRefusalIsCutOnTheSmallestPage() throws {
        let font = try #require(NSFont(name: "AvenirNext-Regular", size: 13)), cardRoom = TripHeldCard.width - TripSpace.inset * 2
        let room = 870 - 288 - TripSpace.group * 2
        var longest: (words: String, width: CGFloat) = ("", 0)
        for entry in TripStart.groups.flatMap(\.entries) where !entry.isBooked {
            for group in TripStart.days {
                for next in group.entries.map(\.id) + [nil] where next != entry.id {
                    guard let move = TripMove(itemID: entry.id, toGroupID: group.id, beforeItemID: next, in: TripStart.groups, items: \.entries),
                          let reason = TripRules.refusalReason(for: entry, move, in: TripStart.groups)
                    else { continue }
                    let onCard = (TripWords.keepingLastSentenceTogether(reason) as NSString).boundingRect(
                        with: CGSize(width: cardRoom, height: 1_000), options: .usesLineFragmentOrigin, attributes: [.font: font]
                    )
                    #expect(onCard.height <= TripHeldCard.highestReason, "\(reason)")
                    let width = try width(reason, 13)
                    if width > longest.width { longest = (reason, width) }
                }
            }
        }
        #expect(longest.width > 0 && longest.width <= room, "\(longest)")
    }
}
