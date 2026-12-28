import SwiftUI

/// Two stocks and one ink. Vermilion is kept for what is urgent and for what is refused.
enum KanbanColor {
    static let ink = Color(red: 0.063, green: 0.059, blue: 0.051)
    static let bone = Color(red: 0.941, green: 0.918, blue: 0.863)
    static let vermilion = Color(red: 1, green: 0.294, blue: 0.141)
    /// Second-rank words: 6.6 to 1 on ink.
    static let ash = Color(red: 0.627, green: 0.604, blue: 0.549)
    static let hairline = Color(red: 0.25, green: 0.24, blue: 0.215)
}

/// One family, Helvetica Neue, in few sizes that are far apart: 72 and more, 15, 11. A Mac without it gets the system's font.
extension Font {
    static func kanbanBold(_ size: CGFloat) -> Font { .custom("HelveticaNeue-Bold", fixedSize: size) }
    static func kanbanMedium(_ size: CGFloat) -> Font { .custom("HelveticaNeue-Medium", fixedSize: size) }
}

/// The grid: everything on the page takes its place from here. The type grows with the window, as on a larger sheet.
struct KanbanGrid: Equatable {
    /// The type of a cell stands this far from the hairline beside it.
    static let cellInset: CGFloat = 10
    /// Of the type, from the edge of the window. The hairline of the first cell is an inset further out.
    static let margin: CGFloat = 24
    static let foldedCellWidth: CGFloat = 52
    static let footerHeight: CGFloat = 34

    let pageSize: CGSize
    let foldedCount: Int

    var titleSize: CGFloat { min(pageSize.width * 0.084, pageSize.height * 0.125).rounded() }
    /// Down to the foot of the title.
    var titleBottom: CGFloat { (22 + KanbanLettering.capHeight(ofSize: titleSize)).rounded() }
    var headerHeight: CGFloat { titleBottom + 57 }
    var boardHeight: CGFloat { max(pageSize.height - headerHeight - Self.footerHeight, 200) }

    var boardMargin: CGFloat { Self.margin - Self.cellInset }

    var cellWidth: CGFloat {
        let openCount = CGFloat(max(KanbanColumnID.allCases.count - foldedCount, 1))
        let room = pageSize.width - 2 * boardMargin - CGFloat(foldedCount) * Self.foldedCellWidth
        // Narrower than that, a title is three words high: the board scrolls sideways instead.
        return max((room / openCount).rounded(.down), 152)
    }

    var figureSize: CGFloat { min((cellWidth - 2 * Self.cellInset) * 0.86, pageSize.height * 0.22).rounded() }
    var figureHeight: CGFloat { KanbanLettering.capHeight(ofSize: figureSize) }
    static let figureTop: CGFloat = 59
    /// From here down the board is kept clear of the held card while a column gives its reason at the foot: the height
    /// of the reason, and what the turned sheet and its shadow reach further down than the card.
    var footTop: CGFloat { boardHeight - 134 }
    var columnHeadHeight: CGFloat { (Self.figureTop + figureHeight + 16).rounded() }
}
