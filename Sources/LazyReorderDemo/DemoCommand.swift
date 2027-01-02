import SwiftUI

/// How the mouse events of a run reach the app.
nonisolated enum MouseEventRoute: String, CaseIterable, Codable, Sendable {
    /// Put into the app's own queue of events. The real pointer stays where it is.
    case queue
    /// Sent by the system to this process only. The real pointer stays where it is.
    case process
    /// As `queue`, and the real pointer is moved along.
    case pointer
}

/// Checks that a run makes by itself with real mouse events, by the name they are asked for.
nonisolated enum CheckName: String, CaseIterable, Sendable {
    /// Scrolling at the edges and with the wheel while an item is held.
    case edges
    /// Items that go to other groups, empty ones among them.
    case groups
    /// Items that go to another list, an empty one and one that refuses among them.
    case lists
    /// Clicks, a button, a text field, the menu and hover in rows that can be dragged.
    case controls
    /// What ends a drag without a move: Esc, the keyboard going elsewhere, a drop outside or on its own place.
    case cancel
    /// Locked items, a handle, and dragging turned off.
    case locks
    /// Heights that change, with nothing held and while an item is held.
    case heights
    /// Horizontal lists: the edges, groups, two lists, what cancels a drag and the wheel.
    case horizontal

    /// Seconds after which the run is stopped.
    var timeLimit: Double {
        switch self {
        case .edges: 90
        case .groups: 90
        case .lists: 60
        case .controls: 60
        case .cancel: 60
        case .locks: 60
        case .heights: 60
        case .horizontal: 90
        }
    }
}

/// What the views of the app do in a run with `--scroll --readers`.
nonisolated enum ReaderRunName: String, CaseIterable, Sendable {
    /// Every row, the group and the heading read all values and change a color.
    case light
    /// The reaction of a row takes 30 ms.
    case slow
}

