import Foundation
import Observation
import SwiftUI
import Testing
@testable import LazyReorder

private typealias Move = LazyReorderMove<Int, String>

/// The app's one rule for every place, without any view. Side by side, each list 100 wide and 20 apart: a with 1, 2 and
/// 3, b with 11 and 12, and c with nothing. Rows are 40 high.
struct AllowsMoveTests {
    private struct PlainItem: Identifiable { let id: Int }

    private struct Group: Identifiable {
        let id: String
        var items: [PlainItem]
    }

    /// Data of the app that tells when it changes.
    @Observable final class Board {
        var isFull = false
        var isOtherFull = false
    }

    private final class Lists {
        let state = DragState<Int, String>()
        var groups = [("a", [1, 2, 3]), ("b", [11, 12]), ("c", [])].map { Group(id: $0.0, items: $0.1.map(PlainItem.init)) }
        var moves: [Move] = []
        /// Each question to the rule: the item and the move.
        var asked: [(item: Int, move: Move)] = []
        var rule: (Int, Move) -> Bool
        var told: [LazyReorderDragEvent] = []
        private var records: [RowRecord<Int, String>] = []

        /// - Parameters:
        ///   - rule: the rule. `nil`: the app gives none.
        ///   - refusing: the groups whose `acceptsDrop` says no.
        init(refusing: Set<String> = [], rule: ((Int, Move) -> Bool)? = { _, _ in true }) {
            self.rule = rule ?? { _, _ in true }
            state.containerBounds = CGRect(x: 0, y: 0, width: 340, height: 400)
            state.updateGroupOrder(groups.map(\.id))
            // Weak: what a drag puts off can run when the test is over.
            state.onDragChange = { [weak self] in self?.told.append($0.event) }
            for (number, group) in groups.enumerated() {
                update(group.id, isRefusing: refusing.contains(group.id))
                let list = CGRect(x: CGFloat(number) * 120, y: 0, width: 100, height: 400)
                for (index, item) in group.items.enumerated() {
                    let record = RowRecord<Int, String>()
                    records.append(record)
                    state.appeared(item.id, record)
                    state.placed(RowFrame(id: item.id, group: group.id, frame: CGRect(x: list.minX, y: CGFloat(index) * 40, width: 100, height: 40), viewport: list), record)
                }
                if group.items.isEmpty {
                    let record = EmptyGroupRecord<Int, String>()
                    state.appeared(group.id, record)
                    state.placed(EmptyGroupFrame(group: group.id, frame: CGRect(x: list.minX, y: 0, width: 100, height: 32), viewport: list), record)
                }
            }
            if rule != nil { giveRule() }
        }

        func giveRule() {
            state.updateAllowsMove { [weak self] held, move in
                guard let self else { return true }
                let item = (held as! PlainItem).id
                asked.append((item, move))
                return self.rule(item, move)
            }
        }

        func update(_ id: String, isRefusing: Bool = false) {
            guard let group = groups.first(where: { $0.id == id }) else { return }
            let acceptsDrop: ((PlainItem) -> Bool)? = isRefusing ? { _ in false } : nil
            state.updateItems(GroupItems(group.items).withAcceptsDrop(acceptsDrop), for: id)
        }

        /// Takes the item at `start`, with two movements: with the second one the row is dimmed and the line there.
        func hold(_ point: CGPoint, from start: CGPoint = CGPoint(x: 10, y: 10)) { for _ in 0..<2 { state.drag(from: start, to: point, takesPicture: true) } }
        func drop(_ point: CGPoint) { state.drop(at: point) { self.moves.append($0) } }
        var isShown: Bool { state.line != nil || state.highlight != nil }
        var isDragCleared: Bool { state.heldItemID == nil && !isShown && state.heldPicture == nil && records.allSatisfy { $0.isDimmed != true } }

        func move(_ item: Int, to group: String, before next: Int?) -> Move? {
            LazyReorderMove(itemID: item, toGroupID: group, beforeItemID: next, in: groups, items: \.items)
        }
    }

    /// After the second of its own group, in the middle of b, and in the empty group.
    @Test(arguments: [(CGPoint(x: 10, y: 70), "a", 3), (CGPoint(x: 150, y: 30), "b", 12), (CGPoint(x: 270, y: 10), "c", nil as Int?)])
    func theRuleIsGivenTheMoveThatADropMakes(point: CGPoint, group: String, next: Int?) throws {
        let lists = Lists()
        lists.hold(point)
        lists.drop(point)
        let asked = try #require(lists.asked.last)
        // The very value `move` gets, and the one an app makes without a drag, as for a menu.
        #expect(lists.moves == [asked.move] && asked.item == 1 && asked.move == lists.move(1, to: group, before: next))
    }

    enum Refusal: CaseIterable {
        case byItem, bySource, byGroup, byPlace

