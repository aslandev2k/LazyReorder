import Testing

/// The keyboard focus, for one test at a time.
///
/// While the app is not in front SwiftUI has one focus for all of its windows: a text field that gets it takes it from
/// the one in another window, also with nothing of the library there (macOS 27.3). Suites run side by side, so a test
/// that gives way would lose it to another one.
///
/// It holds within one process only. The checks of the demo take the focus too, so its tests and those of the library
/// are run as two processes: `--filter '^LazyReorderTests\.'` and `--filter '^LazyReorderDemoTests\.'`.
final class FocusTurn {
    private static var isTaken = false

    static func take() async throws -> FocusTurn {
        // Far longer than any test holds it, so only one that never gives it back ends this.
        let end = ContinuousClock.now + .seconds(600)
        while isTaken {
            try #require(ContinuousClock.now < end, "the keyboard focus was not given back in 10 minutes: a test still holds it")
            try await Task.sleep(for: .milliseconds(5))
        }
        isTaken = true
        return FocusTurn()
    }

    func done() { Self.isTaken = false }
}
