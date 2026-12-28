import Testing
@testable import LazyReorderExamples

struct TripLightTests {
    private let day = stride(from: 5 * 60, through: 24 * 60, by: 5).map { TripTime(minutes: $0) }

    @Test func whiteIsReadOnTheSkyAtEveryHour() {
        for time in day {
            for isRaining in [false, true] {
                let contrast = TripLight.sky(at: time, isRaining: isRaining).contrast(with: TripInk.paper)
                #expect(contrast >= 4.5, "\(time.text) in \(isRaining ? "rain" : "sun"): \(contrast)")
            }
        }
    }

    @Test func everyInkIsReadOnItsPaper() {
        for stock in [TripInk.paper, .init(0xF6C83B), TripInk.facade, TripInk.leaf] { #expect(stock.contrast(with: TripInk.deep) >= 4.5) }
        #expect(TripInk.roof.contrast(with: TripInk.paper) >= 4.5)
        for ground in [TripInk.ground, TripInk.deep] {
            #expect(ground.contrast(with: TripInk.paper) >= 4.5 && ground.contrast(with: TripInk.quiet) >= 4.5)
        }
    }

    @Test func theLightIsRoseAtDawnBlueAtNoonHoneyBeforeSunsetAndVioletAtNight() {
        let dawn = TripLight.sky(at: TripTime(7, 15)), noon = TripLight.sky(at: TripTime(13)), evening = TripLight.sky(at: TripTime(18, 30))
        let night = TripLight.sky(at: TripTime(21, 15))
        #expect(dawn.red > dawn.blue && dawn.blue > dawn.green)
        #expect(noon.blue > noon.green && noon.green > noon.red)
        #expect(evening.red > evening.green && evening.green > evening.blue)
        #expect(night.blue > night.red && night.red > night.green)
    }

    @Test func theSunIsUpFromSunriseToSunsetAndHighestBetweenThem() {
        #expect(TripLight.sunHeight(atMinutes: 360) == 0 && TripLight.sunHeight(atMinutes: 1_260) == 0)
        #expect(day.map { (time: $0, height: TripLight.sunHeight(atMinutes: Double($0.minutes))) }.max { $0.height < $1.height }?.time == TripTime(13, 35))
    }

    /// Two rows of a day meet at one minute, so that no seam is seen in the sky.
    @Test func theSkyGoesOnFromRowToRow() throws {
        let group = TripStart.days[0], visits = tripVisits(of: group.entries, dayStarts: try #require(group.day).starts)
        let rows = visits.indices.map { TripRowLayout(visits, at: $0) }
        for (upper, lower) in zip(rows, rows.dropFirst()) { 
            let end = try #require(upper.light.marks.last), start = try #require(lower.light.marks.first)
            #expect(abs(end.minutes - start.minutes) < 0.001)
        }
        for row in rows {
            #expect(row.light.marks.last?.y == row.height)
            let minutes = row.light.samples.map(\.minutes)
            #expect(minutes == minutes.sorted(), "never backwards")
        }
    }

    @Test func aLongerStayHasATallerTicket() {
        let heights = [30, 45, 60, 90, 120].map { TripRowLayout.ticketHeight(minutes: $0) }
        #expect(heights == heights.sorted() && heights[4] > heights[2] + 24)
    }
}
