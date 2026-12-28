import AppKit
import SwiftUI

/// The colors of a desk in the evening: a deep, warm blue, and two that mean something. The light of the lamp says
/// "here", around what is selected and where an issue may go, never as the color of words. Coral says "this needs you" or "not here".
enum SprintColor {
    static let ground = Color(red: 0.090, green: 0.137, blue: 0.247)
    /// What the lamp makes of the ground right under it.
    static let glow = Color(red: 0.314, green: 0.282, blue: 0.353)
    /// The drawer at the right with what is not planned yet.
    static let drawer = Color(red: 0.063, green: 0.098, blue: 0.188)
    static let card = Color(red: 0.145, green: 0.200, blue: 0.333)
    static let raisedCard = Color(red: 0.192, green: 0.255, blue: 0.408)
    /// The empty part of a bar, and of a text field.
    static let well = Color(red: 0.039, green: 0.067, blue: 0.141)
    static let text = Color(red: 0.961, green: 0.937, blue: 0.886)
    static let quietText = Color(red: 0.706, green: 0.745, blue: 0.839)
    static let lamp = Color(red: 1, green: 0.906, blue: 0.710)
    static let attention = Color(red: 1, green: 0.624, blue: 0.506)
    static let attentionGround = Color(red: 0.255, green: 0.165, blue: 0.243)
    /// Words on the bright colors.
    static let ink = Color(red: 0.071, green: 0.106, blue: 0.200)

    static func epic(_ epic: SprintEpic) -> Color {
        switch epic {
        case .offline: Color(red: 0.482, green: 0.792, blue: 0.851)
        case .gates: Color(red: 0.929, green: 0.757, blue: 0.443)
        case .timetables: Color(red: 0.600, green: 0.816, blue: 0.565)
        case .refunds: Color(red: 0.776, green: 0.682, blue: 0.945)
        }
    }

    /// Darker than those of the epics, so that nobody takes a person for one.
    static func person(_ name: String) -> Color {
        switch SprintPlan.team.firstIndex(of: name) {
        case 0: Color(red: 0.659, green: 0.290, blue: 0.392)
        case 1: Color(red: 0.180, green: 0.459, blue: 0.529)
        case 2: Color(red: 0.612, green: 0.373, blue: 0.196)
        case 3: Color(red: 0.443, green: 0.345, blue: 0.706)
        case 4: Color(red: 0.247, green: 0.471, blue: 0.325)
        default: Color(red: 0.282, green: 0.408, blue: 0.690)
        }
    }
}

/// The distances of the page, each with what it is for. There are no others: a view names one of these.
nonisolated enum SprintSpace {
    /// Between a title and the line under it.
    static let line: CGFloat = 4
    /// Between two things that are read as one, side by side.
    static let pair: CGFloat = 8
    /// Between two cards, and between the parts of one.
    static let cards: CGFloat = 12
    /// From the edge of a surface to what is in it, but at the left: see `beforeText`.
    static let inset: CGFloat = 16
    /// From a heading in a list to what stood before it, and the margin of a narrow page.
    static let section: CGFloat = 24
    /// Between the areas of the page, before each sprint, and the margin of the page.
    static let area: CGFloat = 32

    /// The part of the space between two cards that each of them has above and below it.
    static let halfCards = cards / 2
    /// From the left edge of a surface to its text. In the middle of it stands a grip or a dot, 8 wide: so it has the space
    /// of a pair on both sides.
    static let beforeText = 3 * pair
}

/// How round things are: what is pressed, what is taken in the hand, and what holds either.
nonisolated enum SprintCorner {
    static let control: CGFloat = 8
    static let card: CGFloat = 12
    static let panel: CGFloat = 16
}

/// All type of the page: a bookish serif for its title and the names of its chapters, a clear and round one for all that
/// is worked with. On a card the title alone is semibold. Both come with macOS; without them the system's own takes their
/// place. Their own line height is 1.37 of the size, so text that wraps needs no more.
enum SprintType {
    static let title = Font.custom("IowanOldStyle-Bold", fixedSize: 28)
    static let section = Font.custom("IowanOldStyle-Roman", fixedSize: 20)
    static let cardTitle = Font.custom("AvenirNext-DemiBold", fixedSize: 15)
    static let sentence = Font.custom("AvenirNext-Regular", fixedSize: 15)
    static let text = Font.custom("AvenirNext-Regular", fixedSize: 13).monospacedDigit()
    static let small = Font.custom("AvenirNext-Regular", fixedSize: 12).monospacedDigit()
    static let symbol = Font.system(size: 12)
    /// In a circle, the one place where letters are smaller.
    static func initials(inCircleOf size: CGFloat) -> Font { .custom("AvenirNext-DemiBold", fixedSize: size * 0.4) }
}

/// Where the parts of the page stand.
struct SprintLayout {
    let pageSize: CGSize
    let margin: CGFloat
    let sprintList: CGRect
    let drawer: CGRect
    let backlogList: CGRect

    /// Only words above this: the window's title bar lies there.
    static let titleBarHeight: CGFloat = 52
    /// Of all controls, and of the lines they stand in.
    static let controlHeight: CGFloat = 32
    static let headerHeight = titleBarHeight + SprintSpace.line + 2 * controlHeight
    static let noteBarHeight = controlHeight + 2 * SprintSpace.cards
    /// Wider than this a title and its points are too far from each other to be read as one line.
    static let maximumContentWidth: CGFloat = 1_264

