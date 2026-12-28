import SwiftUI

/// Counts the rows of the queue that are built, so that "lazy" is a number one can read. It is not observed: a row that
/// comes in changes no view.
final class SupportBuiltRowCounter {
    private(set) var rowCount = 0

    /// Held in the state of one row, so that it is counted out also when SwiftUI drops the row with no word.
    final class Presence {
        private var counter: SupportBuiltRowCounter?

        func noteAppeared(in counter: SupportBuiltRowCounter) {
            guard self.counter == nil else { return }
            self.counter = counter
            counter.rowCount += 1
        }

        func noteDisappeared() {
            counter?.rowCount -= 1
            counter = nil
        }

        isolated deinit { noteDisappeared() }
    }
}

/// Looks at the counter twice a second and is the only view that changes with it.
struct SupportBuiltRowsText: View {
    let counter: SupportBuiltRowCounter
    let totalCount: Int
    @State private var rowCount: Int?

    var body: some View {
        Text("\(SupportWords.number(rowCount ?? counter.rowCount)) of \(SupportWords.number(totalCount)) rows are built right now. The others are made as you scroll to them.")
            .task {
                while !Task.isCancelled {
                    if rowCount != counter.rowCount { rowCount = counter.rowCount }
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
    }
}
