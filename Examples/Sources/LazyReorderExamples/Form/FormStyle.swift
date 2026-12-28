import SwiftUI

/// A workshop in the evening: an aubergine room, soft surfaces, and light the color of bone. The strong colors belong to
/// the kinds of questions alone, in small amounts. What the tool itself says, such as the place of a drop, is bone.
enum FormColor {
    static let ground = Color(red: 0.157, green: 0.071, blue: 0.176)
    /// The panels beside the form, and what is typed into.
    static let recess = Color(red: 0.118, green: 0.047, blue: 0.135)
    /// A block at rest, and a button.
    static let surface = Color(red: 0.235, green: 0.125, blue: 0.259)
    /// The same under the pointer, or while one works in it.
    static let litSurface = Color(red: 0.286, green: 0.161, blue: 0.314)
    static let edge = Color(red: 0.373, green: 0.231, blue: 0.404)
    static let bone = Color(red: 0.988, green: 0.937, blue: 0.867)
    static let quiet = Color(red: 0.788, green: 0.682, blue: 0.788)
    /// Words that ask for somebody to do something.
    static let needsYou = FormBlockKind.choice.paint.face
    static let ink = Color(red: 0.165, green: 0.055, blue: 0.184)
}

/// The two sides of a sign that are seen: its face, and below it the side that is in the shade.
struct FormPaint {
    let face: Color
    let shade: Color
}

extension FormBlockKind {
    /// What asks is painted. What only tells something is bare wood.
    var paint: FormPaint {
        switch self {
        case .shortText: FormPaint(face: Color(red: 1, green: 0.471, blue: 0.365), shade: Color(red: 0.737, green: 0.259, blue: 0.188))
        case .choice: FormPaint(face: Color(red: 0.996, green: 0.757, blue: 0.318), shade: Color(red: 0.757, green: 0.518, blue: 0.129))
        case .date: FormPaint(face: Color(red: 0.373, green: 0.788, blue: 0.549), shade: Color(red: 0.180, green: 0.545, blue: 0.357))
        case .longText: FormPaint(face: Color(red: 0.443, green: 0.741, blue: 0.984), shade: Color(red: 0.204, green: 0.490, blue: 0.737))
        case .rating: FormPaint(face: Color(red: 0.988, green: 0.612, blue: 0.773), shade: Color(red: 0.753, green: 0.349, blue: 0.545))
        case .picture, .statement, .welcome, .consent:
            FormPaint(face: Color(red: 0.902, green: 0.800, blue: 0.639), shade: Color(red: 0.655, green: 0.541, blue: 0.376))
        }
    }

    /// The ground behind the sign: the same color in the evening.
    var tint: Color {
        switch self {
        case .shortText: Color(red: 0.490, green: 0.196, blue: 0.231)
        case .choice: Color(red: 0.478, green: 0.322, blue: 0.137)
        case .date: Color(red: 0.137, green: 0.373, blue: 0.314)
        case .longText: Color(red: 0.180, green: 0.306, blue: 0.518)
        case .rating: Color(red: 0.478, green: 0.216, blue: 0.392)
        case .picture, .statement, .welcome, .consent: Color(red: 0.376, green: 0.306, blue: 0.325)
        }
    }
}

extension Font {
    /// One round face, five sizes and two weights. Semibold is the one text of a card that is read first.
    static let formTitle = form(28, .semibold)
    static let formSection = form(20, .semibold)
    static let formQuestion = form(15, .semibold)
    /// The same where the column is narrow.
    static let formNarrowQuestion = form(14, .semibold)
    static let formText = form(13, .regular)

    private static func form(_ size: CGFloat, _ weight: Weight) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

extension View {
    /// More air between the lines of what is only read. A text field knows no line height, so the texts of a block that can
    /// be edited keep that of the font: they would jump when they get the keyboard.
    func formWrappedText() -> some View { lineHeight(.multiple(factor: 1.3)).fixedSize(horizontal: false, vertical: true) }
}

/// All distances of the page. What belongs together is nearer than what does not, by double at least.
enum FormSpace {
    /// A title and the line that goes with it.
    static let line: CGFloat = 4
    /// A sign and its words, or two buttons.
    static let word: CGFloat = 8
    /// The parts of a block, and one block and the next.
    static let part: CGFloat = 12
    /// Around what is in a block, on all sides.
    static let inset: CGFloat = 16
    /// A section and the one before, and the margin of a small window.
    static let section: CGFloat = 24
    /// The columns, and the margin of the page.
    static let area: CGFloat = 32
    /// From the edge of a surface to its text: the side with the sign hangs left of it, and headings stand on it too.
    static let textEdge: CGFloat = 48
}

enum FormSize {
    static let control: CGFloat = 32
    static let smallButton: CGFloat = 24
    static let sign: CGFloat = 20
    /// The colored side of a block, by which it is dragged.
    static let blockSide: CGFloat = 32
    /// Of a surface, and of a small thing on one.
    static let corner: CGFloat = 8
    static let smallCorner: CGFloat = 4
    /// Below the lists, where the page tells what happened.
    static let message: CGFloat = 56
    /// The heading of a column with the space below it: what stands beside a list begins there.
    static let heading: CGFloat = 56
    /// At the right end of the title of a block, for its buttons.
    static let roomForOneButton: CGFloat = 32
    static let roomForTwoButtons: CGFloat = 64
    /// The line around the selected block, inside its edge.
    static let outline: CGFloat = 1.5
}

/// The columns of the page by its width.
struct FormColumns {
    let margin: CGFloat
    let bankWidth: CGFloat
    let formWidth: CGFloat
    let visitorWidth: CGFloat

    init(pageWidth: CGFloat) {
        margin = pageWidth < 960 ? FormSpace.section : FormSpace.area
        let width = pageWidth - 2 * margin - 2 * FormSpace.area
        // A line of text gets no longer than one likes to read.
        formWidth = min(width * 0.46, 680).rounded()
        bankWidth = ((width - formWidth) / 2).rounded()
        visitorWidth = width - formWidth - bankWidth
    }
}
