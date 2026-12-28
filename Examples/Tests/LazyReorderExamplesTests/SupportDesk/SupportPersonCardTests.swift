import AppKit
import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// A person's card: the rows that are left out of it, the wheel over it, and what it says when it refuses.
    struct SupportPersonCardTests {
        /// Kwame's five, of which the card shows three and "2 more".
        private static let kwames = SupportPageTests.start.requests(in: .person(4)).map { "\($0.id)" }

        /// What the page says beside a person, where their list is.
        private static func words(at number: Int, on page: HiddenPageWindow) throws -> String {
            let person = try page.frame(of: SupportPageTests.start.people[number - 1].name)
            return page.shownElements.filter { $0.frame.minX >= person.maxX - 1 && (person.minY...person.maxY).contains($0.frame.midY) }
                .flatMap(\.texts).joined(separator: "\n")
        }

        private static func open(refusalShowDuration: Duration = .seconds(60)) async throws -> HiddenPageWindow {
            let page = try await HiddenPageWindow(SupportPage(refusalShowDuration: refusalShowDuration), size: CGSize(width: 1_050, height: 800))
            try await page.waitUntil("the requests are there") { page.shownFrame(of: Self.kwames[0]) != nil }
            return page
        }

        /// Whether the first row of a person is seen.
        private static func showsRows(of number: Int, on page: HiddenPageWindow) -> Bool {
            page.shownFrame(of: "\(SupportPageTests.start.requests(in: .person(number))[0].id)") != nil
        }

        /// Where the people and the rows are.
        private static func places(on page: HiddenPageWindow) -> [String: CGRect] {
            let names = Set(SupportPageTests.start.people.map(\.name))
            let found = page.shownElements.filter { names.contains($0.identifier) || Int($0.identifier) != nil }
            return Dictionary(found.map { ($0.identifier, $0.frame) }) { $0.union($1) }
        }

        /// Whether two pictures show the same in an area.
        private static func isSame(_ one: PagePicture, _ other: PagePicture, in area: CGRect) -> Bool {
            stride(from: area.minY, to: area.maxY, by: 0.5).allSatisfy { y in
                stride(from: area.minX, to: area.maxX, by: 0.5).allSatisfy { x in
                    one.color(at: CGPoint(x: x, y: y)) == other.color(at: CGPoint(x: x, y: y))
                }
            }
        }

        @Test func noGroundOfARowThatIsNotShownStaysInSight() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let kwames = Self.kwames, elsewhere = "\(try SupportPageTests.waiting(.billing).id)"
            /// The picture with the row selected, and with a row of the queue selected in its place.
            func pictures() async throws -> (selected: PagePicture, other: PagePicture) {
                let selected = try await page.stillPicture()
                try await page.click(elsewhere)
                return (selected, try await page.stillPicture())
            }

            // The ground of a selected row is there to be seen.
            let second = try page.frame(of: kwames[1])
            try await page.click(elsewhere)
            let atRest = try await page.stillPicture()
            try await page.click(kwames[1])
            let isGroundSeen = !Self.isSame(try await page.stillPicture(), atRest, in: second)
            #expect(isGroundSeen)

            // Scrolled away above the rows.
            try await page.click("2 more")
            try await page.waitUntil("the rest is shown") { page.isShown("2 more above") }
            let firstSeen = try page.frame(of: kwames[2])
            let above = try await pictures()
            let isNothingAbove = Self.isSame(above.selected, above.other, in: CGRect(x: firstSeen.minX, y: firstSeen.minY - 4, width: firstSeen.width, height: 4))
            #expect(isNothingAbove, "nothing of the selected row above the first one that is seen")

            // Left out below them again.
            try await page.click(kwames[3])
            try await page.click("2 more above")
            try await page.waitUntil("the first ones are shown again") { !page.isShown("more above") }
            let lastSeen = try page.frame(of: kwames[2])
            let below = try await pictures()
            let isNothingBelow = Self.isSame(below.selected, below.other, in: CGRect(x: lastSeen.minX, y: lastSeen.maxY, width: lastSeen.width, height: 4))
            #expect(isNothingBelow, "nothing of the selected row below the last one that is seen")
        }

        @Test func theLineOfADropShowsAtBothEndsOfTheRowsThatAreSeen() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let request = try SupportPageTests.waiting(.billing), other = try SupportPageTests.waiting(.billing, afterTheFirst: 1)
            try await page.dragAndDrop("\(request.id)", to: try SupportPageTests.end(ofListOf: 1, on: page))
            try await page.waitUntil("Priya's list has scrolled") { page.isShown("2 more above") }
            /// The pixels in the color of the lamp on a level of the row.
            func lit(at y: CGFloat, of row: CGRect) throws -> Int {
                try page.picture().count(in: CGRect(x: row.minX + 16, y: y - 2, width: row.width - 32, height: 4)) { color in
                    color.red > 0.98 && (0.76...0.82).contains(color.green) && color.blue < 0.34
                }
            }
            // The third of her five is the first that is seen, the fifth the last.
            let first = try page.frame(of: "39207"), last = try page.frame(of: "\(request.id)")
            try await page.hold("\(other.id)", at: CGPoint(x: first.midX, y: first.minY + 4))
            try await page.waitUntil("the line is above the first row") { (try? lit(at: first.minY, of: first)) ?? 0 > 200 }
            try await page.drag(to: CGPoint(x: last.midX, y: last.maxY - 4))
            try await page.waitUntil("and below the last one") { (try? lit(at: last.maxY, of: last)) ?? 0 > 200 }
            try await page.pressEscape()
            try await page.release()
        }

        /// A hidden window scrolls for no wheel, so this asks which list the window gives a turn of the wheel to.
        @Test func theWheelGoesToAPersonsListWhereverThePointerIsOnIt() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let row = try page.frame(of: Self.kwames[0]), person = try page.frame(of: "Kwame Mensah")
            let list = try #require(try await page.listUnderTheWheel(at: CGPoint(x: row.midX, y: row.midY)))
            let places = [
                ("the words for the rest", try page.point(in: "2 more")),
                ("the room above the rows", CGPoint(x: row.midX, y: person.minY + 6)),
            ]
            for (name, point) in places {
                let under = try await page.listUnderTheWheel(at: point)
                #expect(under === list, "with the pointer on \(name): \(String(describing: under))")
            }
            // A click is not passed on: it still shows the rest.
            try await page.click("2 more")
            try await page.waitUntil("a click shows the rest") { page.isShown("2 more above") }
        }

        @Test func inTheAppTheWheelGoesToTheListOfTheShownPage() async throws {
            let app = try await HiddenPageWindow(ExamplesWindow { $0.content }, size: CGSize(width: 1_400, height: 800))
            defer { app.close() }
            /// The row of the sidebar is selected as a click would: a click in a list waits for the next event.
            func open(_ page: ExamplePage) async throws {
                func table(in view: NSView) -> NSTableView? { (view as? NSTableView) ?? view.subviews.lazy.compactMap(table).first }
                let sidebar = try #require(table(in: app.host))
                sidebar.selectRowIndexes([try #require(ExamplePage.allCases.firstIndex(of: page))], byExtendingSelection: false)
                try await app.waitUntilStill()
            }
            // The pages that were opened before stay in the window, with their lists, under this one.
            for page in [ExamplePage.sprint, .form, .trip, .support] { try await open(page) }
            try await app.waitUntil("the requests are there") { app.shownFrame(of: Self.kwames[0]) != nil }
            let row = try app.frame(of: Self.kwames[0]), words = try app.point(in: "2 more")
            let list = try #require(try await app.listUnderTheWheel(at: CGPoint(x: row.midX, y: row.midY)))
            let under = try await app.listUnderTheWheel(at: words)
            #expect(under === list, "\(String(describing: under))")

            // Support desk stays in the window in its turn, and takes no wheel there.
            try await open(.form)
            let underAnotherPage = try await app.listUnderTheWheel(at: words)
            #expect(underAnotherPage !== list)
        }

        @Test func aRefusalByKeyIsReadAtThePersonWhereTheirRowsAre() async throws {
            let page = try await Self.open()
            defer { page.close() }
            let billing = try SupportPageTests.waiting(.billing), login = try SupportPageTests.waiting(.login)
            let away = "Yuki is away until 13:00. Priya or Ada can take it."
            let places = Self.places(on: page)

            try await page.click("\(billing.id)")
            try await page.pressKey("5")
            var said = try Self.words(at: 5, on: page)
            #expect(said.contains(away), "at Yuki: \(said)")
            for number in 1...4 {
                said = try Self.words(at: number, on: page)
                #expect(!said.contains("away until"), "at \(number): \(said)")
            }
            // Her rows give way to the words. All else is where it was.
            var expected = places
            for row in SupportPageTests.start.requests(in: .person(5)) { expected["\(row.id)"] = nil }
            let isNothingMoved = Self.places(on: page) == expected
            #expect(isNothingMoved)
            try await page.writePicture(named: "support-1050x800-key-refused")
            // A press that is not on her card leaves them.
            try await page.click("\(login.id)")
            try await page.click("Ada Lindqvist")
            said = try Self.words(at: 5, on: page)
            #expect(said.contains(away))

            // A second refusal has its own place, and the first one is over.
            try await page.pressKey("4")
            said = try Self.words(at: 4, on: page)
            #expect(said.contains("Kwame has a full plate with 5 requests. Tom\u{E1}s can take it."), "at Kwame: \(said)")
            said = try Self.words(at: 5, on: page)
            #expect(!said.contains("away until") && Self.showsRows(of: 5, on: page), "at Yuki: \(said)")
        }

        @Test func aPressOnTheCardOnlyBringsTheRowsBack() async throws {
            let page = try await Self.open()
            defer { page.close() }
            let login = try SupportPageTests.waiting(.login), places = Self.places(on: page)
            let covered = try #require(places[Self.kwames[1]]), onTheWords = CGPoint(x: covered.midX, y: covered.midY)
            try await page.click("\(login.id)")

            // A drag from the words takes no row from under them.
            try await page.pressKey("4")
            #expect(!Self.showsRows(of: 4, on: page))
            let queueRow = try page.frame(of: "\(login.id)")
            try await page.press(at: onTheWords)
            try await page.drag(to: CGPoint(x: queueRow.midX, y: queueRow.minY + 4))
            try await page.release()
            #expect(Self.showsRows(of: 4, on: page))
            var isStillThere = try page.frame(of: Self.kwames[1]) == covered
            #expect(isStillThere, "the row is where it was")

            // A click there selects nothing: the key after it still sends the request of the queue.
            try await page.pressKey("4")
            try await page.press(at: onTheWords)
            try await page.release()
            #expect(Self.showsRows(of: 4, on: page))
            isStillThere = try page.frame(of: Self.kwames[1]) == covered
            #expect(isStillThere)

            // On the person it is the same.
            try await page.pressKey("4")
            try await page.click("Kwame Mensah")
            #expect(Self.showsRows(of: 4, on: page))
            try await page.pressKey("2")
            #expect(SupportPageTests.holder(of: login.id, on: page) == 2)
        }

        @Test func aPressHeldOnTheWordsPastTheirTimeTakesNoRow() async throws {
            let page = try await Self.open(refusalShowDuration: .seconds(1.5))
            defer { page.close() }
            let login = try SupportPageTests.waiting(.login), places = Self.places(on: page)
            let covered = try #require(places[Self.kwames[1]]), queueRow = try page.frame(of: "\(login.id)")
            try await page.click("\(login.id)")
            try await page.pressKey("4")
            try await page.press(at: CGPoint(x: covered.midX, y: covered.midY))
            // Longer than the words stand: the rows would be back under the pointer.
            try await Task.sleep(for: .seconds(2))
            try await page.drag(to: CGPoint(x: queueRow.midX, y: queueRow.minY + 4))
            try await page.release()
            #expect(Self.showsRows(of: 4, on: page))
            let isStillThere = try page.frame(of: Self.kwames[1]) == covered
            #expect(isStillThere, "the row is where it was")
        }

        @Test func theNextKeyBringsTheRowsBackAndDoesItsWork() async throws {
            let page = try await Self.open()
            defer { page.close() }
            try await page.click("\(try SupportPageTests.waiting(.billing).id)")
            try await page.pressKey("4")
            #expect(!Self.showsRows(of: 4, on: page))
            // To Priya's first one, which the key after it then asks to put back: she is answering it.
            try await page.pressKey(.rightArrow)
            #expect(Self.showsRows(of: 4, on: page))
            try await page.pressKey("0")
            let isArrowDone = page.isShown("Priya is answering this one right now")
            #expect(isArrowDone)
        }

        @Test func wordsThatStoodTheirTimeGiveTheRowsBackAndTheFootKeepsThem() async throws {
            let page = try await Self.open(refusalShowDuration: .seconds(1.5))
            defer { page.close() }
            try await page.click("\(try SupportPageTests.waiting(.billing).id)")
            try await page.pressKey("5")
            #expect(!Self.showsRows(of: 5, on: page))
            try await page.waitUntil("her rows are back") { Self.showsRows(of: 5, on: page) }
            let said = try Self.words(at: 5, on: page), isSaidAtTheFoot = page.isShown("Yuki is away until 13:00")
            #expect(!said.contains("away until") && isSaidAtTheFoot, "at Yuki: \(said)")
        }

        @Test func aLockedRequestIsRefusedAtThePersonWithItsOwnReasonAlone() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let locked = try #require(SupportPageTests.start.requests(in: .queue).prefix(18).first { $0.isLocked })
            let reason = "\(try #require(locked.answeredBy)) is answering this one right now"
            try await page.click("\(locked.id)")
            try await page.pressKey("3")
            let said = try Self.words(at: 3, on: page)
            #expect(said.contains(reason) && !said.contains("can take it"), "at Ada: \(said)")
        }

        @Test func aTakenRequestEndsTheWordsForGood() async throws {
            let page = try await Self.open()
            defer { page.close() }
            let billing = try SupportPageTests.waiting(.billing), login = try SupportPageTests.waiting(.login)
            try await page.click("\(billing.id)")
            try await page.pressKey("2")
            #expect(!Self.showsRows(of: 2, on: page), "his rows give way to the words")

            try await page.hold("\(login.id)", at: try SupportPageTests.end(ofListOf: 3, on: page))
            try await page.waitUntil("it is held") { page.isShown("can take this") }
            #expect(Self.showsRows(of: 2, on: page))
            try await page.pressEscape()
            try await page.release()
            let said = try Self.words(at: 2, on: page)
            #expect(!said.contains("doesn't handle") && Self.showsRows(of: 2, on: page), "at Tom\u{E1}s: \(said)")
        }
    }
}

