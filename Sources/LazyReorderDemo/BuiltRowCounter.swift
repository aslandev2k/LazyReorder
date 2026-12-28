import QuartzCore

/// Counts the rows of the lists, so that "lazy" is a number.
///
/// There are two counts: SwiftUI takes a row out of the list when it is scrolled away, but may keep
/// its state long after.
final class BuiltRowCounter {
    struct Count: Equatable {
        fileprivate(set) var now = 0
        fileprivate(set) var highest = 0

        fileprivate mutating func add(_ change: Int) {
            now += change
            highest = max(highest, now)
        }
    }

    /// Rows that are in the list now.
    private(set) var inList = Count()
    /// How many of these rows show each item, if the rows said it: two for a moment while a list is built anew.
    private(set) var itemsInList: [Int: Int] = [:]
    /// Rows that were built and still take memory.
    private(set) var inMemory = Count()
    /// When the content of a row was asked for, in seconds of the media clock. Only noted while recording.
    private(set) var evaluations: [Double] = []
    var isRecording = false { didSet { evaluations = [] } }

    /// Starts the highest counts again from now, and forgets what was evaluated before a time.
    func clear(before time: Double) {
        inList.highest = inList.now
        inMemory.highest = inMemory.now
        evaluations.removeAll { $0 < time }
    }

    /// Held in the state of one row: it goes away with the row.
    final class Token {
        private var counter: BuiltRowCounter?
        /// SwiftUI does not always tell both when a whole list is taken away, so a row is only counted out if it was counted in.
        private var isInList = false
        private var item: Int?

        /// Call it from the row's `body`: a row that is built has been asked for its content.
        func noteEvaluated(in items: BuiltRowCounter, item: Int? = nil) {
            if items.isRecording { items.evaluations.append(CACurrentMediaTime()) }
            guard counter == nil else { return }
            (counter, self.item) = (items, item)
            items.inMemory.add(1)
        }

        func noteAppeared() { count(inList: true) }
        func noteDisappeared() { count(inList: false) }

        private func count(inList: Bool) {
            guard let counter, inList != isInList else { return }
            isInList = inList
            counter.inList.add(inList ? 1 : -1)
            guard let item else { return }
            let rows = counter.itemsInList[item, default: 0] + (inList ? 1 : -1)
            counter.itemsInList[item] = rows == 0 ? nil : rows
        }

        isolated deinit {
            noteDisappeared()
            counter?.inMemory.add(-1)
        }
    }
}
