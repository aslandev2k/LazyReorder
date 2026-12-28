import Foundation
import Testing
@testable import LazyReorderExamples

struct SupportFlapsTests {
    @Test func aFieldEndsAfterAWholeWordAndNumbersStandAtTheRight() {
        #expect(String(SupportFlapField(text: "Charged twice in November", cellCount: 15).letters) == "CHARGED TWICE  ")
        #expect(String(SupportFlapField(text: "Paid, but late", cellCount: 6).letters) == "PAID  ", "no comma left at the end")
        #expect(String(SupportFlapField(text: "Shipping", cellCount: 8).letters) == "SHIPPING")
        #expect(String(SupportFlapField(text: "0:07", cellCount: 5, isRightAligned: true).letters) == " 0:07")
    }

    @Test func aTurnEndsWithTheRightLettersAfterFourTenthsOfASecond() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        for from in [SupportFlapTurn.From.otherLetters, .sameLetters, .text("ZZZZ")] {
            let turn = SupportFlapTurn(start: start, from: from)
            #expect(turn.end.timeIntervalSince(start) == 0.4)
            for place in 0..<4 {
                let last = try #require(turn.fall(of: "K", at: place, of: 4, was: "Z", now: turn.end))
                #expect(last.to == "K" && last.share == 1)
            }
        }
    }

    @Test func aRowThatWasDroppedShowsItsOwnLettersAllTheTime() {
        let start = Date(timeIntervalSinceReferenceDate: 0), turn = SupportFlapTurn(start: start, from: .sameLetters)
        for hundredth in 0...40 {
            let fall = turn.fall(of: "K", at: 2, of: 9, was: nil, now: start.addingTimeInterval(Double(hundredth) / 100))
            #expect(fall?.from == "K" && fall?.to == "K")
        }
    }

    @Test func onlyTheDigitsThatDifferTurn() {
        let turn = SupportFlapTurn(start: .now, from: .text("120"))
        #expect(turn.fall(of: "1", at: 0, of: 3, was: "1", now: .now) == nil)
        #expect(turn.fall(of: "9", at: 2, of: 3, was: "0", now: .now)?.from == "0")
    }

    @Test func theTurnOfADroppedRowWaitsUntilTheDropHasLanded() throws {
        let turns = SupportRowTurns()
        #expect(turns.firstTurn(of: 7) == nil, "a row that comes in by scrolling stands still")
        turns.turnOverNewRows(.dropped(7))
        let turn = try #require(turns.firstTurn(of: 7))
        #expect(turn.start.timeIntervalSinceNow > 0.12)
        #expect(turn.from == .sameLetters)
        #expect(turns.firstTurn(of: 8) == nil)
    }

    @Test(arguments: [510.0, 620, 700, 960]) func theColumnsOfTheBoardStayInsideIt(width: CGFloat) throws {
        let layout = SupportRowLayout.board(width: width)
        let last = try #require(layout.columns.last)
        #expect(last.x + CGFloat(last.cellCount) * layout.flapSize.pitch <= width - 18)
        let columns = layout.columns.map(\.column)
        #expect(Set([.timeLeft, .number, .subject, .topic]).isSubset(of: columns))
        let subject = try #require(layout.columns.first { $0.column == .subject })
        #expect(subject.cellCount >= 20)
        #expect(columns.contains(.customer) == (width > 700))
    }

    @Test func blankFlapsRollOverManyLettersAndNotTheSameFew() {
        let now = Date.now, turn = SupportFlapTurn(start: now, from: .otherLetters)
        let falls = (0..<21).compactMap { turn.fall(of: " ", at: $0, of: 21, was: nil, now: now) }
        #expect(Set(falls.map(\.from)).count == 21 && Set(falls.map(\.to)).count == 21)
    }
}
