import SwiftUI

/// A room in the evening: charcoal with brown in it, bone and ash for words, and two lights. The lamp says "here you can"
/// and is never a color of words. Ember says "this can't wait". Nothing else has a strong color.
enum KanbanColor {
    static let ground = Color(red: 0.090, green: 0.078, blue: 0.071)
    static let groundAtTheTop = Color(red: 0.141, green: 0.118, blue: 0.102)
    static let vessel = Color(red: 0.141, green: 0.124, blue: 0.114)
    /// What a column is filled with, from below. It is lightest near its surface, as if the lamp stood above it.
    static let fill = [
        Color(red: 0.372, green: 0.251, blue: 0.145), Color(red: 0.271, green: 0.188, blue: 0.122), Color(red: 0.239, green: 0.169, blue: 0.116),
    ]
    static let card = Color(red: 0.224, green: 0.200, blue: 0.184)
    static let hoveredCard = Color(red: 0.250, green: 0.224, blue: 0.207)
    /// The light of the room falls on a pinned card, from above. Words of the second rank keep 4.5 to 1 on it.
    static let pinnedCard = [Color(red: 0.290, green: 0.240, blue: 0.190), Color(red: 0.255, green: 0.218, blue: 0.184)]
    /// A locked one lies flat.
    static let lockedCard = Color(red: 0.192, green: 0.174, blue: 0.163)
    static let field = Color(red: 0.063, green: 0.055, blue: 0.051)
    static let control = Color(red: 0.188, green: 0.165, blue: 0.149)

    static let bone = Color(red: 0.945, green: 0.918, blue: 0.871)
    /// Second-rank words: 5.9 to 1 on a card.
    static let ash = Color(red: 0.741, green: 0.698, blue: 0.639)
    static let dark = Color(red: 0.110, green: 0.086, blue: 0.071)
    static let lamp = Color(red: 1.000, green: 0.780, blue: 0.467)
    /// Light enough for small words on a pinned card: 4.5 to 1.
    static let ember = Color(red: 1.000, green: 0.575, blue: 0.440)
}

/// All type of the page: Seravek, a plain letter drawn with a pen in mind, and narrow enough for whole titles in a column.
/// Its Medium is the semibold here, as it has none. A Mac without it gets the system's font.
extension Font {
    /// The name of the board, and nothing else.
    static let kanbanPageTitle = custom("Seravek-Bold", fixedSize: 28)
    /// The name of a column or of the sheet.
    static let kanbanSection = custom("Seravek-Medium", fixedSize: 20)
    /// The sentence at the top, which leads the page by its size alone.
    static let kanbanLead = custom("Seravek", fixedSize: 20)
    /// The one text of a card that is not regular.
    static let kanbanCardTitle = custom("Seravek-Medium", fixedSize: 14)
    static let kanbanText = custom("Seravek", fixedSize: 13)
    /// Who does a card and how far it is, the words in a pill, and signs.
    static let kanbanSmall = custom("Seravek", fixedSize: 12)
    /// Two letters in a circle, a picture rather than a text.
    static let kanbanInitials = custom("Seravek", fixedSize: 11)
    static let kanbanCardInitials = custom("Seravek", fixedSize: 9)
}

/// Every distance of the page. What belongs together is at least twice as near as what does not.
nonisolated enum KanbanSpace {
    /// Between a title and its line, and around a circle in its button.
    static let line: CGFloat = 4
    /// Between things in a row, and around the cards in their column.
    static let near: CGFloat = 8
    /// Between the parts of a card, between two cards, and beside the words of a button.
    static let part: CGFloat = 12
    /// From the edge of a card, a head or a note to its words.
    static let inside: CGFloat = 16
    /// Between a heading and what stands before or under it.
    static let section: CGFloat = 24
    /// Between the areas of the page, and at its sides.
    static let area: CGFloat = 32
    /// The height of a capital letter of a card's title. A sign beside the title stands on the middle of it.
    static let cardTitleCapHeight: CGFloat = 9.3
    /// Put to the height of a line that the font has: 1.3 of the size with it.
    static let betweenWrappedLines: CGFloat = 1
}

extension KanbanColor {
    /// One for each of the team, all as light as the others, so that dark letters are read on each.
    static func person(_ name: String) -> Color {
        let colors = [
            Color(red: 0.914, green: 0.663, blue: 0.588), Color(red: 0.557, green: 0.745, blue: 0.812),
            Color(red: 0.886, green: 0.753, blue: 0.455), Color(red: 0.608, green: 0.769, blue: 0.584),
            Color(red: 0.769, green: 0.671, blue: 0.855),
        ]
        let index = KanbanData.personNames.firstIndex(of: name) ?? PersonPicture<EmptyView>.colorIndex(of: name, colorCount: colors.count)
        return colors[index % colors.count]
    }
}

/// Where everything stands. Only the columns grow with the window.
nonisolated struct KanbanGrid: Equatable {
    /// 24 to the name of the board, its two lines with the controls on the second, 24, the team, and 32 to the columns.
    static let headerHeight: CGFloat = 182
    static let footerHeight: CGFloat = 64
    static let controlHeight: CGFloat = 32
    /// Up to the first card there are 12 more, as between two cards.
    static let columnHeadHeight: CGFloat = 72
    /// A cell reaches up to the next one, so that a card is never held over nothing. What is painted is smaller.
    static let vesselInset = KanbanSpace.line
    static let foldedCellWidth: CGFloat = 48 + 2 * vesselInset
    /// Of a card, from the edge of its cell.
    static let cardInset = vesselInset + KanbanSpace.near
    static let cardSpacing = KanbanSpace.part
    static let vesselCornerRadius: CGFloat = 16
    /// Of all that is in a vessel or on the page: the outer corner less the space between.
    static let cornerRadius: CGFloat = 8
    /// Narrower than that, Backlog starts folded: the columns one works in keep their room.
    static let wideWidth: CGFloat = 1_200

    let pageSize: CGSize
    let foldedCount: Int

    var margin: CGFloat { pageSize.width < 1_000 ? KanbanSpace.section : KanbanSpace.area }
    /// The ground of the first column begins where the words above it do.
    var boardMargin: CGFloat { margin - Self.vesselInset }
    var boardHeight: CGFloat { max(pageSize.height - Self.headerHeight - Self.footerHeight, 200) }

    var cellWidth: CGFloat {
        let openCount = CGFloat(max(KanbanColumnID.allCases.count - foldedCount, 1))
        let room = pageSize.width - 2 * boardMargin - CGFloat(foldedCount) * Self.foldedCellWidth
        // Narrower than that, a title is a tower of words: the board scrolls sideways instead.
        return max((room / openCount * 2).rounded(.down) / 2, 172)
    }

    /// In a narrow column the name of the person has the line for itself.
    var showsSteps: Bool { cellWidth >= 200 }
}
