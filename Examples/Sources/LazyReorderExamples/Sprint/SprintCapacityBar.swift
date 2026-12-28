import SwiftUI

/// One piece of the bar: an issue, or the part of it that fits and the part that does not.
nonisolated struct SprintBarPiece: Equatable, Identifiable {
    struct ID: Hashable {
        let issueID: SprintIssue.ID
        let isBeyondCapacity: Bool
    }

    let issue: SprintIssue
    let startPoints: Int
    let points: Int
    let isBeyondCapacity: Bool

    var id: ID { ID(issueID: issue.id, isBeyondCapacity: isBeyondCapacity) }

    /// The issues one after the other, cut where the capacity ends.
    static func pieces(of issues: [SprintIssue], capacity: Int) -> [SprintBarPiece] {
        var startPoints = 0
        return issues.flatMap { issue -> [SprintBarPiece] in
            let start = startPoints, end = start + (issue.points ?? 0)
            startPoints = end
            let cut = min(max(capacity, start), end)
            return [
                SprintBarPiece(issue: issue, startPoints: start, points: cut - start, isBeyondCapacity: false),
                SprintBarPiece(issue: issue, startPoints: cut, points: end - cut, isBeyondCapacity: true),
            ].filter { $0.points > 0 }
        }
    }
}

/// How full a sprint is, as one bar made of its issues, each as long as its points and in the color of its epic. The
/// dark bed under them is what the team can take on. What is too many lies beyond its end, in coral.
struct SprintCapacityBar: View {
    let planner: SprintPlanner
    let issues: [SprintIssue]
    let capacity: Int
    let width: CGFloat
    let height: CGFloat
    /// The issue in the hand that would come to the others. It is drawn after them.
    var addedIssue: SprintIssue?
    /// The issue of this sprint that is in the hand.
    var takenIssueID: SprintIssue.ID?
    var isRefused = false
    /// The issue whose piece is under the pointer.
    @Binding var hoveredIssueID: SprintIssue.ID?

    var body: some View {
        let all = issues + (addedIssue.map { [$0] } ?? [])
        let pieces = SprintBarPiece.pieces(of: all, capacity: capacity)
        let total = all.reduce(0) { $0 + ($1.points ?? 0) }
        // Beyond the end there is a gap, so that one sees where the bed stops.
        let gap = total > capacity ? SprintSpace.line : 0
        let pointWidth = max(width - gap, 0) / CGFloat(max(total, capacity, 1))
        let bedWidth = CGFloat(capacity) * pointWidth
        HStack(spacing: gap) {
            part(pieces.filter { !$0.isBeyondCapacity }, points: 0..<capacity, pointWidth: pointWidth)
                .frame(width: bedWidth, height: height, alignment: .leading)
                .background(SprintColor.well)
                .overlay(alignment: .leading) {
                    if all.isEmpty {
                        Text("Nothing planned yet. Drop an issue here.")
                            .font(SprintType.text).foregroundStyle(SprintColor.quietText).padding(.leading, SprintSpace.beforeText)
                    }
                }
                .clipShape(shape)
            part(pieces.filter(\.isBeyondCapacity), points: capacity..<max(total, capacity), pointWidth: pointWidth)
                .frame(width: max(width - gap - bedWidth, 0), height: height, alignment: .leading)
                .clipShape(shape)
        }
        .frame(width: width, height: height, alignment: .leading)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: min(SprintCorner.control, height / 2)) }

    private func part(_ pieces: [SprintBarPiece], points: Range<Int>, pointWidth: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(pieces) { piece in
                SprintBarPieceView(planner: planner, piece: piece, look: look(of: piece), hoveredIssueID: $hoveredIssueID)
                    // Less a hairline, which tells it from the next one.
                    .frame(width: max(CGFloat(piece.points) * pointWidth - (piece.startPoints + piece.points == points.upperBound ? 0 : 2), 2), height: height)
                    .offset(x: CGFloat(piece.startPoints - points.lowerBound) * pointWidth)
            }
        }
    }

    private func look(of piece: SprintBarPiece) -> SprintBarPieceView.Look {
        if piece.issue.id == takenIssueID { return .taken }
        guard piece.issue.id == addedIssue?.id else { return .planned }
        return isRefused ? .refused : .added
    }
}

private struct SprintBarPieceView: View {
    enum Look {
        case planned, taken, added, refused
    }

    let planner: SprintPlanner
    let piece: SprintBarPiece
    let look: Look
    @Binding var hoveredIssueID: SprintIssue.ID?

    var body: some View {
        let issue = piece.issue
        Rectangle()
            .fill(color)
            .overlay {
                if planner.selectedIssueID == issue.id, look == .planned { Rectangle().strokeBorder(SprintColor.text, lineWidth: 2) }
            }
            .brightness(hoveredIssueID == issue.id ? 0.08 : 0)
            .contentShape(Rectangle())
            .onHover { isHovered in
                if isHovered { hoveredIssueID = issue.id } else if hoveredIssueID == issue.id { hoveredIssueID = nil }
            }
            .onTapGesture { planner.showIssue(issue.id) }
            .pointerStyle(.link)
    }

    private var color: Color {
        let own = piece.isBeyondCapacity ? SprintColor.attention : SprintColor.epic(piece.issue.epic)
        return switch look {
        case .planned: piece.issue.isDone ? own.mix(with: SprintColor.well, by: 0.35) : own
        case .taken: own.mix(with: SprintColor.well, by: 0.85)
        case .added: SprintColor.lamp
        case .refused: SprintColor.attention
        }
    }
}