    init(pageSize: CGSize) {
        self.pageSize = pageSize
        let isNarrow = pageSize.width < 1_000
        margin = max(isNarrow ? SprintSpace.section : SprintSpace.area, ((pageSize.width - Self.maximumContentWidth) / 2).rounded())
        let gutter = isNarrow ? SprintSpace.inset : SprintSpace.section
        let bottom = max(pageSize.height - Self.noteBarHeight, Self.headerHeight + SprintSpace.area)
        let cardsWidth = max(pageSize.width - 2 * margin - 2 * gutter, 0)
        // The last line of the header has air of its own under its words: with it, this is the space between two areas.
        let drawerY = Self.headerHeight + SprintSpace.section
        // Each heading of a sprint brings the space above it along. So the name of the first one stands beside that of the drawer.
        let listY = drawerY + SprintSpace.inset - SprintSpace.area
        sprintList = CGRect(x: margin, y: listY, width: (cardsWidth * 0.53).rounded(), height: bottom - listY)
        let drawerX = sprintList.maxX + gutter
        drawer = CGRect(x: drawerX, y: drawerY, width: max(pageSize.width - drawerX, 0), height: bottom - drawerY)
        let backlogY = drawerY + SprintSpace.inset + Self.controlHeight
        backlogList = CGRect(x: drawerX + gutter, y: backlogY, width: cardsWidth - sprintList.width, height: max(bottom - backlogY, 0))
    }
}

/// The desk with the light of its lamp, and the drawer at the right.
struct SprintDesk: View {
    let layout: SprintLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            SprintColor.ground
            // It ends above the lists: the headings that stay in view there have the plain ground behind them.
            RadialGradient(colors: [SprintColor.glow, SprintColor.ground], center: UnitPoint(x: 0.22, y: -0.9), startRadius: 40, endRadius: 225)
                .frame(height: SprintLayout.headerHeight)
            UnevenRoundedRectangle(topLeadingRadius: SprintCorner.panel, bottomLeadingRadius: SprintCorner.panel)
                .fill(SprintColor.drawer)
                .frame(width: layout.drawer.width, height: layout.drawer.height)
                .offset(x: layout.drawer.minX, y: layout.drawer.minY)
        }
        .accessibilityHidden(true)
    }
}

extension View {
    /// The two edges of the text on a surface, the same in all of them.
    func sprintTextInsets() -> some View { padding(.leading, SprintSpace.beforeText).padding(.trailing, SprintSpace.inset) }

    /// A grip, a dot or a symbol in the middle of the space before a text. The text stays on its edge.
    func sprintHangingMark<Mark: View>(at alignment: VerticalAlignment = .center, @ViewBuilder _ mark: () -> Mark) -> some View {
        overlay(alignment: Alignment(horizontal: .leading, vertical: alignment)) {
            mark().frame(width: SprintSpace.beforeText).alignmentGuide(.leading) { $0.width }
        }
    }
}

/// A person as a colored circle with the initials. The name is always beside it.
struct SprintPersonCircle: View {
    let name: String
    let size: CGFloat

    var body: some View {
        PersonPicture(name: name) { initials in
            Text(initials)
                .font(SprintType.initials(inCircleOf: size))
                .foregroundStyle(SprintColor.text)
                .frame(width: size, height: size)
                .background(SprintColor.person(name), in: Circle())
        }
    }
}

/// A word on a soft ground. `isFilled`: it is on, or the one thing to do.
struct SprintButtonStyle: ButtonStyle {
    var isFilled = false

    func makeBody(configuration: Configuration) -> some View { Label(configuration: configuration, isFilled: isFilled) }

    private struct Label: View {
        let configuration: Configuration
        let isFilled: Bool
        @State private var isHovered = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let isBright = isFilled || configuration.isPressed, shape = RoundedRectangle(cornerRadius: SprintCorner.control)
            configuration.label
                .font(SprintType.text)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(isBright ? SprintColor.ink : SprintColor.text)
                // As in a card: at the end of a line, its word stands on the edge of the text.
                .padding(.horizontal, SprintSpace.inset)
                .frame(height: SprintLayout.controlHeight)
                .background(isBright ? SprintColor.lamp : isHovered && isEnabled ? SprintColor.raisedCard : SprintColor.card, in: shape)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(shape)
                .onHover { isHovered = $0 }
        }
    }
}

extension Text {
    /// The sign of a word that can be clicked, while the pointer is on it. At rest it would stand on every card, and be the
    /// busiest mark of the page.
    func sprintClickableUnderline(isHovered: Bool) -> Text { underline(isHovered, pattern: .dot, color: SprintColor.quietText) }
}

extension View {
    /// A ring around a control that was reached with the keyboard: a click needs none, and the first control, which the
    /// window chooses by itself, would look as if it was selected. The page turns the system's off, as that would lie around both lists.
    func sprintFocusRing(cornerRadius: CGFloat = SprintCorner.control) -> some View { modifier(SprintFocusRing(cornerRadius: cornerRadius)) }
}

private struct SprintFocusRing: ViewModifier {
    let cornerRadius: CGFloat
    @FocusState private var isFocused: Bool
    @State private var wasReachedByKey = false

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .focusEffectDisabled()
            .onChange(of: isFocused) { wasReachedByKey = isFocused && NSApp.currentEvent?.type == .keyDown }
            .overlay {
                if wasReachedByKey { RoundedRectangle(cornerRadius: cornerRadius + SprintSpace.line).stroke(SprintColor.lamp, lineWidth: 2).padding(-SprintSpace.line) }
            }
    }
}
