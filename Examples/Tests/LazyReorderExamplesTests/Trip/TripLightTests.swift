import Testing
@testable import LazyReorderExamples

struct TripLightTests {
    private let day = stride(from: 5 * 60, through: 24 * 60, by: 5).map { TripTime(minutes: $0) }

    /// The times stand on the deep side of the sky, the words of a ticket on the night over it, also where it glows.
    @Test func bothColorsOfTextAreReadOnTheSkyAndOnATicketAtEveryHour() {
        for time in day {
            for isRaining in [false, true] {
                let sky = TripLight.sky(at: time, isRaining: isRaining), glow = TripLight.glow(at: time, isRaining: isRaining)
                let grounds = [sky, sky.mixed(with: TripInk.night, share: TripInk.nightOverSkyUnderPointer), glow.mixed(with: TripInk.night, share: TripInk.nightOverSky)]
                for (ground, inks) in zip(grounds, [[TripInk.text, TripInk.quietText], [TripInk.text, TripInk.quietText, TripInk.attention], [TripInk.text, TripInk.quietText]]) {
                    for ink in inks {
                        let contrast = ground.contrast(with: ink)
                        #expect(contrast >= 4.5, "\(time.text) in \(isRaining ? "rain" : "sun"): \(contrast)")
                    }
                }
            }
        }
    }

    @Test func everyTextIsReadOnItsGround() {
        for ground in [TripInk.ground, TripInk.panel, TripInk.card, TripInk.cardUnderPointer] {
            for ink in [TripInk.text, TripInk.quietText, TripInk.attention] { #expect(ground.contrast(with: ink) >= 4.5) }
        }
        for ink in [TripInk.textOnLight, TripInk.quietTextOnLight] { #expect(TripInk.litCard.contrast(with: ink) >= 4.5) }
        #expect(TripInk.lamp.contrast(with: TripInk.textOnLight) >= 4.5)
    }

    @Test func theLightIsRoseAtDawnBlueAtNoonHoneyBeforeSunsetAndVioletAtNight() {
        let dawn = TripLight.sky(at: TripTime(7, 15)), noon = TripLight.sky(at: TripTime(13)), evening = TripLight.sky(at: TripTime(18, 30))
        let night = TripLight.sky(at: TripTime(21, 15))
        #expect(dawn.red > dawn.blue && dawn.blue > dawn.green)
        #expect(noon.blue > noon.green && noon.green > noon.red)
        #expect(evening.red > evening.green && evening.green > evening.blue)
        #expect(night.blue > night.red && night.red > night.green)
    }

    @Test func theLightComesFromOneSideAndIsStrongerByDayThanAtNight() {
        func strength(_ time: TripTime) -> Double { TripLight.glow(at: time).contrast(with: TripInk.night) }
        for time in day { #expect(TripLight.glow(at: time).contrast(with: TripInk.night) > TripLight.sky(at: time).contrast(with: TripInk.night)) }
        #expect(strength(TripTime(13)) > 3 * strength(TripTime(22, 30)) && strength(TripTime(13)) > 3 * strength(TripTime(5, 30)))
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

    @Test func aLongerStayHasATallerTicketWithRoomForItsTip() {
        let heights = [30, 45, 60, 90, 120].map { TripRowLayout.ticketHeight(minutes: $0) }
        #expect(heights == heights.sorted() && heights[2] == heights[1] + TripSpace.line + TripType.bodyHeight)
    }

    @Test func moreFreeTimeIsMoreSky() {
        let heights = [0, 45, 100, 200].map { spare in
            TripRowLayout(tripVisits(of: [tripEntry("a"), tripEntry("b", opens: TripTime(10, 5) + spare)], dayStarts: TripTime(9)), at: 1).spaceAbove
        }
        #expect(heights[0] == heights[1] && heights[2] > heights[1] && heights[3] > heights[2])
    }
}