        fileprivate func rule(_ item: Int, _ move: Move) -> Bool {
            switch self {
            case .byItem: item != 1
            case .bySource: move.source.groupID != "b"
            case .byGroup: move.destination.groupID != "b"
            case .byPlace: move.destination.indexInGroup > 0
            }
        }

        /// Where an item is taken and held that is refused, and where one that is not.
        var places: (refused: (from: CGPoint, to: CGPoint), allowed: (from: CGPoint, to: CGPoint)) {
            let first = CGPoint(x: 10, y: 10), second = CGPoint(x: 10, y: 50), inB = CGPoint(x: 130, y: 10)
            return switch self {
            case .byItem: ((first, CGPoint(x: 150, y: 30)), (second, CGPoint(x: 150, y: 30)))
            case .bySource: ((inB, CGPoint(x: 10, y: 70)), (first, CGPoint(x: 10, y: 70)))
            case .byGroup: ((first, CGPoint(x: 150, y: 30)), (first, CGPoint(x: 270, y: 10)))
            case .byPlace: ((first, CGPoint(x: 150, y: 10)), (first, CGPoint(x: 150, y: 30)))
            }
        }
    }

    @Test(arguments: Refusal.allCases) func oneRuleRefusesByAllItIsTold(refusal: Refusal) {
        let lists = Lists(rule: refusal.rule), places = refusal.places
        lists.hold(places.refused.to, from: places.refused.from)
        #expect(lists.state.heldItemID != nil && !lists.isShown)
        lists.drop(places.refused.to)
        #expect(lists.moves.isEmpty && lists.isDragCleared)
        lists.hold(places.allowed.to, from: places.allowed.from)
        #expect(lists.isShown)
        lists.drop(places.allowed.to)
        #expect(lists.moves.count == 1)
    }

    @Test func nothingIsAskedWithinOnePlace() {
        let lists = Lists()
        // All over the lower half of the first row of b.
        for x in stride(from: 125.0, through: 215, by: 5) { for y in stride(from: 21.0, through: 39, by: 3) { lists.hold(CGPoint(x: x, y: y)) } }
        #expect(lists.asked.count == 1)
        // The upper half of the next row means the same move.
        for y in stride(from: 41.0, through: 59, by: 3) { lists.hold(CGPoint(x: 150, y: y)) }
        #expect(lists.asked.count == 1)
        lists.hold(CGPoint(x: 150, y: 75))
        #expect(lists.asked.count == 2)
        // Only the last answer is kept.
        lists.hold(CGPoint(x: 150, y: 30))
        #expect(lists.asked.count == 3)
        lists.drop(CGPoint(x: -1, y: -1))
    }

    /// Its own row and the halves beside it, with a rule that refuses all there is to ask.
    @Test(arguments: [5.0, 35, 45]) func itsOwnPlaceIsNotAskedAbout(y: CGFloat) {
        let lists = Lists(rule: { _, _ in false })
        lists.hold(CGPoint(x: 10, y: y))
        #expect(lists.state.line != nil)
        lists.drop(CGPoint(x: 10, y: y))
        #expect(lists.asked.isEmpty && lists.moves.isEmpty && lists.isDragCleared)
    }

    @Test func itsOwnGroupIsAskedAboutToo() {
        let lists = Lists(rule: { _, _ in false }), without = Lists(rule: nil)
        for one in [lists, without] { one.hold(CGPoint(x: 10, y: 70)) }
        #expect(lists.state.line == nil && lists.asked.count == 1 && without.state.line != nil)
        for one in [lists, without] { one.drop(CGPoint(x: 10, y: 70)) }
        #expect(lists.moves.isEmpty && without.moves == [without.move(1, to: "a", before: 3)!])
    }

    @Test func aRefusedPlaceHasNoLineAndNoMove() {
        let lists = Lists(rule: { _, move in move.destination.groupID == "b" && move.destination.nextItemID != 12 })
        lists.hold(CGPoint(x: 150, y: 10))
        #expect(lists.state.line != nil)
        // The place beside does not take it instead.
        lists.hold(CGPoint(x: 150, y: 30))
        #expect(!lists.isShown)
        // Nor has the empty group its background.
        lists.hold(CGPoint(x: 270, y: 10))
        #expect(!lists.isShown)
        lists.hold(CGPoint(x: 150, y: 30))
        lists.drop(CGPoint(x: 150, y: 30))
        #expect(lists.moves.isEmpty && lists.isDragCleared)
    }

    @Test func everythingRefusedEndsClean() {
        let lists = Lists(rule: { _, _ in false })
        lists.hold(CGPoint(x: 10, y: 70))
        for point in [CGPoint(x: 10, y: 110), CGPoint(x: 150, y: 10), CGPoint(x: 150, y: 75), CGPoint(x: 270, y: 10)] {
            lists.hold(point)
            #expect(lists.state.heldItemID == 1 && !lists.isShown, "at \(point)")
        }
        lists.drop(CGPoint(x: 270, y: 10))
        #expect(lists.moves.isEmpty && lists.isDragCleared && lists.told.last == .droppedWithoutMove)
    }

