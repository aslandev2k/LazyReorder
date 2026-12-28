import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page itself, with mouse and key events.
    struct SupportPageTests {
        static let start = SupportStartData.make()

        /// A request of the queue that is in sight at the start, also in the lowest window.
        static func waiting(_ topic: SupportTopic, afterTheFirst skippedCount: Int = 0) throws -> SupportRequest {
            let shown = start.requests(in: .queue).prefix(7).filter { $0.topic == topic && !$0.isImportant && !$0.isLocked }
            return try #require(shown.dropFirst(skippedCount).first)
        }

        static func open(size: CGSize = CGSize(width: 1_050, height: 800)) async throws -> HiddenPageWindow {
            let page = try await HiddenPageWindow(SupportPage(), size: size)
            let first = try #require(start.requests(in: .queue).first)
            try await page.waitUntil("the requests are there") { page.shownFrame(of: "\(first.id)") != nil }
            return page
        }

        /// Who has a request, by the number of their key. 0 is the queue, `nil`: it is not on screen.
        static func holder(of requestID: Int, on page: HiddenPageWindow) -> Int? {
            guard let frame = page.shownFrame(of: "\(requestID)") else { return nil }
            let person = start.people.first { person in
                page.shownFrame(of: person.name).map { frame.minX >= $0.maxX - 1 && ($0.minY...$0.maxY).contains(frame.midY) } ?? false
            }
            return person?.id ?? 0
        }

        /// The free space below the last row of a person's list, or the lower end of an empty one.
        static func end(ofListOf number: Int, on page: HiddenPageWindow) throws -> CGPoint {
            CGPoint(x: page.size.width - 180, y: try page.frame(of: start.people[number - 1].name).maxY - 6)
        }

        static func subject(_ request: SupportRequest) -> String { "\u{201C}\(request.subject)\u{201D}" }

        static func turnOffTheConnection(on page: HiddenPageWindow) async throws {
            try await page.click("Good to know")
            try await page.click("Connection fails")
            try await page.click("Close the notes")
        }

        private func open() async throws -> HiddenPageWindow { try await Self.open() }
        private func holder(of requestID: Int, on page: HiddenPageWindow) -> Int? { Self.holder(of: requestID, on: page) }

        @Test func aDropLandsAtTheLineAndGoesOnToAnotherPersonAndBack() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), id = "\(request.id)"

            // Above the third of Priya's list, below her two important ones.
            try await page.dragAndDrop(id, to: try page.point(in: "39207", y: 0.25))
            #expect(holder(of: request.id, on: page) == 1)
            #expect(try page.frame(of: id).maxY == page.frame(of: "39207").minY)
            var isSaid = page.isShown("\(Self.subject(request)) is with Priya now")
            #expect(isSaid)

            try await page.dragAndDrop(id, to: try Self.end(ofListOf: 3, on: page))
            #expect(holder(of: request.id, on: page) == 3, "from one person to another, whose list was empty")
            let first = "\(Self.start.requests(in: .queue)[0].id)"
            try await page.dragAndDrop(id, to: try page.point(in: first, y: 0.75))
            #expect(holder(of: request.id, on: page) == 0)
            #expect(try page.frame(of: id).minY == page.frame(of: first).maxY)
            isSaid = page.isShown("\(Self.subject(request)) is back in the queue")
            #expect(isSaid)

            for expected in [3, 1, 0] {
                try await page.pressKey("z", modifiers: .command)
                #expect(holder(of: request.id, on: page) == expected)
            }
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(holder(of: request.id, on: page) == 1)
        }

        @Test func whoCantTakeTheHeldRequestSaysWhyAndWhatWouldWorkAndTakesNothing() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), id = "\(request.id)"
            let reasons = ["Tomás doesn't handle billing", "Kwame has a full plate with 5 requests", "Yuki is away until 13:00. Priya"]
            let areSaidAtRest = reasons.contains { page.isShown($0) }
            #expect(!areSaidAtRest)

            for number in [2, 4, 5] {
                try await page.hold(id, at: try Self.end(ofListOf: number, on: page))
                try await page.waitUntil("each of them says why, and the sentence above who can") {
                    reasons.allSatisfy { page.isShown($0) } && page.isShown("Priya and Ada can take this")
                }
                try await page.release()
                #expect(holder(of: request.id, on: page) == 0)
            }
            let areSaidAfter = reasons.contains { page.isShown($0) } || page.isShown("can take this")
            #expect(!areSaidAfter)
            let canUndo = page.isShown("is with")
            #expect(!canUndo)
        }

        @Test func aPlaceAmongTheImportantOnesIsRefusedWithTheReasonAndTheNextIsTaken() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), id = "\(request.id)", reason = "Important ones stay on top, try lower"
            try await page.hold(id, at: try page.point(in: "39655", y: 0.25))
            try await page.waitUntil("the reason is said") { page.isShown(reason) }
            try await page.drag(to: try page.point(in: "39655", y: 0.75))
            try await page.waitUntil("and gone at a place that is right") { !page.isShown(reason) }
            try await page.drag(to: try page.point(in: "39655", y: 0.25))
            try await page.waitUntil("the reason is said again") { page.isShown(reason) }
            try await page.release()
            #expect(holder(of: request.id, on: page) == 0)
        }

        @Test func escapeMovesNothingAndALockedRequestIsNotTaken() async throws {
            let page = try await open()
            defer { page.close() }
            let id = try Self.waiting(.billing).id, place = try Self.end(ofListOf: 3, on: page)
            let before = page.shownElements
            try await page.hold("\(id)", at: place)
            try await page.waitUntil("it is held") { page.isShown("can take this") }
            try await page.pressEscape()
            #expect(holder(of: id, on: page) == 0)
            let areLightsOn = page.isShown("can take this")
            #expect(!areLightsOn)
            try await page.release()
            #expect(holder(of: id, on: page) == 0)

            let locked = try #require(Self.start.requests(in: .queue).prefix(18).first { $0.isLocked })
            try await page.dragAndDrop("\(locked.id)", to: place)
            #expect(holder(of: locked.id, on: page) == 0)
            #expect(page.shownElements.count == before.count)
        }

        @Test func aMoveThatIsNotSavedIsTakenBackAndThePageSaysSo() async throws {
            let page = try await open()
            defer { page.close() }
            let id = try Self.waiting(.billing).id
            try await Self.turnOffTheConnection(on: page)
            try await page.dragAndDrop("\(id)", to: try Self.end(ofListOf: 3, on: page))
            #expect(holder(of: id, on: page) == 3, "it is shown before the server has answered")
            try await page.waitUntil("it is taken back") { holder(of: id, on: page) == 0 }
            let isSaid = page.isShown("No connection, so \(try Self.subject(Self.waiting(.billing))) is back in the queue") && page.isShown("Not saved")
            #expect(isSaid)
        }

        @Test func aFailedSaveTakesNothingBackWhileAnotherRequestIsHeld() async throws {
            let page = try await open()
            defer { page.close() }
            let id = try Self.waiting(.billing).id, other = try Self.waiting(.billing, afterTheFirst: 1).id
            try await Self.turnOffTheConnection(on: page)
            try await page.dragAndDrop("\(id)", to: try Self.end(ofListOf: 3, on: page))
            try await page.hold("\(other)", at: try Self.end(ofListOf: 1, on: page))
            // Longer than the server needs for its answer.
            try await Task.sleep(for: .seconds(0.6))
            #expect(holder(of: id, on: page) == 3)
            try await page.pressEscape()
            try await page.release()
            try await page.waitUntil("it is taken back now") { holder(of: id, on: page) == 0 }
        }

        @Test func theKeysSendTheSelectedRequestAndNotWhileOneTypes() async throws {
            let page = try await open()
            defer { page.close() }
            let queue = Self.start.requests(in: .queue), request = try Self.waiting(.billing)
            try await page.click("\(request.id)")
            try await page.pressKey("5")
            #expect(holder(of: request.id, on: page) == 0, "Yuki is away")
            try await page.pressKey("3")
            #expect(holder(of: request.id, on: page) == 3)
            // The next one is selected now, and a click takes the first one again.
            try await page.click("\(request.id)")
            try await page.pressKey("0")
            #expect(holder(of: request.id, on: page) == 0)

            try await page.click("\(queue[0].id)")
            try await page.pressKey(.downArrow, modifiers: .option)
            #expect(try page.frame(of: "\(queue[0].id)").midY > page.frame(of: "\(queue[1].id)").midY)

            // Selected again, and Ada would take it: but now the digits are the field's.
            try await page.click("\(request.id)")
            try await page.click("Search")
            try await page.type("3")
            let isTyped = page.isShown("Clear the search")
            #expect(isTyped)
            try await page.pressKey(.delete)
            #expect(holder(of: request.id, on: page) == 0, "typed, and nothing sent")

            // A click on a row gives the keyboard back to the lists.
            try await page.type("\(request.id)")
            try await page.waitUntil("only the found one is shown") { page.shownFrame(of: "\(queue[0].id)") == nil }
            try await page.click("\(request.id)")
            try await page.pressKey("3")
            #expect(holder(of: request.id, on: page) == 3)
        }

        @Test func theRowsThatAreLeftOutAreCountedAndNotTakenUnseen() async throws {
            let page = try await open()
            defer { page.close() }
            // Kwame has five, and there is room for four. Tomás would take the fourth, which lies under the words.
            #expect(page.isShown("2 more"))
            try await page.dragAndDrop("2 more", to: try Self.end(ofListOf: 2, on: page))
            #expect(holder(of: 39_912, on: page) == 4)
            let isAnythingDone = page.isShown("Undo")
            #expect(!isAnythingDone)
            try await page.click("2 more")
            try await page.waitUntil("a click shows the rest") { page.isShown("2 more above") }
        }

        @Test func aDropOnAPersonGoesIntoTheirList() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), other = try Self.waiting(.billing, afterTheFirst: 1)
            try await page.dragAndDrop("\(request.id)", to: try page.point(in: "Ada Lindqvist"))
            #expect(holder(of: request.id, on: page) == 3, "on the name of someone who has nothing")
            // Beside the last row of Priya's, and then high up on someone who has only the one from before.
            let last = try page.frame(of: "39731"), priya = try page.frame(of: "Priya Raman")
            try await page.dragAndDrop("\(other.id)", to: CGPoint(x: priya.midX, y: last.maxY - 3))
            #expect(holder(of: other.id, on: page) == 1)
            // Her list has scrolled, to show its fifth row.
            #expect(try page.frame(of: "\(other.id)").minY == page.frame(of: "39731").maxY)
            try await page.dragAndDrop("\(other.id)", to: try page.point(in: "Ada Lindqvist", y: 0.1))
            #expect(holder(of: other.id, on: page) == 3)
            #expect(try page.frame(of: "\(other.id)").maxY == page.frame(of: "\(request.id)").minY)
        }

        @Test func aDropAmongFilteredRowsStandsBesideItsNeighbourWhenAllAreShown() async throws {
            let page = try await open()
            defer { page.close() }
            let shipping = Self.start.requests(in: .queue).filter { $0.topic == .shipping }
            try await page.click("Shipping")
            try await page.waitUntil("only this topic is shown") { holder(of: shipping[4].id, on: page) == 0 }
            let isOtherShown = page.shownFrame(of: "\(try Self.waiting(.login).id)") != nil
            #expect(!isOtherShown)
            // One of Priya's, which the filter would hide.
            try await page.dragAndDrop("39731", to: try page.point(in: "\(shipping[1].id)", y: 0.25))
            #expect(holder(of: 39_731, on: page) == 0, "it stays in sight where it was dropped")

            try await page.click("All")
            try await page.waitUntil("the hidden ones are back") { page.shownFrame(of: "\(Self.start.requests(in: .queue)[1].id)") != nil }
            #expect(try page.frame(of: "39731").maxY == page.frame(of: "\(shipping[1].id)").minY)
        }

        @Test func theRowsThatAreBuiltFollowTheHeightOfTheWindow() async throws {
            func shownCount(on page: HiddenPageWindow) -> Int {
                let text = page.shownElements.flatMap(\.texts).first { $0.contains("rows are built right now") }
                return text.flatMap { Int($0.prefix { $0 != " " }) } ?? 0
            }
            func builtCount(height: CGFloat) async throws -> Int {
                let page = try await Self.open(size: CGSize(width: 1_050, height: height))
                defer { page.close() }
                try await page.click("Good to know")
                try await page.waitUntil("the count is shown") { shownCount(on: page) > 0 }
                let count = shownCount(on: page)
                try await page.click("Close the notes")
                try await page.dragAndDrop("\(try Self.waiting(.billing).id)", to: try Self.end(ofListOf: 3, on: page))
                try await page.click("Good to know")
                try await page.waitUntil("after a drop too") { page.isShown("of 9,999 rows are built") && abs(shownCount(on: page) - count) < 6 }
                return count
            }
            let low = try await builtCount(height: 720), high = try await builtCount(height: 1_400)
            // A row is 59 points high, and the parts above and below the list take about 370.
            #expect(low >= 8 && low < 30, "\(low)")
            // 680 points more have room for 11 rows more.
            #expect(high - low >= 9 && high < 60, "\(low), then \(high)")
        }
    }
}
