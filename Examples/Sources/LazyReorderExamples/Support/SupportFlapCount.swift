import SwiftUI

/// Which rows turn their flaps over when they are built: those that a send, an undo or a filter brings, and not those
/// that come in by scrolling.
final class SupportRowTurns {
    enum NewRows {
        case all
        case only(Set<SupportRequest.ID>)
        case dropped(SupportRequest.ID)
    }

    private var newRows = NewRows.only([])
    private var changedAt = Date.distantPast

    func turnOverNewRows(_ rows: NewRows) { (newRows, changedAt) = (rows, .now) }

    /// For the first picture of a row that is built now.
    func firstTurn(of requestID: SupportRequest.ID) -> SupportFlapTurn? {
        guard Date.now.timeIntervalSince(changedAt) < 0.2 else { return nil }
        switch newRows {
        case .all: return SupportFlapTurn(start: .now, from: .otherLetters)
        case .only(let requestIDs): return requestIDs.contains(requestID) ? SupportFlapTurn(start: .now, from: .otherLetters) : nil
        case .dropped(let droppedID):
            // The row is right in the first frame after the release and stands still while the drop lands. Then it turns.
            return droppedID == requestID ? SupportFlapTurn(start: .now.addingTimeInterval(0.15), from: .sameLetters) : nil
        }
    }
}

/// A count on flaps. After a change it waits until the drop has landed, then only the digits that differ turn.
struct SupportFlapCount: View {
    let text: String
    let cellCount: Int
    let size: SupportFlapSize
    var ink = SupportPaint.warmWhite
    var flap = SupportPaint.flap
    /// How long the old count stays, in seconds.
    var delay = 0.15

    @State private var shownText: String?
    @State private var turn: SupportFlapTurn?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SupportFlaps(
            fields: [SupportFlapField(text: shownText ?? text, cellCount: cellCount, ink: ink, flap: flap, isRightAligned: true)], size: size, turn: turn
        )
        .frame(width: CGFloat(cellCount) * size.pitch - size.gap, height: size.height)
        .task(id: text) {
            guard let shownText, shownText != text, !reduceMotion else {
                (self.shownText, turn) = (text, nil)
                return
            }
            guard await waits(delay) else { return }
            (self.shownText, turn) = (text, SupportFlapTurn(start: .now, from: .text(shownText)))
            guard await waits(SupportFlapTurn.duration + 0.02) else { return }
            turn = nil
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private func waits(_ seconds: Double) async -> Bool { (try? await Task.sleep(for: .seconds(seconds))) != nil }
}
