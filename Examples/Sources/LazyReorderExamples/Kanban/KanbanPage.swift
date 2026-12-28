import AppKit
import LazyReorder
import SwiftUI

/// A team's board: six columns side by side, each a list of its own, in one container.
struct KanbanPage: View {
    @State private var board = KanbanBoard()
    @State private var isHelpShown = false
    @FocusState private var focus: KanbanFocus?

    var body: some View {
        GeometryReader { page in
            let grid = KanbanGrid(pageSize: page.size, foldedCount: board.foldedColumnIDs.count)
            VStack(spacing: 0) {
                KanbanHeader(board: board, grid: grid, focus: $focus)
                    .frame(height: KanbanGrid.headerHeight, alignment: .top)
                columns(grid)
                    .frame(height: grid.boardHeight)
                    // The held card lies over the words above and below.
                    .zIndex(1)
                KanbanFooter(board: board, grid: grid, isHelpShown: $isHelpShown)
                    .frame(height: KanbanGrid.footerHeight)
            }
            .onChange(of: page.size.width < KanbanGrid.wideWidth, initial: true) { _, isNarrow in board.isNarrow = isNarrow }
            .overlay { if isHelpShown { KanbanHelp {
                isHelpShown = false
                // The sheet had the keyboard. Without this the arrows would do nothing after it.
                focus = .board
            } } }
        }
        .background { LinearGradient(colors: [KanbanColor.groundAtTheTop, KanbanColor.ground], startPoint: .top, endPoint: .bottom) }
        .foregroundStyle(KanbanColor.bone)
        .undoShortcuts(
            undo: board.canUndo ? { board.undo() } : nil, redo: board.canRedo ? { board.redo() } : nil,
            isEditingText: focus == .search
        )
    }

    /// Wider than the window when all columns are open in a small one: then the board scrolls sideways.
    private func columns(_ grid: KanbanGrid) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(KanbanColumnID.allCases, id: \.self) { columnID in
                        KanbanColumnView(columnID: columnID, board: board, grid: grid, focusBoard: { focus = .board })
                    }
                }
                .padding(.horizontal, grid.boardMargin)
            }
            .scrollIndicators(.never)
            .background { KanbanColumnRevealer(board: board, proxy: proxy) }
        }
        .overlay(alignment: .topLeading) { KanbanRefusalNote(board: board, boardSize: CGSize(width: grid.pageSize.width, height: grid.boardHeight)) }
        // Around the scroll view, so that the held card is cut off at no edge of the board.
        .lazyReorderContainer(for: KanbanCard.self, in: KanbanColumnID.allCases, isEnabled: !board.isReadOnly) { move in
            board.drop(move)
        } allowsMove: { card, move in
            board.allowsMove(card, move)
        } onDragChange: { drag in
            board.drag.follow(drag, on: board)
        } preview: { card, rowPicture in
            KanbanHeldCard(rowPicture: rowPicture, isPinned: card.isPinned, drag: board.drag)
                // Read by the note beside the card alone.
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(KanbanBoardSpace())) } action: { board.drag.heldCardFrame = $0 }
        } dropLine: { line in
            // It lies over the held card, which is lit too: the dark around it keeps the two apart.
            Capsule().fill(KanbanColor.lamp).frame(width: line.length, height: 4)
                .background { Capsule().stroke(KanbanColor.dark, lineWidth: 4) }
        }
        .lazyReorderStyle(
            dropLineThickness: 4, heldRowOpacityInList: 0.3, targetedGroupBackgroundColor: .clear,
            dropPulseColor: KanbanColor.lamp, dropPulseCornerRadius: KanbanGrid.cornerRadius
        )
        // Sooner than the usual second: a card on its way to another column is across a strip in less time than this.
        .lazyReorderHeadingBehavior(opensGroupAfter: .milliseconds(600))
        .coordinateSpace(.named(KanbanBoardSpace()))
        .focusable()
        .focused($focus, equals: .board)
        .focusEffectDisabled()
        .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow], phases: [.down, .repeat], action: press)
        .environment(\.isKanbanBoardFocused, focus == .board)
        .onChange(of: focus) { _, focus in
            // Who comes here with a key sees where they are. A click has said it already.
            if focus == .board, board.selectedCardID == nil, NSApp.currentEvent?.type == .keyDown { board.selectCard(stepsDown: 0) }
        }
    }

    /// The arrows select, with Option they move the selected card.
    private func press(_ press: KeyPress) -> KeyPress.Result {
        let movesCard = press.modifiers.contains(.option)
        switch press.key {
        case .upArrow, .downArrow:
            let steps = press.key == .upArrow ? -1 : 1
            if movesCard { board.moveSelectedCard(stepsDown: steps) } else { board.selectCard(stepsDown: steps) }
        default:
            let columns = press.key == .leftArrow ? -1 : 1
            if movesCard { board.moveSelectedCard(columnsForward: columns) } else { board.selectCard(columnsForward: columns) }
        }
        return .handled
    }
}

enum KanbanFocus { case search, board }

/// The board from its upper left corner, for where the held card is.
nonisolated private struct KanbanBoardSpace: Hashable {}

extension EnvironmentValues {
    /// Whether the arrow keys reach the board now.
    @Entry var isKanbanBoardFocused = false
}

/// Brings a column into view that reaches past the edge of the window: a folded one that a held card has opened, or the
/// one a key has selected a card in.
private struct KanbanColumnRevealer: View {
    let board: KanbanBoard
    let proxy: ScrollViewProxy

    var body: some View {
        Color.clear
            .onChange(of: board.drag.openedColumnIDs) { before, now in reveal(now.subtracting(before).first) }
            .onChange(of: board.keySelection?.columnID) { _, columnID in reveal(columnID) }
    }

    private func reveal(_ columnID: KanbanColumnID?) {
        // Once the column has its new width.
        if let columnID { Task { proxy.scrollTo(columnID) } }
    }
}