    enum Change: CaseIterable { case groupEvaluated, newClosure, observableData }

    /// The pointer stands still while the column it is over fills up, and empties again.
    @Test(arguments: Change.allCases) func anAnswerThatChangesIsSeenAtOnce(change: Change) async throws {
        let board = Board()
        var isFull = false
        let lists = Lists(rule: { _, _ in change == .observableData ? !board.isFull : !isFull })
        lists.hold(CGPoint(x: 150, y: 30))
        #expect(lists.state.line != nil)
        for isFullNow in [true, false] {
            switch change {
            case .groupEvaluated:
                isFull = isFullNow
                lists.update("b")
            case .newClosure:
                lists.rule = { _, _ in !isFullNow }
                lists.giveRule()
            case .observableData: board.isFull = isFullNow
            }
            try await sleepUntil("the line follows the answer", snapshot: { lists.state.line }, condition: { (lists.state.line == nil) == isFullNow })
        }
        #expect(lists.asked.count == 3)
        lists.drop(CGPoint(x: 150, y: 30))
    }

    @Test func theRuleIsGivenThePlaceAsTheDataAreNow() async throws {
        let lists = Lists()
        lists.hold(CGPoint(x: 150, y: 30))
        #expect(lists.asked.last?.move.source.indexInGroup == 0)
        lists.groups[0].items.insert(PlainItem(id: 4), at: 0)
        lists.update("a")
        try await sleepUntil("it is asked again", snapshot: { lists.asked.count }, condition: { lists.asked.count == 2 })
        #expect(lists.asked.last?.move.source.indexInGroup == 1 && lists.asked.last?.move.source.previousItemID == 4)
        lists.drop(CGPoint(x: -1, y: -1))
    }

    /// Each watch of a question before ends with the next one, so that they never add up over a drag.
    @Test func onlyTheLastQuestionIsWatched() async throws {
        let board = Board()
        // Over b it reads one thing, in the empty group another.
        let lists = Lists(rule: { _, move in move.destination.groupID == "b" ? !board.isFull : !board.isOtherFull })
        lists.hold(CGPoint(x: 150, y: 30))
        lists.hold(CGPoint(x: 270, y: 10))
        #expect(lists.asked.count == 2 && lists.state.openWatchCount.withLock { $0 } == 1)
        board.isOtherFull = true
        try await sleepUntil("what the last question read is seen", snapshot: { lists.asked.count }, condition: { lists.asked.count == 3 })
        #expect(lists.state.highlight == nil && lists.state.openWatchCount.withLock { $0 } == 1)
        lists.drop(CGPoint(x: -1, y: -1))
        #expect(lists.state.openWatchCount.withLock { $0 } == 0)
    }

    /// Data that tell nobody: the answer on screen is the old one, the release asks again.
    @Test(arguments: [true, false]) func theReleaseAsksOnceMore(isAllowedAtRelease: Bool) {
        var isAllowed = !isAllowedAtRelease
        let lists = Lists(rule: { _, _ in isAllowed })
        lists.hold(CGPoint(x: 150, y: 30))
        #expect((lists.state.line != nil) == !isAllowedAtRelease && lists.asked.count == 1)
        isAllowed = isAllowedAtRelease
        lists.drop(CGPoint(x: 150, y: 30))
        #expect(lists.asked.count == 2 && lists.moves.count == (isAllowedAtRelease ? 1 : 0) && lists.isDragCleared)
    }

    @Test(arguments: [true, false], [true, false]) func aGroupAndTheRuleBothHaveToSayYes(doesGroupAccept: Bool, doesRuleAllow: Bool) {
        let lists = Lists(refusing: doesGroupAccept ? [] : ["b"], rule: { _, _ in doesRuleAllow })
        lists.hold(CGPoint(x: 150, y: 30))
        #expect(lists.isShown == (doesGroupAccept && doesRuleAllow))
        // A group that refuses saves the question.
        #expect(lists.asked.count == (doesGroupAccept ? 1 : 0))
        lists.drop(CGPoint(x: 150, y: 30))
        #expect(lists.moves.count == (doesGroupAccept && doesRuleAllow ? 1 : 0) && lists.isDragCleared)
    }

    @Test func anItemOfAnotherTypeIsRefused() throws {
        var asked = 0
        let container = ReorderContainer<PlainItem, String, EmptyView>(groupIDs: ["a"], showsDropPulse: false, move: { _ in }, allowsMove: { _, _ in asked += 1; return true }, preview: nil)
        let wrapped = try #require(container.allowsMove), move = try #require(Lists(rule: nil).move(1, to: "b", before: nil))
        #expect(wrapped(PlainItem(id: 1), move) && asked == 1)
        #expect(!wrapped("other", move) && asked == 1 && ItemTypeMismatch.allowsMoveWarningCount == 1)
    }
}
