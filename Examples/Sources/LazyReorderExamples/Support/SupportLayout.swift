import SwiftUI

/// The distances of the page. What belongs together is nearer than what does not, by at least double.
enum SupportSpace {
    /// Between a title and its line.
    static let line: CGFloat = 4
    /// Between things of one kind in a row, and beside the words of a row in a card.
    static let word: CGFloat = 8
    /// Between the parts of a card, and between cards.
    static let part: CGFloat = 12
    /// Inside a card, on all four sides, and between a heading and what it is about.
    static let card: CGFloat = 16
    /// The page's margin where the page is narrow.
    static let narrowMargin: CGFloat = 24
    /// The page's margin, and between the queue and the people.
    static let area: CGFloat = 32
}

/// The corners of the page: one for all that is as high as a line or a control, one for cards.
enum SupportCorner {
    static let control: CGFloat = 8
    static let card: CGFloat = 16
}

/// The sizes of drawn things that are used in more than one place.
enum SupportSize {
    static let control: CGFloat = 32
    /// A title and the sentence below it.
    static let heading: CGFloat = 60
    /// Where the queue goes on below, its last points fade out.
    static let fade: CGFloat = 24
}

/// The measures of the page, worked out once from its size.
///
/// The words of the queue stand on one edge, at the margin. The ground of a row, of a field and of a button reaches out
/// by the padding of a card, on both sides, and they all end on one edge too.
struct SupportPageLayout: Equatable {
    let isNarrow: Bool
    let margin: CGFloat
    /// From the left edge of the page to the first words. In a wide window more than the margin: the page stands in the
    /// middle, as wide as one can read.
    let leadingSpace: CGFloat
    let queueWordsWidth: CGFloat
    let cardSize: CGSize

    private static let personCount: CGFloat = 5

    init(size: CGSize) {
        isNarrow = size.width < 1_000
        margin = isNarrow ? SupportSpace.narrowMargin : SupportSpace.area
        queueWordsWidth = min(max(size.width * 0.34, 296), 520).rounded()
        let room = size.width - 2 * margin - queueWordsWidth - SupportSpace.area
        let cardWidth = min(room, 824)
        leadingSpace = margin + ((room - cardWidth) / 2).rounded(.down)
        let heightOfCards = size.height - 2 * margin - SupportSize.heading - SupportSpace.card
        let cardHeight = (heightOfCards - SupportSpace.part * (Self.personCount - 1)) / Self.personCount
        cardSize = CGSize(width: cardWidth, height: min(cardHeight.rounded(.down), 152))
    }

    /// The queue with the grounds of its rows.
    var queueWidth: CGFloat { queueWordsWidth + 2 * SupportSpace.card }
}

/// The measures of a person's card, worked out once from its size and not in each row.
struct SupportCardLayout: Equatable {
    let size: CGSize
    let isNarrow: Bool
    /// The person, at the left of the card. Their requests have the rest.
    let personWidth: CGFloat
    let showsCustomers: Bool
    let circleSize: CGFloat
    /// Above the words of a row, in the row.
    let airInRow: CGFloat
    /// Such that the first request stands on one baseline with the name of the person.
    let marginAboveRows: CGFloat

    static let rowHeight: CGFloat = 24
    static let marginBesideRows = SupportSpace.word
    /// Of Avenir Next, for a size of 1. A line has its baseline at 1.
    private static let lineHeight: CGFloat = 1.366

    init(size: CGSize, isNarrow: Bool) {
        self.size = size
        self.isNarrow = isNarrow
        let wordsWidth = size.width - 2 * SupportSpace.card - SupportSpace.card
        personWidth = (wordsWidth * 0.42).rounded() + SupportSpace.card + SupportSpace.word
        showsCustomers = wordsWidth * 0.58 >= 400
        circleSize = size.height >= 150 ? 48 : size.height >= 120 ? 40 : 32

        let nameSize: CGFloat = isNarrow ? 14 : 15, topicSize: CGFloat = isNarrow ? 12 : 13, textSize: CGFloat = 13
        let nameAndTopicsHeight = (nameSize + topicSize) * Self.lineHeight + SupportSpace.line
        let nameBaseline = SupportSpace.card + max(circleSize - nameAndTopicsHeight, 0) / 2 + nameSize
        airInRow = (Self.rowHeight - textSize * Self.lineHeight) / 2
        marginAboveRows = nameBaseline - textSize - airInRow
    }

    /// The room for the words of a row.
    var rowWordsWidth: CGFloat { size.width - personWidth - SupportSpace.word - SupportSpace.card }
    /// How many whole rows there is room for, with the padding of the card below the words of the last one.
    var wholeRowCount: Int { Int((size.height - marginAboveRows - SupportSpace.part + airInRow) / Self.rowHeight) }
    /// How many rows are seen. Where not all fit in, the place of the last one says how many more there are.
    func seenRowCount(of rowCount: Int) -> Int { rowCount > wholeRowCount ? wholeRowCount - 1 : wholeRowCount }
    /// What lies below the rows that are seen.
    func marginBelowRows(of rowCount: Int) -> CGFloat { size.height - marginAboveRows - CGFloat(seenRowCount(of: rowCount)) * Self.rowHeight }
    var barHeight: CGFloat { size.height >= 120 ? 8 : 4 }
}
