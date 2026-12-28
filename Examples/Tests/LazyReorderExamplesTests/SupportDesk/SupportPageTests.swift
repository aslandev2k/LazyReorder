import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page itself, with mouse and key events.
    struct SupportPageTests {
        static let start = SupportStartData.make()

        /// A request near the top of the queue.
        static func waiting(_ topic: SupportTopic, isUrgent: Bool = false) throws -> SupportRequest {
            let shown = start.requests(in: .queue).prefix(18)
            return try #require(shown.first { $0.topic == topic && $0.isUrgent == isUrgent && !$0.isLocked })
        }

        static func open(size: CGSize = CGSize(width: 1_050, height: 800)) async throws -> HiddenPageWindow {
            let page = try await HiddenPageWindow(SupportPage(), size: size)
            let first = try #require(start.requests(in: .queue).first)
            try await page.waitUntil("the requests are there") { page.shownFrame(of: "\(first.id)") != nil }
            // The flaps of the start.
            try await Task.sleep(for: .seconds(0.45))
            return page
        }

        /// 0 is the queue, `nil`: it is not on screen.
        static func gate(of requestID: Int, on page: HiddenPageWindow) -> Int? {
            guard let frame = page.shownFrame(of: "\(requestID)") else { return nil }
            return frame.minX < page.size.width / 2 ? 0 : Int(frame.midY / (page.size.height / 5)) + 1
        }

        /// The free space below the last row of a gate, or the middle of an empty one.
        static func end(ofGate number: Int, on page: HiddenPageWindow) -> CGPoint {
            CGPoint(x: page.size.width - 180, y: page.size.height / 5 * CGFloat(number) - 12)
        }

        private func open() async throws -> HiddenPageWindow { try await Self.open() }
        private func gate(of requestID: Int, on page: HiddenPageWindow) -> Int? { Self.gate(of: requestID, on: page) }

        @Test func aDropLandsAtTheLineAndGoesOnToAnotherGateAndBack() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), id = "\(request.id)"

            // Above the third of Priya's list, below her two urgent ones.
            try await page.dragAndDrop(id, to: try page.point(in: "39207", y: 0.25))
            #expect(gate(of: request.id, on: page) == 1)
            #expect(try page.frame(of: id).maxY == page.frame(of: "39207").minY)
            var isSaid = page.isShown("\(id) is with Priya, gate 1")
            #expect(isSaid)

            try await page.dragAndDrop(id, to: Self.end(ofGate: 3, on: page))
            #expect(gate(of: request.id, on: page) == 3, "from one person to another, whose list was empty")
            let first = "\(Self.start.requests(in: .queue)[0].id)"
            try await page.dragAndDrop(id, to: try page.point(in: first, y: 0.75))
            #expect(gate(of: request.id, on: page) == 0)
            #expect(try page.frame(of: id).minY == page.frame(of: first).maxY)
            isSaid = page.isShown("\(id) is in the queue")
            #expect(isSaid)

            for expected in [3, 1, 0] {
                try await page.pressKey("z", modifiers: .command)
                #expect(gate(of: request.id, on: page) == expected)
            }
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(gate(of: request.id, on: page) == 1)
        }

        @Test func gatesThatRefuseTheHeldRequestCloseWithTheReasonAndTakeNothing() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), id = "\(request.id)"
            let reasons = ["Tomás doesn't do Billing", "Kwame has 5 of 5", "Yuki is away until 13:00"]
            let areSaidAtRest = reasons.contains { page.isShown($0) }
            #expect(!areSaidAtRest)

            for number in [2, 4, 5] {
                try await page.hold(id, at: Self.end(ofGate: number, on: page))
                try await page.waitUntil("each closed gate says why") { reasons.allSatisfy { page.isShown($0) } && page.isShown("CLOSED") }
                try await page.release()
                #expect(gate(of: request.id, on: page) == 0)
            }
            let areSaidAfter = page.isShown("CLOSED")
            #expect(!areSaidAfter)
            let canUndo = page.isShown("is with")
            #expect(!canUndo)
        }

        @Test func aPlaceAmongTheUrgentOnesIsRefusedWithTheReasonAndTheNextIsTaken() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), id = "\(request.id)", reason = "Urgent ones stay on top"
            try await page.hold(id, at: try page.point(in: "39655", y: 0.25))
            try await page.waitUntil("the reason is said") { page.isShown(reason) }
            try await page.drag(to: try page.point(in: "39655", y: 0.75))
            try await page.waitUntil("and gone at a place that is right") { !page.isShown(reason) }
            try await page.drag(to: try page.point(in: "39655", y: 0.25))
            try await page.waitUntil("the reason is said again") { page.isShown(reason) }
            try await page.release()
            #expect(gate(of: request.id, on: page) == 0)
        }

        @Test func escapeMovesNothingAndALockedRequestIsNotTaken() async throws {
            let page = try await open()
            defer { page.close() }
            let id = try Self.waiting(.billing).id, place = Self.end(ofGate: 3, on: page)
            let before = page.shownElements
            try await page.hold("\(id)", at: place)
            try await page.waitUntil("it is held") { page.isShown("CLOSED") }
            try await page.pressEscape()
            #expect(gate(of: id, on: page) == 0)
            let isClosed = page.isShown("CLOSED")
            #expect(!isClosed, "the signs are open again")
            try await page.release()
            #expect(gate(of: id, on: page) == 0)

            let locked = try #require(Self.start.requests(in: .queue).prefix(18).first { $0.isLocked })
            try await page.dragAndDrop("\(locked.id)", to: place)
            #expect(gate(of: locked.id, on: page) == 0)
            #expect(page.shownElements.count == before.count)
        }

        @Test func aMoveThatIsNotSavedIsTakenBackAndThePageSaysSo() async throws {
            let page = try await open()
            defer { page.close() }
            let id = try Self.waiting(.billing).id
            try await page.click("Connection fails")
            try await page.dragAndDrop("\(id)", to: Self.end(ofGate: 3, on: page))
            #expect(gate(of: id, on: page) == 3, "it is shown before the server has answered")
            try await page.waitUntil("it is taken back") { gate(of: id, on: page) == 0 }
            let isSaid = page.isShown("No connection: \(id) is back in the queue") && page.isShown("NOT SAVED")
            #expect(isSaid)
        }

        @Test func aFailedSaveTakesNothingBackWhileAnotherRequestIsHeld() async throws {
            let page = try await open()
            defer { page.close() }
            let id = try Self.waiting(.billing).id, other = try Self.waiting(.refund).id
            try await page.click("Connection fails")
            try await page.dragAndDrop("\(id)", to: Self.end(ofGate: 3, on: page))
            try await page.hold("\(other)", at: Self.end(ofGate: 1, on: page))
            // Longer than the server needs for its answer.
            try await Task.sleep(for: .seconds(0.6))
            #expect(gate(of: id, on: page) == 3)
            try await page.pressEscape()
            try await page.release()
            try await page.waitUntil("it is taken back now") { gate(of: id, on: page) == 0 }
        }

        @Test func theKeysSendTheSelectedRequestAndNotWhileOneTypes() async throws {
            let page = try await open()
            defer { page.close() }
            let queue = Self.start.requests(in: .queue), request = try Self.waiting(.billing)
            try await page.click("\(request.id)")
            try await page.pressKey("5")
            #expect(gate(of: request.id, on: page) == 0, "Yuki is away")
            try await page.pressKey("3")
            #expect(gate(of: request.id, on: page) == 3)
            // The next one is selected now, and a click takes the first one again.
            try await page.click("\(request.id)")
            try await page.pressKey("0")
            #expect(gate(of: request.id, on: page) == 0)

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
            #expect(gate(of: request.id, on: page) == 0, "typed, and nothing sent")

            // A click on a row gives the keyboard back to the lists.
            try await page.type("\(request.id)")
            try await page.waitUntil("only the found one is shown") { page.shownFrame(of: "\(queue[0].id)") == nil }
            try await page.click("\(request.id)")
            try await page.pressKey("3")
            #expect(gate(of: request.id, on: page) == 3)
        }

        @Test func aDropOnTheNumberOrTheNameOfAGateGoesIntoItsList() async throws {
            let page = try await open()
            defer { page.close() }
            let request = try Self.waiting(.billing), other = try Self.waiting(.refund)
            try await page.dragAndDrop("\(request.id)", to: try page.point(in: "Gate 3"))
            #expect(gate(of: request.id, on: page) == 3, "on the number of an empty gate")
            // Beside the last row of Priya's, and then over the name of someone who has only the one from before.
            let last = try page.frame(of: "39731"), number = try page.frame(of: "Gate 1")
            try await page.dragAndDrop("\(other.id)", to: CGPoint(x: number.midX, y: last.maxY - 3))
            #expect(gate(of: other.id, on: page) == 1)
            // Her list has scrolled, to show its fifth row.
            #expect(try page.frame(of: "\(other.id)").minY == page.frame(of: "39731").maxY)
            try await page.dragAndDrop("\(other.id)", to: CGPoint(x: page.size.width - 180, y: page.size.height * 0.4 + 24))
            #expect(gate(of: other.id, on: page) == 3)
            #expect(try page.frame(of: "\(other.id)").maxY == page.frame(of: "\(request.id)").minY)
        }

        @Test func aDropAmongFilteredRowsStandsBesideItsNeighbourWhenAllAreShown() async throws {
            let page = try await open()
            defer { page.close() }
            let shipping = Self.start.requests(in: .queue).filter { $0.topic == .shipping }
            try await page.click("Shipping")
            try await page.waitUntil("only this topic is shown") { gate(of: shipping[4].id, on: page) == 0 }
            let isOtherShown = page.shownFrame(of: "\(try Self.waiting(.login).id)") != nil
            #expect(!isOtherShown)
            // One of Priya's, which the filter would hide.
            try await page.dragAndDrop("39731", to: try page.point(in: "\(shipping[2].id)", y: 0.25))
            #expect(gate(of: 39_731, on: page) == 0, "it stays in sight where it was dropped")

            try await page.click("All")
            try await page.waitUntil("the hidden ones are back") { page.shownFrame(of: "\(Self.start.requests(in: .queue)[1].id)") != nil }
            #expect(try page.frame(of: "39731").maxY == page.frame(of: "\(shipping[2].id)").minY)
        }

        @Test func theRowsThatAreBuiltFollowTheHeightOfTheWindow() async throws {
            func shownCount(on page: HiddenPageWindow) -> Int {
                let text = page.shownElements.flatMap(\.texts).first { $0.hasSuffix("00 rows built") || $0.hasSuffix("99 rows built") }
                return text.flatMap { Int($0.prefix { $0 != " " }) } ?? 0
            }
            func builtCount(height: CGFloat) async throws -> Int {
                let page = try await Self.open(size: CGSize(width: 1_050, height: height))
                defer { page.close() }
                try await page.waitUntil("the count is shown") { shownCount(on: page) > 0 }
                let count = shownCount(on: page)
                try await page.dragAndDrop("\(try Self.waiting(.billing).id)", to: Self.end(ofGate: 3, on: page))
                // The count is looked at anew half a second after a drop.
                try await Task.sleep(for: .seconds(1.1))
                #expect(page.isShown("of 9,999 rows built") && abs(shownCount(on: page) - count) < 10, "after a drop too")
                return count
            }
            let low = try await builtCount(height: 720), high = try await builtCount(height: 1_400)
            // A row is 26 points high, and the parts above and below the list take about 240.
            #expect(low >= 18 && low < 60, "\(low)")
            // 680 points more have room for 26 rows more.
            #expect(high - low >= 20 && high < 110, "\(low), then \(high)")
        }
    }
}
