import LazyReorder
import SwiftUI

/// The left side: those who wait, what one can do with them, and what the last move did.
struct SupportQueue: View {
    let layout: SupportPageLayout
    let desk: SupportDeskModel
    let drag: SupportDragState
    let builtRows: SupportBuiltRowCounter
    let isSearching: FocusState<Bool>.Binding
    @Binding var showsNotes: Bool
    /// Gives the keyboard back to the lists.
    let endSearch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SupportQueueHeading(desk: desk, drag: drag).padding(.horizontal, SupportSpace.card)
            SupportQueueControls(isWide: layout.queueWordsWidth >= 500, desk: desk, isSearching: isSearching, showsNotes: $showsNotes, endSearch: endSearch)
                .padding(.top, SupportSpace.card)
                .padding(.bottom, SupportSpace.part)
            queue
                .overlay(alignment: .top) {
                    if showsNotes { SupportNotes(isNarrow: layout.isNarrow, desk: desk, builtRows: builtRows, close: { showsNotes = false }) }
                }
            SupportFoot(desk: desk).padding(.top, SupportSpace.part).padding(.bottom, layout.margin)
        }
        .frame(width: layout.queueWidth)
    }

    private var queue: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    LazyReorderForEach(desk.shownRequests[.queue] ?? [], in: SupportListID.queue, canDrag: { !$0.isLocked }) { request in
                        SupportRequestRow(request: request, form: .message(isNarrow: layout.isNarrow), desk: desk, builtRows: builtRows)
                    } empty: {
                        SupportEmptyQueue(isNarrow: layout.isNarrow, desk: desk)
                    }
                }
            }
            // The list goes on below: its last row fades out and is not cut.
            .mask { SupportFadeBelow(height: SupportSize.fade) }
            .background { SupportQueueLight(drag: drag) }
            .background { SupportRowRevealer(listID: .queue, desk: desk, proxy: proxy) }
        }
    }
}

/// What the page is, and how many wait. While a request from a person is held, it says that the queue takes it back.
private struct SupportQueueHeading: View {
    let desk: SupportDeskModel
    let drag: SupportDragState

    var body: some View {
        let isTakingBack = drag.takingListID == .queue && drag.sourceListID != .queue
        let canTakeBack = drag.sourceListID.map { $0 != .queue } ?? false
        SupportHeading(
            title: "Support desk", titleFont: SupportFont.title,
            detail: isTakingBack ? "Let go to put it back in the queue" : canTakeBack ? "The queue can take it back"
                : desk.isLoaded ? SupportWords.queue(waitingCount: desk.waitingCount, dueSoonCount: desk.dueSoonCount) : " ",
            isDetailStrong: true, isDetailLit: canTakeBack
        )
    }
}

/// A title and a sentence below it. The titles of both sides have their words on one line, though not of one size.
struct SupportHeading: View {
    let title: String
    let titleFont: Font
    var isTitleLit = false
    let detail: String
    var isDetailStrong = false
    var isDetailLit = false

    var body: some View {
        VStack(alignment: .leading, spacing: SupportSpace.line) {
            ZStack(alignment: .leadingFirstTextBaseline) {
                Text(verbatim: " ").font(SupportFont.title).hidden()
                Text(title).font(titleFont).foregroundStyle(isTitleLit ? SupportPaint.lamp : SupportPaint.text)
            }
            Text(detail).font(SupportFont.text).foregroundStyle(isDetailLit ? SupportPaint.lamp : isDetailStrong ? SupportPaint.text : SupportPaint.quietText)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: SupportSize.heading, maxHeight: SupportSize.heading, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// The light on the queue while it can take back a request that someone has.
private struct SupportQueueLight: View {
    let drag: SupportDragState

    var body: some View {
        if let sourceListID = drag.sourceListID, sourceListID != .queue {
            let isTaking = drag.takingListID == .queue
            RoundedRectangle(cornerRadius: SupportCorner.control)
                .fill(isTaking ? .clear : SupportPaint.glow.opacity(0.08))
                .strokeBorder(isTaking ? SupportPaint.lamp : .clear, lineWidth: 2)
        }
    }
}

private struct SupportEmptyQueue: View {
    let isNarrow: Bool
    let desk: SupportDeskModel

    var body: some View {
        if desk.isLoaded {
            VStack(alignment: .leading, spacing: SupportSpace.line) {
                Text(desk.filter.isOn ? "No request like this" : "Nobody is waiting").font(SupportFont.cardTitle(isNarrow: isNarrow)).foregroundStyle(SupportPaint.text)
                Text(desk.filter.isOn ? "Try fewer words, or look in all topics." : "Every request is with someone.")
                    .font(SupportFont.text).foregroundStyle(SupportPaint.quietText)
                if desk.filter.isOn {
                    Button("Show all requests") { desk.filter = SupportFilter() }
                        .buttonStyle(SupportButtonStyle())
                        // Its word stands in line with the others, and its ground hangs out as those of the rows do.
                        .padding(.leading, -SupportSpace.card)
                        .padding(.top, SupportSpace.part)
                }
            }
            .padding(SupportSpace.card)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Scrolls to a row that a key, the menu or an undo moved: the library does that only for a drop. A view of its own, so
/// that an arrow key evaluates this and no view with a list.
struct SupportRowRevealer: View {
    let listID: SupportListID
    let desk: SupportDeskModel
    let proxy: ScrollViewProxy

    var body: some View {
        Color.clear.onChange(of: desk.rowToReveal) {
            guard let row = desk.rowToReveal, row.listID == listID else { return }
            // Queued: a far scroll right in the change can be taken back.
            Task { proxy.scrollTo(row.requestID) }
        }
    }
}