/// What the demo is asked to do on the command line.
nonisolated enum DemoCommand: Equatable, Sendable {
    struct Measure: Equatable, Sendable {
        var provider = ReorderProvider.system
        var drops = 20
        /// The library's own drag needs the app's events only. The system's lands at the real pointer.
        var mouse = MouseEventRoute.pointer
        var heights = DemoHeights.same
        var outputPath: String?
        /// Also records the whole screen, to tell where a late change of the picture comes from.
        var recordsWholeScreen = false
        /// `--measure closing`: drops and cancels that close a group of 500 above the item, which the held item had opened.
        var closesOpenedGroup = false
        /// `--picture decorated`: the library's picture has a shadow, a scale and an opacity of the app's around it.
        var hasDecoratedPicture = false
        /// `--rows handle`: each row has a handle, and is dragged by it.
        var hasHandles = false
        /// `--lists across`: each drop goes to the other list, there and back in turns.
        var goesToOtherList = false
        /// `--list-axis horizontal`: the lists are rows of cards, each as wide as its height says.
        var listAxis = Axis.vertical
    }

    case window
    case help
    case probe
    case measure(Measure)
    case check(CheckName)
    /// One drag with the library, the first of this process.
    case firstPress(DemoHeights)
    /// What scrolling a long list costs, and a drop far away, with so many drops. With `readers`: a run of its own with
    /// views of the app that react, and no drops far away.
    case scroll(drops: Int, readers: ReaderRunName? = nil)

    struct UsageError: Error, Equatable { let message: String }

    static let helpText = """
        LazyReorderDemo                 opens the window, to drag by hand
        LazyReorderDemo --probe         finds out whether mouse events sent to the app alone drive a drag
        LazyReorderDemo --measure WAY   drags by itself and prints how smooth it was; WAY: system, library
                                        ends with code 2 when a limit is missed or not proven, 1 when it could not run
        LazyReorderDemo --measure closing
                                        as above with the library, for drops and cancels that close a group of 500 above the
                                        item, which the held item had opened
            --drops N                   how many drops, 20 if not given; for library as many
                                        again with the pulse turned off
            --mouse pointer|queue|process
                                        pointer moves the real pointer, the others leave it;
                                        if not given: pointer for system, queue for library
            --heights same|mixed        plain rows (as given), or rows of very different heights
            --file PATH                 writes every frame, turn and move as JSON
            --whole-screen              for library only: records the whole screen beside the demo's own windows,
                                        and says where a late change of the picture came from
                                        after a drop without the pulse
            --picture decorated         for library only: with a shadow, a scale and an opacity around the picture
            --rows handle               for library only: each row has a handle, and is dragged by it
            --lists across              for library only: each drop goes to the other list, there and back in turns
            --list-axis horizontal      for library only: 10,000 cards in a horizontal list, plain ones
        LazyReorderDemo --check NAME    drags by itself and says of each thing if it is right; NAME: \(CheckName.allCases.map(\.rawValue).joined(separator: ", "))
        LazyReorderDemo --first-press   drags once with the library, the first time in this process, and prints one
                                        line that starts with "first-press"; start it 20 times for 20 of them
            --heights same|mixed        as above
        LazyReorderDemo --scroll        scrolls 10,000 items with and without the library and with an item held, drops
                                        items near, after a jump, and once after scrolling through the rows, and
                                        prints the work of each; no limit is judged
            --drops N                   how many drops near and after a jump, 20 if not given
            --readers light|slow        in place of all that, rows, a group and a heading that react to the drag. light:
                                        an item held at the edge at full speed, without and with them, and drops after;
                                        ends with code 2 when 4.1, 4.2 or 4.3 is missed with them. slow: the reaction of a row takes 30 ms; ends with
                                        code 1 when a drop or what a row is told is wrong
        """

    /// - Parameter arguments: without the name of the program.
    static func parse(_ arguments: [String]) throws(UsageError) -> DemoCommand {
        var rest = arguments[...]
        guard let first = rest.popFirst() else { return .window }
        switch first {
        case "--help", "-h": return .help
        case "--probe":
            guard rest.isEmpty else { throw UsageError(message: "--probe takes nothing more") }
            return .probe
        case "--measure":
            var measure = Measure()
            if rest.first == "closing" {
                rest.removeFirst()
                (measure.provider, measure.closesOpenedGroup) = (.library, true)
            } else {
                measure.provider = try value(first, &rest, ReorderProvider.init)
            }
            guard measure.provider != .none else { throw UsageError(message: "--measure needs a way to drag") }
            if measure.provider == .library { measure.mouse = .queue }
            while let name = rest.popFirst() {
                switch name {
                case "--drops": measure.drops = try value(name, &rest, drops)
                case "--mouse": measure.mouse = try value(name, &rest, MouseEventRoute.init)
                case "--heights": measure.heights = try value(name, &rest, DemoHeights.init)
                case "--file": measure.outputPath = try value(name, &rest) { $0 }
                case "--whole-screen": measure.recordsWholeScreen = true
                case "--picture": measure.hasDecoratedPicture = try value(name, &rest) { $0 == "decorated" ? true : nil }
                case "--rows": measure.hasHandles = try value(name, &rest) { $0 == "handle" ? true : nil }
                case "--lists": measure.goesToOtherList = try value(name, &rest) { $0 == "across" ? true : nil }
                case "--list-axis": measure.listAxis = try value(name, &rest) { $0 == "horizontal" ? Axis.horizontal : nil }
                default: throw UsageError(message: "unknown: \(name)")
                }
            }
            // The system draws its drag in another app's window: with it the two pictures always differ.
            guard !measure.recordsWholeScreen || measure.provider == .library else { throw UsageError(message: "--whole-screen is for library only") }
            guard !measure.hasDecoratedPicture || measure.provider == .library && !measure.closesOpenedGroup else { throw UsageError(message: "--picture is for --measure library only") }
            guard !measure.hasHandles && !measure.goesToOtherList || measure.provider == .library && !measure.closesOpenedGroup else { throw UsageError(message: "--rows and --lists are for --measure library only") }
            // Handles and drops to the other list are planned for rows.
            guard measure.listAxis == .vertical || measure.provider == .library && !measure.closesOpenedGroup && !measure.hasHandles && !measure.goesToOtherList else {
                throw UsageError(message: "--list-axis is for --measure library only, with plain rows and one list")
            }
            // Each run is for one of them: with both, nobody could tell which one a number comes from.
            guard !measure.hasHandles || !measure.goesToOtherList else { throw UsageError(message: "--rows and --lists are measured one at a time") }
            return .measure(measure)
        case "--check":
            let name = try value(first, &rest, CheckName.init)
            guard rest.isEmpty else { throw UsageError(message: "--check takes one name") }
            return .check(name)
        case "--first-press":
            var heights = DemoHeights.same
            while let name = rest.popFirst() {
                guard name == "--heights" else { throw UsageError(message: "unknown: \(name)") }
                heights = try value(name, &rest, DemoHeights.init)
            }
            return .firstPress(heights)
        case "--scroll":
            var count: Int?, readers: ReaderRunName?
            while let name = rest.popFirst() {
                switch name {
                case "--drops": count = try value(name, &rest, drops)
                case "--readers": readers = try value(name, &rest, ReaderRunName.init)
                default: throw UsageError(message: "unknown: \(name)")
                }
            }
            guard count == nil || readers == nil else { throw UsageError(message: "--readers takes no --drops") }
            return .scroll(drops: count ?? 20, readers: readers)
        default: throw UsageError(message: "unknown: \(first)")
        }
    }

    private static func drops(_ text: String) -> Int? { Int(text).flatMap { (1...100).contains($0) ? $0 : nil } }

    private static func value<Value>(_ name: String, _ rest: inout ArraySlice<String>, _ read: (String) -> Value?) throws(UsageError) -> Value {
        guard let text = rest.popFirst() else { throw UsageError(message: "\(name) needs a value") }
        guard let value = read(text) else { throw UsageError(message: "\(name) does not know \(text)") }
        return value
    }
}
