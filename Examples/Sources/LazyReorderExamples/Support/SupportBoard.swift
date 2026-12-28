import LazyReorder
import SwiftUI

/// The left side: the queue as a departures board, what is above it and what is below.
struct SupportBoard: View {
    let size: CGSize
    let desk: SupportDeskModel
    let drag: SupportDragState
    let builtRows: SupportBuiltRowCounter
    let isSearching: FocusState<Bool>.Binding
    /// Gives the keyboard back to the lists.
    let endSearch: () -> Void

    static let margin: CGFloat = 20
    private static let marginAboveRows: CGFloat = 4

    var body: some View {
        let layout = SupportRowLayout.board(width: size.width)
        VStack(spacing: 0) {
            SupportBoardHead(desk: desk)
            SupportFilterBar(desk: desk, isSearching: isSearching, endSearch: endSearch)
            SupportColumnTitles(layout: layout, drag: drag)
            queue(layout)
            SupportBoardFoot(desk: desk, builtRows: builtRows)
                .padding(.bottom, heightBelowWholeRows(layout))
                .background(SupportPaint.rail.color)
        }
        .frame(width: size.width)
        .background(SupportPaint.graphite.color)
    }

    /// What is left of the height when the queue shows whole rows only: the foot takes it.
    private func heightBelowWholeRows(_ layout: SupportRowLayout) -> CGFloat {
        let listHeight = size.height - SupportBoardHead.height - SupportFilterBar.height - SupportColumnTitles.height - SupportBoardFoot.height
        return max((listHeight - Self.marginAboveRows).truncatingRemainder(dividingBy: layout.rowHeight), 0)
    }

    private func queue(_ layout: SupportRowLayout) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    LazyReorderForEach(desk.shownRequests[.queue] ?? [], in: SupportListID.queue, canDrag: { !$0.isLocked }) { request in
                        SupportRequestRow(request: request, layout: layout, desk: desk, builtRows: builtRows)
                    } empty: {
                        SupportEmptyQueue(desk: desk)
                    }
                }
            }
            .contentMargins(.top, Self.marginAboveRows, for: .scrollContent)
            .lazyReorderStyle(dropLineColor: SupportPaint.signal.color, dropPulseColor: SupportPaint.signal.color)
            .background { SupportRowRevealer(listID: .queue, desk: desk, proxy: proxy) }
        }
    }
}

/// The title, in the part of the page that lies under the window's title bar, and below it the count and the keys.
private struct SupportBoardHead: View {
    static let titleHeight: CGFloat = 52
    static let height: CGFloat = titleHeight + 66
    let desk: SupportDeskModel
    @State private var showsWhatToTry = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("SUPPORT DESK").font(SupportFont.heavy(30)).tracking(0.8).foregroundStyle(SupportPaint.warmWhite.color)
                Spacer()
                Text("AS OF \(SupportStartData.timeOfDay)").font(SupportFont.bold(15)).foregroundStyle(SupportPaint.dimWhite.color)
                    .help("The times left are as of the start of the shift")
            }
            .frame(height: Self.titleHeight, alignment: .bottom)
            HStack(spacing: 6) {
                count
                Spacer(minLength: 8)
                Button { desk.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(!desk.undoStack.canUndo).help("Undo the last move (Command-Z)").accessibilityLabel("Undo")
                Button { desk.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                    .disabled(!desk.undoStack.canRedo).help("Redo (Shift-Command-Z)").accessibilityLabel("Redo")
                Button { desk.startOver() } label: { Image(systemName: "arrow.counterclockwise") }
                    .help("Start over with the first 10,000 requests").accessibilityLabel("Start over")
                Button { showsWhatToTry = true } label: { Image(systemName: "questionmark") }
                    .help("What to try").accessibilityLabel("What to try")
                    .popover(isPresented: $showsWhatToTry, arrowEdge: .bottom) { SupportWhatToTry() }
                Button { desk.shareOut() } label: { Text("SHARE OUT 10").padding(.horizontal, 12) }
                    .buttonStyle(SupportKeyStyle(isFilled: true))
                    .help("Give the 10 most urgent requests to those who can take them").accessibilityLabel("Share out 10")
            }
            .buttonStyle(SupportKeyStyle())
            .frame(height: Self.height - Self.titleHeight)
        }
        .padding(.horizontal, SupportBoard.margin)
    }

    private var count: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 7) {
                SupportFlapCount(text: desk.waitingCount < 1_000 ? "" : "\(desk.waitingCount / 1_000)", cellCount: 2, size: .count)
                SupportFlapCount(
                    text: desk.waitingCount < 1_000 ? "\(desk.waitingCount)" : String("00\(desk.waitingCount % 1_000)".suffix(3)), cellCount: 3, size: .count
                )
            }
            Text("WAITING").font(SupportFont.bold(15)).foregroundStyle(SupportPaint.warmWhite.color)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(desk.waitingCount) waiting")
    }
}

/// The titles stand over their columns. While a request from a gate is held they say that the queue takes it back.
private struct SupportColumnTitles: View {
    static let height: CGFloat = 24
    let layout: SupportRowLayout
    let drag: SupportDragState

    var body: some View {
        ZStack(alignment: .leading) {
            if let sourceListID = drag.sourceListID, sourceListID != .queue {
                let isTaking = drag.takingListID == .queue
                Text(isTaking ? "LET GO TO PUT IT BACK IN THE QUEUE" : "THE QUEUE TAKES IT BACK")
                    .foregroundStyle((isTaking ? SupportPaint.ink : .signal).color)
                    .padding(.leading, layout.columns.first?.x)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .background((isTaking ? SupportPaint.signal : .rail).color)
            } else {
                ForEach(layout.columns, id: \.x) { placed in
                    Text(placed.column.title.uppercased()).foregroundStyle(SupportPaint.dimWhite.color).offset(x: placed.x)
                }
            }
        }
        .font(SupportFont.bold(12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .background(SupportPaint.rail.color)
    }
}

private struct SupportEmptyQueue: View {
    let desk: SupportDeskModel

    var body: some View {
        if desk.isLoaded {
            VStack(alignment: .leading, spacing: 10) {
                Text("NOTHING ON THE BOARD").font(SupportFont.heavy(28)).foregroundStyle(SupportPaint.warmWhite.color)
                if desk.filter.isOn {
                    Text("No request has these words and this topic.").font(SupportFont.medium(15)).foregroundStyle(SupportPaint.dimWhite.color)
                    Button { desk.filter = SupportFilter() } label: { Text("SHOW ALL").padding(.horizontal, 12) }.buttonStyle(SupportKeyStyle(isFilled: true))
                } else {
                    Text("Every request is with someone.").font(SupportFont.medium(15)).foregroundStyle(SupportPaint.dimWhite.color)
                }
            }
            .padding(SupportBoard.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
