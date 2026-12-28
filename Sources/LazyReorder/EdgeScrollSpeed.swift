import CoreGraphics

/// How far a list scrolls by itself while an item is held near its top or bottom edge.
///
/// A plain rule: it is told where the pointer is and how much time went by, and knows no list.
nonisolated struct EdgeScrollSpeed: Equatable, Sendable {
    /// Seconds from nothing to the full speed, so that an item taken near an edge does not leap.
    static let rampUpTime = 0.4
    /// Points a second.
    static let fullSpeed = 900.0
    /// Seconds at the edge after which it gets faster still, to cross a long list, and until when.
    static let boostTimes = 2.0...6.0
    static let maximumBoost = 4.0
    /// The most time one step counts for, in seconds: after a late frame the list does not leap.
    static let longestStepTime = 1.0 / 60

    /// Seconds at this edge until now.
    private(set) var timeAtEdge = 0.0
    private var isUp = false
    /// What was too little for a whole pixel.
    private var pixelRemainder = 0.0

    /// How high the part at each edge is. The two never meet.
    static func edgeZoneHeight(listHeight: CGFloat) -> CGFloat { min(64, listHeight / 4) }

    /// - Returns: from -1 (up) to 1 (down), 0 away from the edges and outside of the list. It is full from
    ///   the middle of the area on: the last points before the edge are hard to hit.
    static func pull(at pointer: CGPoint, in viewport: CGRect) -> CGFloat {
        guard viewport.contains(pointer) else { return 0 }
        let area = edgeZoneHeight(listHeight: viewport.height), top = pointer.y - viewport.minY, bottom = viewport.maxY - pointer.y
        if top < area { return -min(1, (area - top) / (area / 2)) }
        if bottom < area { return min(1, (area - bottom) / (area / 2)) }
        return 0
    }

    /// Points a second after some time at the edge, where the pull is full.
    static func speed(after time: Double) -> Double {
        let long = (time - boostTimes.lowerBound) / (boostTimes.upperBound - boostTimes.lowerBound)
        return fullSpeed * min(1, time / rampUpTime) * (1 + (maximumBoost - 1) * min(1, max(0, long)))
    }

    /// The next step.
    /// - Parameters:
    ///   - pointer: in the same coordinates as `viewport`.
    ///   - viewport: the part of the container in which the list is seen.
    ///   - seconds: since the last step.
    ///   - pixel: the height of one, in points. A step is a whole number of them.
    /// - Returns: how many points to scroll, below 0 up.
    mutating func step(at pointer: CGPoint, in viewport: CGRect, seconds: Double, pixel: CGFloat) -> CGFloat {
        let pull = Self.pull(at: pointer, in: viewport)
        guard pull != 0 else {
            self = Self()
            return 0
        }
        if isUp != (pull < 0) {
            self = Self()
            isUp = pull < 0
        }
        let seconds = min(max(0, seconds), Self.longestStepTime), start = Self.speed(after: timeAtEdge)
        timeAtEdge += seconds
        // The mean of both ends: as far at 60 frames a second as at 120.
        let distance = pixelRemainder + (start + Self.speed(after: timeAtEdge)) / 2 * seconds * pull
        let whole = (distance / pixel).rounded(.towardZero) * pixel
        pixelRemainder = distance - whole
        return whole
    }
}
