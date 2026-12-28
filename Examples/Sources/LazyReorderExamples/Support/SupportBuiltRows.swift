import SwiftUI

/// Counts the rows of the queue that are built, so that "lazy" is a number one can read. It is not observed: a row that
/// comes in changes no view.
final class SupportBuiltRowCounter {
    private(set) var rowCount = 0
    private var isRequestHeld = false
    private var dragEndedAt = Date.distantPast

    /// While a request is held and until its drop has landed, the count that is shown stays as it is.
    var isShownCountPaused: Bool { isRequestHeld || Date.now.timeIntervalSince(dragEndedAt) < 0.5 }

    func noteDrag(isInProgress: Bool) {
        isRequestHeld = isInProgress
        if !isInProgress { dragEndedAt = .now }
    }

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
    @State private var rowCount = 0

    var body: some View {
        let words = "of \(totalCount.formatted(.number.locale(Locale(identifier: "en_US")))) rows built"
        HStack(spacing: 6) {
            SupportFlapCount(text: "\(rowCount)", cellCount: 3, size: .row, delay: 0)
            Text(words)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(rowCount) \(words)")
        .help("The queue is lazy: only the rows you see are there, and a few beside them. Make the window higher, and more are built.")
        .task {
            while !Task.isCancelled {
                if !counter.isShownCountPaused, rowCount != counter.rowCount { rowCount = counter.rowCount }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
}
