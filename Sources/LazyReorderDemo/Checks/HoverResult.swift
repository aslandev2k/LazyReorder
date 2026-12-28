import Foundation

/// What a wait for a hover says about a list.
///
/// While someone types, macOS hides the pointer until the mouse moves, and SwiftUI tells of no hover in that time.
nonisolated enum HoverResult: Equatable {
    case told
    case notTold
    /// Not told while the pointer is hidden: nothing is known about the list.
    case notChecked

    static let whyNotChecked = "the pointer is hidden, and SwiftUI tells of no hover then"

    /// - Parameters:
    ///   - isTold: after the wait for it, however long that took.
    ///   - isPointerHidden: at that moment.
    static func of(isTold: Bool, isPointerHidden: Bool) -> Self {
        isTold ? .told : isPointerHidden ? .notChecked : .notTold
    }

    /// Whether macOS hides the pointer now. The call that says so is no longer given to Swift, so it is looked up by
    /// its name. Not found: `false`, and a hover that is not told fails.
    static func isPointerHidden() -> Bool {
        typealias IsVisible = @convention(c) () -> boolean_t
        guard let found = dlsym(dlopen(nil, RTLD_NOW), "CGCursorIsVisible") else { return false }
        return unsafeBitCast(found, to: IsVisible.self)() == 0
    }
}
