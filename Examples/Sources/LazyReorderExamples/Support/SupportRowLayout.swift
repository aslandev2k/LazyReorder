import SwiftUI

/// Which columns a row has and where, worked out once from the width of its list and not in each row.
struct SupportRowLayout: Equatable {
    enum Ground { case board, sign, unlitSign }

    enum Column: CaseIterable { case timeLeft, number, subject, topic, customer, plan }

    struct PlacedColumn: Equatable {
        let column: Column
        let x: CGFloat
        let cellCount: Int
    }

    let ground: Ground
    let flapSize: SupportFlapSize
    let rowHeight: CGFloat
    let columns: [PlacedColumn]

    /// The lock and the sign for urgent stand before the first column.
    static let markWidth: CGFloat = 16
    static let columnGap: CGFloat = 10

    /// The board shows more columns the wider it is, and larger flaps where all of them fit.
    static func board(width: CGFloat) -> Self {
        let isWide = width >= 900
        return Self(ground: .board, flapSize: isWide ? .wideRow : .row, rowHeight: isWide ? 30 : 26, margin: 20, width: width, columns: [
            (.timeLeft, 5), (.number, 5), (.subject, 28), (.topic, 8), (.plan, 4), (.customer, 18),
        ])
    }

    /// On a sign the subject comes right after the time: the topic is one of the two or three the person knows.
    static func sign(size: CGSize, isLit: Bool) -> Self {
        let isHigh = size.height >= 180
        return Self(ground: isLit ? .sign : .unlitSign, flapSize: isHigh ? .row : .signRow, rowHeight: isHigh ? 24 : 22, margin: 0, width: size.width, columns: [
            (.timeLeft, 5), (.subject, 28), (.number, 5), (.topic, 8), (.customer, 18),
        ])
    }

    /// - Parameter wanted: what to show, the most needed first. The subject gets what is left, and others only come in
    ///   when it has the room it asks for.
    private init(ground: Ground, flapSize: SupportFlapSize, rowHeight: CGFloat, margin: CGFloat, width: CGFloat, columns wanted: [(column: Column, cellCount: Int)]) {
        self.ground = ground
        self.flapSize = flapSize
        self.rowHeight = rowHeight
        func columnWidth(_ cellCount: Int) -> CGFloat { CGFloat(cellCount) * flapSize.pitch - flapSize.gap + Self.columnGap }
        var room = width - 2 * margin - Self.markWidth + Self.columnGap
        let subjectCells = wanted.first { $0.column == .subject }?.cellCount ?? 0
        // Time, number and topic stay on a board of any width.
        let needed: [Column] = ground == .board ? [.timeLeft, .number, .topic] : [.timeLeft]
        var shown: [Column: Int] = [:]
        for item in wanted where needed.contains(item.column) {
            shown[item.column] = item.cellCount
            room -= columnWidth(item.cellCount)
        }
        for item in wanted where item.column != .subject && !needed.contains(item.column) {
            guard room - columnWidth(item.cellCount) >= columnWidth(subjectCells) else { break }
            shown[item.column] = item.cellCount
            room -= columnWidth(item.cellCount)
        }
        shown[.subject] = max(Int((room - Self.columnGap + flapSize.gap) / flapSize.pitch), 6)
        var x = margin + Self.markWidth
        columns = Column.allCases.compactMap { column in
            guard let cellCount = shown[column] else { return nil }
            defer { x += columnWidth(cellCount) }
            return PlacedColumn(column: column, x: x, cellCount: cellCount)
        }
    }

    func fields(for request: SupportRequest, isHovered: Bool) -> [SupportFlapField] {
        let ink: SupportPaint, dimInk: SupportPaint, flap: SupportPaint
        switch ground {
        case .board: (ink, dimInk, flap) = (request.isLocked ? .dimWhite : .warmWhite, .dimWhite, isHovered ? .hoveredFlap : .flap)
        case .sign: (ink, dimInk, flap) = (.ink, .ink, isHovered ? .hoveredSignalFlap : .signalFlap)
        case .unlitSign: (ink, dimInk, flap) = (.signal, .signal, isHovered ? .hoveredUnlitFlap : .unlitFlap)
        }
        return columns.map { placed in
            var field = SupportFlapField(text: text(of: request, in: placed.column), x: placed.x, cellCount: placed.cellCount, ink: ink, flap: flap)
            if ground == .sign { field.axis = .signalAxis }
            switch placed.column {
            case .timeLeft:
                field.isRightAligned = true
                if request.isUrgent {
                    (field.ink, field.flap) = ground == .sign ? (.signal, .ink) : (.ink, .amber)
                    field.axis = .graphiteAxis
                } else if ground == .board {
                    field.ink = .amber
                }
            case .number, .topic, .customer, .plan: field.ink = dimInk
            case .subject: break
            }
            return field
        }
    }

    private func text(of request: SupportRequest, in column: Column) -> String {
        switch column {
        case .timeLeft: request.timeLeft
        case .number: "\(request.id)"
        case .subject: request.subject
        case .topic: request.topic.title
        case .customer: request.customer
        case .plan: request.plan
        }
    }
}

extension SupportRowLayout.Column {
    var title: String {
        switch self {
        case .timeLeft: "Left"
        case .number: "No."
        case .subject: "Subject"
        case .topic: "Topic"
        case .customer: "Customer"
        case .plan: "Plan"
        }
    }
}
