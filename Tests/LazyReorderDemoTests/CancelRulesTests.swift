import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

let didNotLand = RunFailure("the next drag did not land")
let noKeyboard = "macOS did not give the keyboard back, so it is not known whether the next drag lands"

/// What `--check cancel` says when the next drag has not landed after the app lost the keyboard.
struct CancelRulesTests {
    @Test func aDragThatHasTheKeyboardAndDoesNotLandIsAFailedDrag() {
        #expect(CheckRun.failureOfNextDrag(hasLanded: false, hadKeyboard: true, appsInFront: []) == didNotLand)
        #expect(CheckRun.failureOfNextDrag(hasLanded: true, hadKeyboard: true, appsInFront: []) == nil)
        #expect(CheckRun.failureOfNextDrag(hasLanded: true, hadKeyboard: false, appsInFront: ["Mail"]) == nil)
    }

    @Test func withoutTheKeyboardNothingIsKnownOfTheDrag() {
        #expect(CheckRun.failureOfNextDrag(hasLanded: false, hadKeyboard: false, appsInFront: []) == RunFailure(noKeyboard))
        #expect(CheckRun.failureOfNextDrag(hasLanded: false, hadKeyboard: false, appsInFront: ["Mail"]) == RunFailure("\(noKeyboard). In front was: Mail"))
        // Another app came to the front, though the demo seems to have the keyboard.
        #expect(CheckRun.failureOfNextDrag(hasLanded: false, hadKeyboard: true, appsInFront: ["Mail", "Notes"]) == RunFailure("\(noKeyboard). In front was: Mail, Notes"))
    }

    @Test func aWaitForTheKeyboardThatEndsInVainIsToldAfterThat() {
        let timeout = RunFailure("waited 20.0 s for this: the window is active (is the screen locked?)")
        #expect(CheckRun.keyboardNotReturnedFailure(appsInFront: [], timeout: timeout) == RunFailure("\(noKeyboard). \(timeout.message)"))
        #expect(CheckRun.keyboardNotReturnedFailure(appsInFront: ["Mail"], timeout: timeout) == RunFailure("\(noKeyboard). In front was: Mail. \(timeout.message)"))
    }

    /// Beside the screen the system is not asked: the test says it.
    @Test func anAppThatCameInFrontSinceIsKept() {
        let run = CheckRun(isOffScreen: true)
        // One that was, and is no more.
        run.cameToFront("Notes")
        run.cameToFront(nil)
        run.watchKeyboard()
        #expect(run.appsInFront.isEmpty)
        // One that is for a moment, with a check after it.
        run.cameToFront("Mail")
        run.cameToFront(nil)
        run.check("one", true, seen: "1", wanted: "1")
        #expect(run.appsInFront == ["Mail"])
        // One that still is when the watch starts.
        run.cameToFront("Notes")
        run.watchKeyboard()
        #expect(run.appsInFront == ["Notes"])
    }
}
