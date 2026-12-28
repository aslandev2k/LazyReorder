import AppKit
import SwiftUI
import Testing
@testable import LazyReorderDemo

extension MainThreadTests {
    @Suite struct MovesWithoutLibraryTests {
        /// To put the library back builds the lists again. That must be over before the next press, or it counts as its work.
        @Test func theLibraryIsBackAndStillBeforeTheNextPress() async throws {
            let model = DemoModel(provider: .library, markedItem: 5), run = MeasureRun(.init(provider: .library, mouse: .queue))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 760, height: 640), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let view = NSHostingView(rootView: DemoListsView(model: model))
            view.sizingOptions = []
            window.contentView = view
            defer { window.close() }
            // Nothing is recorded, so the picture stands still by itself and only the waits count.
            let recorder = run.recorder(for: model)
            recorder.mainThreadWatch.start(on: try #require(NSScreen.screens.first))
            defer { recorder.mainThreadWatch.stop() }

            let start = CACurrentMediaTime()
            let moves = try await run.measureMovesWithoutLibrary(1...1, model: model, recorder: recorder)
            #expect(model.provider == .library && moves.workMs.count == 1 && moves.libraryRestoreWorkMs > 0)
            // 0.15 s of rest, two waits of 0.03 s and 0.5 s for the move, then 0.35 s after the library is back.
            #expect(CACurrentMediaTime() - start >= 1.06)
            // What was noted as the work of putting it back is all there was: nothing of it is left for a press now.
            let from = CACurrentMediaTime()
            recorder.markPress()
            // Nothing tells that no work is left: this is the time in which it would show.
            try await Task.sleep(for: .milliseconds(100))
            #expect(Turn.mostWorkSeconds(in: recorder.mainThreadWatch.turns, from: from, to: CACurrentMediaTime()) * 1000 < moves.libraryRestoreWorkMs)
        }
    }
}
