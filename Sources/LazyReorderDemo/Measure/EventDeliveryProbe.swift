import AppKit
import SwiftUI

/// What one try to drag with events sent to the app alone has shown.
nonisolated enum EventDeliveryResult: String, Equatable, Sendable {
    case works = "works: it went where the events said"
    case pointerDecides = "the drag ran, but it went where the real pointer was"
    case elsewhere = "the drag ran, but it went somewhere else"
    case nothing = "no drag"

    /// - Parameters:
    ///   - landed: where the item is now. None when no move ran.
    ///   - underPointer: the place under the real pointer when the button went up.
    static func ofListDrag(landed: Int?, wanted: Int, underPointer: Int?) -> EventDeliveryResult {
        guard let landed else { return .nothing }
        if landed == wanted { return .works }
        // A gap has a place on either side.
        if let underPointer, abs(landed - underPointer) <= 1 { return .pointerDecides }
        return .elsewhere
    }

    static func ofOwnDrag(translation: CGSize?, wanted: CGSize) -> EventDeliveryResult {
        guard let translation else { return .nothing }
        return abs(translation.width - wanted.width) <= 2 && abs(translation.height - wanted.height) <= 2 ? .works : .elsewhere
    }
}

/// Finds out whether mouse events sent to this app alone can drive a drag while the real pointer
/// stays where it is: once for a drag of the app's own, once for the system's list.
///
/// The window is put under the real pointer, with the pointer away from where the item shall go.
/// So it shows which of the two decides, and a drop can never land in another app.
struct EventDeliveryProbe {
    /// Where the window is put under the real pointer, and between which places the item goes.
    nonisolated struct Layout: Equatable, Sendable {
        /// The row that is put under the pointer.
        let pointerRow: Int
        let item: Int
        let wanted: Int
        /// Whether the list is left of the pad for the app's own drag.
        let isListLeft: Bool

        /// The window hangs down from a pointer in the upper half of the screen and stands up from
        /// one in the lower half, so that it always fits.
        /// - Parameter pointer: from the lower left corner of the screen.
        init(pointer: CGPoint, screen: CGRect) {
            let isHigh = pointer.y > screen.midY
            pointerRow = isHigh ? 1 : 9
            item = isHigh ? 8 : 2
            wanted = 5
            isListLeft = pointer.x < screen.midX
        }

        /// Whether a drop at the pointer can be told from one where the events say.
        func canTellApart(underPointer: Int?) -> Bool {
            underPointer.map { abs($0 - item) >= 2 && abs($0 - wanted) >= 2 } ?? false
        }
    }

    private final class Log {
        var releasedTranslation: CGSize?
        var changes = 0
    }

    private enum Target: String, CaseIterable { case gesture = "own drag", list = "system list" }

    private let size = CGSize(width: 560, height: 480)
    private let tries = 2
    private let rowHeight = DemoHeights.same.height(of: 0)

    func run() async throws {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) else { throw RunFailure("the pointer is on no screen") }
        let layout = Layout(pointer: pointer, screen: screen.visibleFrame)
        let lists = DemoLists(firstList: DemoGroup.sample(items: 11, groups: 1, heights: .same), secondList: [])
        let model = DemoModel(lists: lists, provider: ReorderProvider.possible.contains(.system) ? .system : .none, markedItem: layout.item)
        model.showsScrollers = false
        let log = Log()
        let (window, view) = try RunApp.openWindow(
            content(model, log, layout), size: size,
            holding: pointer, at: CGPoint(x: listX(layout), y: middle(layout.pointerRow))
        )
        try await RunApp.wait("the window is seen (is the screen locked?)", limit: 3) { window.occlusionState.contains(.visible) }
        // The first picture has to be there before there is anything to press.
        try await RunApp.wait("the rows are built", limit: 3) { model.built.inList.now >= 10 }
        let before = SimulatedMouse.pointer