/// The time of the words of a refusal, which the menu brings up as the keys do.
struct SupportRefusalTimeTests {
    private let time = Duration.seconds(1)

    @Test func aSecondRefusalStartsTheTimeAgain() async throws {
        let desk = SupportDeskModel(refusalShowDuration: time)
        await desk.load()
        let billing = try #require(desk.shownRequests[.queue]?.first { $0.topic == .billing && !$0.isImportant && !$0.isLocked })
        desk.send(billing.id, to: .person(5))
        #expect(desk.refusal(atPerson: 5) != nil)
        // Not to wait for something: the two refusals are to be apart.
        try await Task.sleep(for: .seconds(0.3))
        let second = ContinuousClock.now
        desk.send(billing.id, to: .person(2))
        #expect(desk.refusal(atPerson: 2) != nil && desk.refusal(atPerson: 5) == nil)
        while desk.personRefusal != nil, .now < second + .seconds(5) { try await Task.sleep(for: .milliseconds(5)) }
        #expect(desk.personRefusal == nil)
        // Had the time of the first one gone on, it would have ended this one 0.3 s early.
        #expect(.now - second >= time, "\(.now - second)")
        #expect(desk.timedOutRefusalCount == 1)
    }
}

private extension HiddenPageWindow {
    /// The list that a turn of the wheel over a point reaches. `nil`: none.
    func listUnderTheWheel(at point: CGPoint) async throws -> NSScrollView? {
        let screen = try #require(NSScreen.screens.first)
        let system = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 0, wheel2: 0, wheel3: 0))
        let inWindow = CGPoint(x: point.x, y: size.height - point.y)
        // Such an event can't be told its window. So its place on the screen is the one it is to have in the window.
        system.location = CGPoint(x: inWindow.x, y: screen.frame.maxY - inWindow.y)
        // The window tells of the event that was sent last, and the page looks at that.
        window.sendEvent(try #require(NSEvent(cgEvent: system)))
        try await waitUntilStill()
        let hit = window.contentView?.hitTest(inWindow)
        return hit as? NSScrollView ?? hit?.enclosingScrollView
    }
}
