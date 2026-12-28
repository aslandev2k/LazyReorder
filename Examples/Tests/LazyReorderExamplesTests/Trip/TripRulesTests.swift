import LazyReorder
import Testing
@testable import LazyReorderExamples

struct TripRulesTests {
    private func day(_ entries: [TripEntry], on weekday: TripWeekday = .saturday) -> TripGroup {
        TripGroup(id: "day", title: "Day", day: TripDay(number: 1, weekday: weekday, date: "", starts: TripTime(9)), entries: entries)
    }

    private func ideas(_ entries: [TripEntry]) -> TripGroup { TripGroup(id: "ideas", title: "Ideas", entries: entries) }

    /// What the rule says of a move of `entry`, an idea, before `nextID` in the day.
    private func reason(_ entry: TripEntry, before nextID: String?, in group: TripGroup) throws -> String? {
        let groups = [group, ideas([entry])]
        let move = try #require(TripMove(itemID: entry.id, toGroupID: "day", beforeItemID: nextID, in: groups, items: \.entries))
        return TripRules.refusalReason(for: entry, move, in: groups)
    }

    @Test func anEntryThatFitsMayGoAnywhereInADay() throws {
        let group = day([tripEntry("a"), tripEntry("b")])
        for next in ["a", "b", nil] { #expect(try reason(tripEntry("new"), before: next, in: group) == nil) }
    }

    @Test func nothingIsPutBeforeABookedEntryThatWouldMakeItLate() throws {
        let group = day([tripEntry("a"), tripEntry("boat", bookedAt: TripTime(11))])
        #expect(try reason(tripEntry("new", minutes: 50), before: "boat", in: group) == nil, "over at 10:55, there at 11:00")
        #expect(try reason(tripEntry("new", minutes: 55), before: "boat", in: group) == "The boat leaves at 11:00, and you would arrive at 11:05. It would fit at 12:05.")
        #expect(try reason(tripEntry("new", minutes: 55), before: "a", in: group) == "The boat leaves at 11:00, and you would arrive at 11:05. It would fit at 12:05.", "not only right before it")
        #expect(try reason(tripEntry("new", minutes: 55), before: nil, in: group) == nil, "after it there is time")
    }

    @Test func anEntryStartsWhileItIsOpenOrNotAtAll() throws {
        let group = day([tripEntry("a")])
        let museum = tripEntry("museum", closes: TripTime(10, 5))
        #expect(try reason(museum, before: nil, in: group) == "The museum closes at 10:05, and you would arrive at 10:05. It would fit at 9:00.")
        #expect(try reason(museum, before: "a", in: group) == nil)
    }

    @Test func anEntryIsNotPutBeforeAnotherOneThatWouldComeTooLate() throws {
        let group = day([tripEntry("museum", closes: TripTime(10))])
        #expect(try reason(tripEntry("new"), before: "museum", in: group) == "The museum closes at 10:00, and you would arrive at 10:05. It would fit at 10:05.")
    }

    @Test func anEntryGoesNotToADayItIsClosedOn() throws {
        let museum = tripEntry("tile museum", closedOn: [.monday])
        #expect(try reason(museum, before: nil, in: day([], on: .monday)) == "The tile museum is closed on Mondays.")
        #expect(try reason(museum, before: nil, in: day([], on: .sunday)) == nil)
    }

    @Test func nothingGoesBeforeTheFlightInOrAfterTheFlightHome() throws {
        let group = day([
            tripEntry("in", bookedAt: TripTime(9), role: .arrival), tripEntry("a"), tripEntry("home", bookedAt: TripTime(18), role: .departure),
        ])
        #expect(try reason(tripEntry("new"), before: "in", in: group) == "Nothing fits before the flight lands. It would fit at 10:05.")
        #expect(try reason(tripEntry("new"), before: nil, in: group) == "By then you are on the flight home. It would fit at 10:05.")
        #expect(try reason(tripEntry("new"), before: "a", in: group) == nil && reason(tripEntry("new"), before: "home", in: group) == nil)
    }

    @Test func aDayIsOverByElevenAtNight() throws {
        let group = day([tripEntry("dinner", bookedAt: TripTime(20))])
        #expect(try reason(tripEntry("bar", minutes: 115), before: nil, in: group) == nil, "over at 23:00")
        #expect(try reason(tripEntry("bar", minutes: 120), before: nil, in: group) == "The bar would take until 23:05, and a day ends by 23:00. It would fit at 9:00.")
        #expect(try reason(tripEntry("bar", minutes: 240), before: nil, in: group) == "The bar would take until 1:05, and a day ends by 23:00. It would fit at 9:00.")
    }

    @Test func aBookedEntryStaysAndAnIdeaTakesAnyPlaceAmongTheIdeas() throws {
        let boat = tripEntry("boat", bookedAt: TripTime(11)), entry = tripEntry("a", closedOn: Set(TripWeekday.allCases))
        #expect(try reason(boat, before: nil, in: day([])) == "The boat is booked, so it stays where it is.")
        let groups = [day([entry]), ideas([tripEntry("b")])]
        let back = try #require(TripMove(itemID: "a", toGroupID: "ideas", beforeItemID: "b", in: groups, items: \.entries))
        #expect(TripRules.refusalReason(for: entry, back, in: groups) == nil)
    }

    @Test func aMoveWithinItsDayIsCountedWithoutItsOldPlace() throws {
        let entries = [tripEntry("a"), tripEntry("b", closes: TripTime(9, 30)), tripEntry("c")]
        let groups = [day([entries[1], entries[0], entries[2]])]
        let late = try #require(TripMove(itemID: "b", toGroupID: "day", beforeItemID: "c", in: groups, items: \.entries))
        #expect(TripRules.refusalReason(for: entries[1], late, in: groups) == "The b closes at 9:30, and you would arrive at 10:05.")
        let fine = try #require(TripMove(itemID: "a", toGroupID: "day", beforeItemID: nil, in: groups, items: \.entries))
        #expect(TripRules.refusalReason(for: entries[0], fine, in: groups) == nil)
    }

    @Test func aRefusalNamesAnotherDayWhenItsOwnHasNoPlace() throws {
        let museum = tripEntry("museum", closedOn: [.monday])
        var other = day([tripEntry("a")], on: .sunday)
        other = TripGroup(id: "sunday", title: "Sunday", day: other.day, entries: other.entries)
        let groups = [day([], on: .monday), other, ideas([museum])]
        #expect(TripRules.refusalReason(for: museum, anywhereIn: groups[0], of: groups) == "The museum is closed on Mondays. Sunday has room for it.")
        #expect(TripRules.refusalReason(for: museum, anywhereIn: other, of: groups) == nil)
    }

    @Test func theFirstPlaceThatIsRightIsFound() throws {
        let group = day([tripEntry("a"), tripEntry("boat", bookedAt: TripTime(10, 30)), tripEntry("b")])
        let entry = tripEntry("new")
        #expect(TripRules.firstAllowedIndex(for: entry, in: group) == 2, "behind the boat")
        let move = try #require(TripRules.moveToFirstAllowedPlace(of: entry, in: group, of: [group, ideas([entry])]))
        #expect(move.destination.previousItemID == "boat" && move.destination.nextItemID == "b")
        #expect(TripRules.moveToFirstAllowedPlace(of: tripEntry("new", minutes: 900), in: group, of: [group, ideas([entry])]) == nil)
    }

    /// The rule looks at the day an entry goes to only. So a day must stay right when any one of its entries leaves.
    @Test func theTripIsRightAtTheStartAndWithoutAnyOneOfItsEntries() throws {
        for group in TripStart.days {
            let day = try #require(group.day)
            for index in group.entries.indices {
                #expect(firstBreak(group.entries, day) == nil)
                guard !group.entries[index].isBooked else { continue }
                var fewer = group.entries
                fewer.remove(at: index)
                #expect(firstBreak(fewer, day) == nil, "without \(group.entries[index].id)")
            }
        }
    }

    /// Asks the rule of a day as it is: its first entry that is not booked, at the place it has.
    private func firstBreak(_ entries: [TripEntry], _ day: TripDay) -> String? {
        guard let index = entries.firstIndex(where: { !$0.isBooked }) else { return nil }
        var others = entries
        let entry = others.remove(at: index)
        return TripRules.refusalReason(for: entry, at: index, among: others, on: day)
    }

    @Test func theDataHaveEachIdOnceAndEnoughOfThem() {
        let entries = TripStart.groups.flatMap(\.entries)
        #expect(Set(entries.map(\.id)).count == entries.count && (25...60).contains(entries.count))
        #expect(TripStart.groups.first { $0.id == "sunday" }?.entries.isEmpty == true)
    }
}
