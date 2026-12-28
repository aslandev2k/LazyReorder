import LazyReorder
import SwiftUI

/// One column. It is a list with its head in it, so that a card can be dropped on the head too. Folded, it is a strip
/// that takes a card anywhere, and opens when one is held on it.
struct KanbanColumnView: View {
    let columnID: KanbanColumnID
    let board: KanbanBoard
    let grid: KanbanGrid
    let focusBoard: () -> Void

    var body: some View {
        let isFolded = board.isFolded(columnID)
        let count = board.cardCount(in: columnID)
        let cards = board.shownColumns.first { $0.id == columnID }?.cards ?? []
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: KanbanGrid.cardSpacing, pinnedViews: .sectionHeaders) {
                    Section {
                        // An open column is `nil` and not `true`: then an empty one has a space with words of its own.
                        LazyReorderForEach(cards, in: columnID, isOpen: isFolded ? false : nil, canDrag: { !$0.isLocked }) { card in
                            KanbanCardRow(card: card, columnID: columnID, board: board, showsSteps: grid.showsSteps, focusBoard: focusBoard)
                        } empty: {
                            KanbanEmptyColumn(columnID: columnID, hiddenCount: count)
                        }
                    } header: {
                        LazyReorderHeading(of: columnID) { heading in
                            KanbanColumnHead(
                                columnID: columnID, count: count, shownCount: cards.count, isStrip: isFolded && !heading.isOpenedByDrag,
                                grid: grid, drag: board.drag, toggleFold: { board.toggleFold(of: columnID) }
                            )
                            .onChange(of: heading.isOpenedByDrag) { _, isOpened in
                                board.drag.noteOpening(of: columnID, isOpened: isOpened)
                            }
                        }
                    }
                }
                .padding(.horizontal, KanbanGrid.cardInset)
                .padding(.bottom, KanbanGrid.cardInset)
            }
            .scrollIndicators(.never)
            .background { KanbanSelectionRevealer(columnID: columnID, board: board, proxy: proxy) }
        }
        .background { KanbanVessel(columnID: columnID, count: count, height: grid.boardHeight, drag: board.drag) }
        .overlay { KanbanColumnLight(columnID: columnID, drag: board.drag).padding(.horizontal, KanbanGrid.vesselInset) }
        .clipShape(KanbanVesselShape())
        .modifier(KanbanColumnWidth(columnID: columnID, isFolded: isFolded, grid: grid, drag: board.drag))
    }
}

/// The outline of a column, inside of its cell.
nonisolated private struct KanbanVesselShape: Shape {
    func path(in rect: CGRect) -> Path {
        RoundedRectangle(cornerRadius: KanbanGrid.vesselCornerRadius, style: .continuous).path(in: rect.insetBy(dx: KanbanGrid.vesselInset, dy: 0))
    }
}

/// Apart from the column: when a held card opens it, only the width is worked out anew.
private struct KanbanColumnWidth: ViewModifier {
    let columnID: KanbanColumnID
    let isFolded: Bool
    let grid: KanbanGrid
    let drag: KanbanDrag

    func body(content: Content) -> some View {
        content.frame(width: isFolded && !drag.openedColumnIDs.contains(columnID) ? KanbanGrid.foldedCellWidth : grid.cellWidth)
    }
}

/// Brings the selected card into view when a key has taken it out of it.
private struct KanbanSelectionRevealer: View {
    let columnID: KanbanColumnID
    let board: KanbanBoard
    let proxy: ScrollViewProxy

    var body: some View {
        // In the middle, as the head of the column lies over the upper rows.
        Color.clear.onChange(of: board.keySelection) { _, selection in
            guard let selection, selection.columnID == columnID else { return }
            Task { proxy.scrollTo(selection.cardID, anchor: .center) }
        }
    }
}

/// Name, count and room of a column, or all of its strip while it is folded.
struct KanbanColumnHead: View {
    let columnID: KanbanColumnID
    let count: Int
    /// Fewer while one looks for some cards only.
    let shownCount: Int
    let isStrip: Bool
    let grid: KanbanGrid
    let drag: KanbanDrag
    let toggleFold: () -> Void

