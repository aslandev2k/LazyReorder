import LazyReorder
import SwiftUI

/// What is in the hand: the entry on a small card, as if a lamp shone on it. Where it is refused the lamp is out and the
/// card says why, since it may lie over the words of the day. It is drawn anew and is no picture of the row, so it is whole
/// also when the row was cut off at the edge of its list.
struct TripHeldCard: View {
    let entry: TripEntry
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>

    static let width: CGFloat = 320
    /// Two lines, enough for each reason.
    static let highestReason = TripType.bodyHeight * 2
    private static let height = TripSpace.area + TripSpace.inset * 2 + TripType.cardTitleHeight + TripSpace.line + TripType.bodyHeight

    var body: some View {
        let reason = notes.refusingGroupID.flatMap(reasons.refusalReason), isRefused = notes.isRefused
        VStack(alignment: .leading, spacing: TripSpace.line) {
            Text(entry.name).font(TripType.cardTitle).lineLimit(1).frame(height: TripType.cardTitleHeight)
                .foregroundStyle((isRefused ? TripInk.text : TripInk.textOnLight).color)
            Text(isRefused ? reason.map(TripWords.keepingLastSentenceTogether) ?? "Not here" : TripWords.idea(entry)).font(TripType.body)
                .lineLimit(2)
                .frame(height: isRefused ? Self.highestReason : TripType.bodyHeight, alignment: .topLeading)
                .foregroundStyle((isRefused ? TripInk.attention : TripInk.quietTextOnLight).color)
        }
        .padding(TripSpace.inset)
        .frame(width: Self.width, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: TripCorner.card, style: .continuous).fill((isRefused ? TripInk.card : TripInk.litCard).color)
                .shadow(color: .black.opacity(0.4), radius: TripSpace.inset, y: TripSpace.control)
        }
        // The clear space above it keeps it off the line, which the library draws over it. A reason of two lines grows into
        // that space, where there is no line then, so that the size in the hand never changes.
        .frame(height: Self.height, alignment: .bottom)
    }
}

/// The page's own line: a ray that begins with the time the entry would start at. A view of its own, since the library
/// evaluates the line only when its length or its group changes, and the time changes from row to row.
struct TripDropLine: View {
    let length: CGFloat
    let isInDay: Bool
    let notes: TripDragNotes

    var body: some View { TripRay(starts: isInDay ? notes.landingAtLine?.starts : nil).frame(width: length) }
}

/// It fades on its way, since the library draws it above the held card, and there it crosses the words.
struct TripRay: View {
    /// `nil` among the ideas.
    let starts: TripTime?
    @Environment(\.tripMargin) private var margin

    var body: some View {
        HStack(spacing: 0) {
            if let starts {
                Text(starts.text)
                    .font(TripType.time)
                    .monospacedDigit()
                    .foregroundStyle(TripInk.textOnLight.color)
                    .padding(.horizontal, TripSpace.part)
                    .frame(height: TripControl.height)
                    .background(TripInk.lamp.color, in: .rect(cornerRadius: TripCorner.control, style: .continuous))
                    // Its figures stand on the edge of the other times.
                    .padding(.leading, margin - TripSpace.part)
            }
            LinearGradient(
                stops: [
                    .init(color: TripInk.lamp.color, location: 0.1), .init(color: TripInk.lamp.color.opacity(0.5), location: 0.3),
                    .init(color: TripInk.lamp.color.opacity(0.3), location: 1),
                ],
                startPoint: .leading, endPoint: .trailing
            )
            .frame(height: 2)
        }
    }
}

/// Dims what is written in the row that was left. The sky stays as it is, so that it has no hole.
struct TripLeftBehind: ViewModifier {
    let entryID: TripEntry.ID
    let notes: TripDragNotes

    func body(content: Content) -> some View { content.opacity(notes.heldEntryID == entryID ? 0.35 : 1) }
}

/// Night over a day that has no place for the held entry, before the pointer is there.
struct TripNightfall: View {
    let groupID: TripGroup.ID
    let notes: TripDragNotes

    var body: some View {
        TripInk.night.color.opacity(notes.reasonForNoPlace(inDay: groupID) == nil ? 0 : 0.7).allowsHitTesting(false)
    }
}

/// Tells the page which row the line is at: only the row knows. It draws nothing.
struct TripLineReader: View {
    let entryID: TripEntry.ID
    let notes: TripDragNotes

    var body: some View {
        LazyReorderRowReader { row in
            let edge = row.dropLineEdge
            Color.clear.onChange(of: edge, initial: true) { notes.noteLine(at: edge, of: entryID) }
        }
        .allowsHitTesting(false)
    }
}
