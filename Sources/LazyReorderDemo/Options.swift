/// How the mouse events of a run reach the app.
nonisolated enum MouseWay: String, CaseIterable, Codable, Sendable {
    /// Put into the app's own queue of events. The real pointer stays where it is.
    case queue
    /// Sent by the system to this process only. The real pointer stays where it is.
    case process
    /// As `queue`, and the real pointer is moved along.
    case pointer
}

/// What the demo is asked to do on the command line.
nonisolated enum Options: Equatable, Sendable {
    struct Measure: Equatable, Sendable {
        var way = DragWay.system
        var drops = 20
        /// The library's own drag needs the app's events only. The system's lands at the real pointer.
        var mouse = MouseWay.pointer
        var heights = DemoHeights.same
        var file: String?
    }

    case window
    case help
    case probe
    case measure(Measure)

    struct Wrong: Error, Equatable { let message: String }

    static let helpText = """
        LazyReorderDemo                 opens the window, to drag by hand
        LazyReorderDemo --probe         finds out whether mouse events sent to the app alone drive a drag
        LazyReorderDemo --measure WAY   drags by itself and prints how smooth it was; WAY: system, library
            --drops N                   how many drops, 20 if not given
            --mouse pointer|queue|process
                                        pointer moves the real pointer, the others leave it;
                                        if not given: pointer for system, queue for library
            --heights same|mixed        plain rows (as given), or rows of very different heights
            --file PATH                 writes every frame, turn and move as JSON
        """

    /// - Parameter arguments: without the name of the program.
    static func parse(_ arguments: [String]) throws(Wrong) -> Options {
        var rest = arguments[...]
        guard let first = rest.popFirst() else { return .window }
        switch first {
        case "--help", "-h": return .help
        case "--probe":
            guard rest.isEmpty else { throw Wrong(message: "--probe takes nothing more") }
            return .probe
        case "--measure":
            var measure = Measure()
            measure.way = try value(first, &rest, DragWay.init)
            guard measure.way != .none else { throw Wrong(message: "--measure needs a way to drag") }
            if measure.way == .library { measure.mouse = .queue }
            while let name = rest.popFirst() {
                switch name {
                case "--drops": measure.drops = try value(name, &rest) { Int($0).flatMap { (1...100).contains($0) ? $0 : nil } }
                case "--mouse": measure.mouse = try value(name, &rest, MouseWay.init)
                case "--heights": measure.heights = try value(name, &rest, DemoHeights.init)
                case "--file": measure.file = try value(name, &rest) { $0 }
                default: throw Wrong(message: "unknown: \(name)")
                }
            }
            return .measure(measure)
        default: throw Wrong(message: "unknown: \(first)")
        }
    }

    private static func value<Value>(_ name: String, _ rest: inout ArraySlice<String>, _ read: (String) -> Value?) throws(Wrong) -> Value {
        guard let text = rest.popFirst() else { throw Wrong(message: "\(name) needs a value") }
        guard let value = read(text) else { throw Wrong(message: "\(name) does not know \(text)") }
        return value
    }
}
