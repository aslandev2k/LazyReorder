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
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                    Section {
                        // An open column is `nil` and not `true`: then an empty one has a space with words of its own.
                        LazyReorderForEach(
                            board.shownColumns.first { $0.id == columnID }?.cards ?? [], in: columnID,
                            isOpen: isFolded ? false : nil, canDrag: { !$0.isLocked }
                        ) { card in
                            KanbanCardRow(card: card, columnID: columnID, board: board, focusBoard: focusBoard)
                        } empty: {
                            KanbanEmptyColumn(columnID: columnID, hiddenCount: board.cardCount(in: columnID))
                        }
                    } header: {
                        LazyReorderHeading(of: columnID) { heading in
                            KanbanColumnHead(
                                columnID: columnID, count: board.cardCount(in: columnID), isStrip: isFolded && !heading.isOpenedByDrag,
                                grid: grid, drag: board.drag, toggleFold: { board.toggleFold(of: columnID) }
                            )
                            .onChange(of: heading.isOpenedByDrag) { _, isOpened in
                                board.drag.noteOpening(of: columnID, isOpened: isOpened)
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
            .background { KanbanSelectionRevealer(columnID: columnID, board: board, proxy: proxy) }
        }
        .modifier(KanbanColumnWidth(columnID: columnID, isFolded: isFolded, grid: grid, drag: board.drag))
        .overlay(alignment: .leading) { KanbanColor.hairline.frame(width: 1).allowsHitTesting(false) }
        .overlay { KanbanColumnMarks(columnID: columnID, count: board.cardCount(in: columnID), isFolded: isFolded, grid: grid, board: board) }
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

/// Name, rule, count and scale of a column, or all of its strip while it is folded.
struct KanbanColumnHead: View {
    let columnID: KanbanColumnID
    let count: Int
    let isStrip: Bool
    let grid: KanbanGrid
    let drag: KanbanDrag
    let toggleFold: () -> Void

    var body: some View {
        if isStrip { strip } else { head }
    }

    private var head: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 1) {
                Text(columnID.title).font(.kanbanBold(15))
                Text(columnID.sourceSummary).font(.kanbanMedium(11)).foregroundStyle(KanbanColor.ash)
            }
            .lineLimit(1)
            .padding(.top, 14)
            KanbanFigure(count: count, limit: columnID.cardLimit, fontSize: grid.figureSize)
                // Not around the figure: a reader may be built anew when the drag ends, and the level would not rise.
                .overlay(alignment: .topLeading) { nextStep }
                .padding(.top, KanbanGrid.figureTop)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, KanbanGrid.cellInset)
        .frame(height: grid.columnHeadHeight)
        .overlay(alignment: .topTrailing) {
            KanbanFoldButton(isFolded: false, columnTitle: columnID.title, toggleFold: toggleFold)
                .padding(.top, 11)
                .padding(.trailing, 4)
        }
        .background(KanbanColor.ink)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spokenCount)
    }

    private var nextStep: some View {
        LazyReorderGroupReader(of: columnID) { group in
            if let limit = columnID.cardLimit, group.isTargeted, group.acceptsHeldItem, drag.sourceColumnID != columnID {
                KanbanFigureNextStep(count: count, limit: limit, fontSize: grid.figureSize)
            }
        }
        .allowsHitTesting(false)
    }

    private var strip: some View {
        let figure = KanbanLettering("\(count)", fontSize: 40)
        return VStack(spacing: 0) {
            KanbanFoldButton(isFolded: true, columnTitle: columnID.title, toggleFold: toggleFold)
                .padding(.top, 11)
            figure.stroke(KanbanColor.bone, lineWidth: 1.25)
                .frame(width: figure.size.width, height: figure.size.height)
                .padding(.top, 18)
            KanbanTurnedTitle(title: columnID.title)
                .padding(.top, 22)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: grid.boardHeight)
        .background(KanbanColor.ink)
        .contentShape(.rect)
        .onTapGesture(perform: toggleFold)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spokenCount)
    }

    private var spokenCount: String {
        columnID.cardLimit.map { "\(columnID.title), \(count) of \($0) cards" } ?? "\(columnID.title), \(count) cards"
    }
}

/// Set from the foot up, as the name on a sheet that is seen from the side.
private struct KanbanTurnedTitle: View {
    let title: String

    var body: some View {
        let lettering = KanbanLettering(title, fontSize: 40)
        lettering.fill(KanbanColor.bone)
            .frame(width: lettering.size.width, height: lettering.size.height)
            .rotationEffect(.degrees(90))
            .frame(width: lettering.size.height, height: lettering.size.width)
            .accessibilityHidden(true)
    }
}

private struct KanbanFoldButton: View {
    let isFolded: Bool
    let columnTitle: String
    let toggleFold: () -> Void

    var body: some View {
        Button(action: toggleFold) {
            Image(systemName: isFolded ? "arrow.left.and.line.vertical.and.arrow.right" : "arrow.right.and.line.vertical.and.arrow.left")
                .font(.system(size: 10, weight: .bold))
                .frame(width: 24, height: 24)
                .contentShape(.rect)
        }
        .buttonStyle(KanbanSignButtonStyle())
        .help(isFolded ? "Unfold \(columnTitle)" : "Fold \(columnTitle)")
        .accessibilityLabel(isFolded ? "Unfold \(columnTitle)" : "Fold \(columnTitle)")
    }
}

/// What a column says while it shows no card.
private struct KanbanEmptyColumn: View {
    let columnID: KanbanColumnID
    let hiddenCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(hiddenCount == 0 ? "Empty" : "None shown").font(.kanbanBold(15))
            Text(hiddenCount == 0 ? "Drag a card here. \(columnID.sourceSummary)." : "The filter hides \(hiddenCount) here.")
                .font(.kanbanMedium(11))
                .foregroundStyle(KanbanColor.ash)
        }
        .padding(KanbanGrid.cellInset)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .overlay(alignment: .top) { KanbanColor.hairline.frame(height: 1) }
    }
}

extension KanbanColumnID {
    /// "From Review only"
    var sourceSummary: String {
        let sources = sourceColumnIDs.sorted()
        if sources.count == 1 { return "From \(sources[0].title) only" }
        return sources.count > 2 ? "From any column" : "From \(sources.map(\.title).joined(separator: ", "))"
    }
}