        // The least that works is enough: the keyboard is taken, and the system asked to send events,
        // only for what does not work without.
        var open = Target.allCases.filter { $0 == .gesture || model.provider == .system }
        open = try await tryTargets(open, .queue, "another app in front", layout, model, log, view)
        if !open.isEmpty {
            try await RunApp.takeKeyboard(window)
            open = try await tryTargets(open, .queue, "this app in front", layout, model, log, view)
        }
        if !open.isEmpty {
            print("may send events to processes: \(CGPreflightPostEventAccess())")
            _ = try await tryTargets(open, .process, "this app in front", layout, model, log, view)
        }
        let after = SimulatedMouse.pointer
        print("the real pointer moved by \(Int(hypot(after.x - before.x, after.y - before.y))) points in all")
    }

    /// - Returns: those that did not work every time.
    private func tryTargets(_ targets: [Target], _ route: MouseEventRoute, _ state: String, _ layout: Layout, _ model: DemoModel, _ log: Log, _ view: NSView) async throws -> [Target] {
        let mouse = SimulatedMouse(route: route, view: view, model: model)
        var failed: [Target] = []
        for target in targets {
            for number in 1...tries {
                try mouse.checkPointer()
                log.releasedTranslation = nil
                log.changes = 0
                model.movesSinceReset = []
                model.clearPhases()
                let result: EventDeliveryResult
                do {
                    result = target == .gesture ? try await dragPad(mouse, log, layout) : try await dragRow(mouse, model, layout)
                } catch {
                    await mouse.abort()
                    throw error
                }
                print("\(target.rawValue), \(route.rawValue), \(state), try \(number): \(result.rawValue) | changes \(log.changes), phases \(model.phases.isEmpty ? "none" : model.phases.joined(separator: " > "))")
                if result != .works, failed.last != target { failed.append(target) }
                try await Task.sleep(for: .milliseconds(400))
            }
        }
        return failed
    }

    private func dragPad(_ mouse: SimulatedMouse, _ log: Log, _ layout: Layout) async throws -> EventDeliveryResult {
        let start = CGPoint(x: size.width - listX(layout), y: 120), translation = CGSize(width: 30, height: 200)
        let end = CGPoint(x: start.x + translation.width, y: start.y + translation.height)
        try await mouse.pressAndDrag(from: start, to: end)
        _ = try await mouse.release(at: end)
        try? await RunApp.wait("the drag ends", limit: 1) { log.releasedTranslation != nil }
        return .ofOwnDrag(translation: log.releasedTranslation, wanted: translation)
    }

    private func dragRow(_ mouse: SimulatedMouse, _ model: DemoModel, _ layout: Layout) async throws -> EventDeliveryResult {
        func underPointer() -> Int? {
            mouse.pointerInView.map { Int((($0.y - DemoGroup.headingHeight) / rowHeight).rounded(.down)) }
        }
        guard layout.canTellApart(underPointer: underPointer()) else { throw RunFailure("the real pointer is too near to where the item goes, so the result would say nothing") }
        guard let from = model.lists.place(of: layout.item)?.index else { throw RunFailure("the item is gone") }
        // Back and forth between two places, both away from the pointer.
        let to = from == layout.wanted ? layout.item : layout.wanted, x = listX(layout)
        try await mouse.pressAndDrag(from: CGPoint(x: x, y: middle(from)), to: CGPoint(x: x, y: middle(to)))
        // Time for the others to make room.
        try await Task.sleep(for: .milliseconds(300))
        let under = underPointer()
        if try await mouse.release(at: CGPoint(x: x, y: middle(to))) || !layout.canTellApart(underPointer: under) { throw RunFailure("the pointer was moved by hand during a try, so the result says nothing") }
        try? await RunApp.wait("the move runs and the drag ends", limit: 1.5) { !model.movesSinceReset.isEmpty && !model.isHeld }
        if model.isHeld { throw RunFailure("the system still holds the item after the button went up (phases \(model.phases.joined(separator: " > ")))") }
        return .ofListDrag(landed: model.movesSinceReset.isEmpty ? nil : model.lists.place(of: layout.item)?.index, wanted: to, underPointer: under)
    }

    /// The middle of the list, from the left. The pad's is as far from the right.
    private func listX(_ layout: Layout) -> CGFloat { size.width * (layout.isListLeft ? 0.25 : 0.75) }

    private func middle(_ index: Int) -> CGFloat { DemoGroup.headingHeight + (CGFloat(index) + 0.5) * rowHeight }

    private func content(_ model: DemoModel, _ log: Log, _ layout: Layout) -> some View {
        HStack(spacing: 0) {
            if !layout.isListLeft { pad(log) }
            DemoListView(model: model, groups: model.firstList)
                .modifier(SystemReorder(model: model))
                .frame(width: size.width / 2)
            if layout.isListLeft { pad(log) }
        }
    }

    private func pad(_ log: Log) -> some View {
        Color.teal
            .overlay { Text("Own drag") }
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { _ in log.changes += 1 }
                    .onEnded { log.releasedTranslation = $0.translation }
            )
    }
}