    var body: some View {
        content
            .frame(height: isStrip ? grid.boardHeight : KanbanGrid.columnHeadHeight, alignment: .top)
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                KanbanVessel(columnID: columnID, count: count, height: grid.boardHeight, drag: drag)
                    .frame(height: isStrip ? grid.boardHeight : KanbanGrid.columnHeadHeight, alignment: .top)
                    .clipped()
                    .padding(.horizontal, -KanbanGrid.cardInset)
            }
            // Else a click goes through to a card that has scrolled under it.
            .contentShape(.rect)
            .onTapGesture {}
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(columnID.title), \(count == 1 ? "1 card" : "\(count) cards"), \(KanbanWords.room(in: columnID, count: count))")
    }

    @ViewBuilder private var content: some View {
        if isStrip {
            Button(action: toggleFold) {
                VStack(spacing: KanbanSpace.part) {
                    Image(systemName: "chevron.right").font(.kanbanSmall).foregroundStyle(KanbanColor.ash).frame(height: 24)
                    // Upright: an 8 that lies on its side is another sign.
                    countText
                    // Turned as the back of a book, and read as easily.
                    Text(columnID.title).font(.kanbanSection)
                        .frame(width: 160, height: 24, alignment: .leading)
                        .rotationEffect(.degrees(90))
                        .frame(width: 24, height: 160)
                }
                .padding(.top, KanbanSpace.inside)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                // Out to the edges of the strip.
                .padding(.horizontal, KanbanSpace.near)
            }
            .buttonStyle(KanbanStripButtonStyle())
            .modifier(KanbanFocusRing(cornerRadius: KanbanGrid.vesselCornerRadius))
            .padding(.horizontal, -KanbanSpace.near)
            .help("Unfold \(columnID.title)")
            .accessibilityLabel("Unfold \(columnID.title)")
        } else {
            VStack(alignment: .leading, spacing: KanbanSpace.line) {
                HStack(alignment: .firstTextBaseline, spacing: KanbanSpace.near) {
                    Text(columnID.title).font(.kanbanSection)
                    countText
                }
                KanbanRoomText(columnID: columnID, count: count, shownCount: shownCount, drag: drag)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            // On one edge with the words of the cards.
            .padding(.horizontal, KanbanSpace.inside)
            .overlay(alignment: .topTrailing) { KanbanFoldButton(columnTitle: columnID.title, fold: toggleFold) }
            .padding(.top, KanbanSpace.inside)
        }
    }

    private var countText: some View {
        Text("\(count)").font(.kanbanText).foregroundStyle(KanbanColor.ash).monospacedDigit()
    }
}

/// How much room is left, and while a card is held over the column, how much there would be with it.
private struct KanbanRoomText: View {
    let columnID: KanbanColumnID
    let count: Int
    let shownCount: Int
    let drag: KanbanDrag

    var body: some View {
        LazyReorderGroupReader(of: columnID) { group in
            let isPlace = group.isTargeted && group.acceptsHeldItem && drag.sourceColumnID != columnID
            let isFull = shownCount == count && columnID.cardLimit.map { count >= $0 } ?? false
            Text(
                isPlace ? KanbanWords.roomAfterDrop(in: columnID, count: count)
                    : shownCount < count ? "Showing \(shownCount) of \(count)" : KanbanWords.room(in: columnID, count: count)
            )
            .foregroundStyle(isPlace || isFull ? KanbanColor.bone : KanbanColor.ash)
        }
        .font(.kanbanText)
        .allowsHitTesting(false)
    }
}

private struct KanbanFoldButton: View {
    let columnTitle: String
    let fold: () -> Void

    var body: some View {
        Button(action: fold) {
            Image(systemName: "chevron.left")
                .font(.kanbanSmall)
                .foregroundStyle(KanbanColor.ash)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(KanbanQuietButtonStyle())
        .modifier(KanbanFocusRing())
        .help("Fold \(columnTitle)")
        .accessibilityLabel("Fold \(columnTitle)")
    }
}

/// What a column says while it shows no card.
private struct KanbanEmptyColumn: View {
    let columnID: KanbanColumnID
    let hiddenCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: KanbanSpace.line) {
            Text(hiddenCount == 0 ? "Nothing here" : "Nothing to show").foregroundStyle(KanbanColor.bone)
            Text(words).foregroundStyle(KanbanColor.ash)
        }
        .font(.kanbanText)
        .lineSpacing(KanbanSpace.betweenWrappedLines)
        .fixedSize(horizontal: false, vertical: true)
        // Where the words of a card would be.
        .padding(KanbanSpace.inside)
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .topLeading)
    }

    private var words: String {
        if hiddenCount == 0 { return "Drag a card here from \(columnID.sourceTitles)." }
        return hiddenCount == 1 ? "1 card is hidden by what you look for." : "\(hiddenCount) cards are hidden by what you look for."
    }
}
