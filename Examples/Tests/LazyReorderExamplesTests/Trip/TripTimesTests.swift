import Testing
@testable import LazyReorderExamples

/// Entries with nothing in them that a test does not say.
func tripEntry(
    _ id: String, minutes: Int = 60, area: TripArea = TripStart.baixa, opens: TripTime? = nil, closes: TripTime? = nil,
    closedOn: Set<TripWeekday> = [], bookedAt: TripTime? = nil, role: TripEntry.Booking.Role = .duringTheTrip
) -> TripEntry {
    TripEntry(
        id: id, name: id, place: "The \(id)", kind: .sight, area: area, minutes: minutes, opens: opens, closes: closes, closedOn: closedOn,
        booking: bookedAt.map { .init(time: $0, phrase: "The \(id) leaves", role: role) }, tip: ""
    )
}

struct TripTimesTests {
    private func times(_ entries: [TripEntry], from start: TripTime = TripTime(9)) -> [String] {
        tripVisits(of: entries, dayStarts: start).map { "\($0.starts.text) \($0.ends.text)" }
    }

    @Test func aDayWithNothingInItHasNoTimes() {
        #expect(tripVisits(of: [], dayStarts: TripTime(9)).isEmpty)
    }

    @Test func theFirstEntryStartsWithTheDayAndNeedsNoWay() {
        let visit = tripVisits(of: [tripEntry("a", minutes: 45, area: TripStart.belem)], dayStarts: TripTime(8, 15))[0]
        #expect(visit.way == nil && visit.starts == TripTime(8, 15) && visit.ends == TripTime(9))
    }

    @Test func eachEntryStartsAfterTheOneBeforeItAndTheWayBetweenThem() {
        #expect(times([tripEntry("a"), tripEntry("b", area: TripStart.chiado), tripEntry("c", area: TripStart.belem)]) == ["09:00 10:00", "10:10 11:10", "11:40 12:40"])
    }

    @Test func theTimesFollowTheOrder() {
        let long = tripEntry("long", minutes: 120), short = tripEntry("short", minutes: 30)
        #expect(times([long, short]) == ["09:00 11:00", "11:05 11:35"])
        #expect(times([short, long]) == ["09:00 09:30", "09:35 11:35"])
    }

    @Test func anEntryWaitsForItsOpening() {
        let visits = tripVisits(of: [tripEntry("a"), tripEntry("b", opens: TripTime(11))], dayStarts: TripTime(9))
        #expect(visits[1].arrives == TripTime(10, 5) && visits[1].starts == TripTime(11) && visits[1].minutesToSpare == 55)
    }

    @Test func aBookedEntryStartsWhenItIsBookedForWheneverOneArrives() {
        let boat = tripEntry("boat", bookedAt: TripTime(11))
        let early = tripVisits(of: [tripEntry("a"), boat], dayStarts: TripTime(9))[1]
        #expect(early.starts == TripTime(11) && early.minutesToSpare == 55)
        let late = tripVisits(of: [tripEntry("a", minutes: 180), boat], dayStarts: TripTime(9))[1]
        #expect(late.starts == TripTime(11) && late.arrives == TripTime(12, 5) && late.minutesToSpare == 0)
    }

    @Test func aShortWayIsOnFootAndALongOneByTram() {
        let near = TripWay(from: TripStart.baixa, to: TripStart.alfama), far = TripWay(from: TripStart.baixa, to: TripStart.belem)
        #expect(near.isOnFoot && near.minutes == 15 && !far.isOnFoot && far.minutes == 30)
        #expect(TripWay(from: TripStart.baixa, to: TripStart.baixa).minutes == 5, "also next door takes a moment")
    }

    @Test func aDayAddsUpItsPriceAndOnlyTheWaysOnFoot() {
        var first = tripEntry("a"), second = tripEntry("b", area: TripStart.alfama)
        first.price = 12
        second.price = 8
        let day = TripDay(number: 1, weekday: .friday, date: "", starts: TripTime(9))
        let schedule = TripSchedule(entries: [first, second, tripEntry("c", area: TripStart.belem)], day: day)
        #expect(schedule.price == 20 && schedule.minutesOnFoot == 15)
        #expect(schedule.ends == schedule.visits.last?.ends)
    }

    @Test func aLengthIsSaidInHoursAndMinutes() {
        #expect([45, 60, 75, 120].map(TripTime.lengthText) == ["45 min", "1 h", "1 h 15", "2 h"])
        #expect(TripTime(9, 5).text == "09:05")
    }
}
