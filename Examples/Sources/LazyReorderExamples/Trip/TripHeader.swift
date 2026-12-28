import SwiftUI

/// What the page is, and in one sentence how the trip stands. The upper 52 points lie under the window's title bar, so that
/// only type goes there.
struct TripHeader: View {
    @Bindable var planner: TripPlanner
    let ideasWidth: CGFloat
    let focus: FocusState<TripFocus?>.Binding
    @Environment(\.tripMargin) private var margin

    private static let height: CGFloat = 120

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: TripSpace.line) {
                Text("Four days in Lisbon").font(TripType.pageTitle).foregroundStyle(TripInk.text.color)
                HStack(spacing: TripSpace.group) {
                    HStack(spacing: TripSpace.line) {
                        Text(TripWords.trip(planner.days)).foregroundStyle(TripInk.quietText.color)
                        Text(TripWords.whatIsLeft(of: planner.days)).foregroundStyle(TripInk.text.color)
                    }
                    .font(TripType.body)
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    Toggle("If it rains", isOn: $planner.isRaining)
                        .toggleStyle(TripRainSwitchStyle())
                        .help("Shows what would be out in the rain")
                }
                .frame(height: TripControl.height)
            }
            .padding(.horizontal, margin)
            .padding(.bottom, TripSpace.inset)
            .frame(height: Self.height, alignment: .bottom)
            VStack(alignment: .leading, spacing: TripSpace.part) {
                Text(TripWords.ideas(count: planner.ideas.reduce(0) { $0 + $1.entries.count }))
                    .font(TripType.body)
                    .foregroundStyle(TripInk.quietText.color)
                    .padding(.horizontal, TripSpace.inset)
                TripSearchField(planner: planner, focus: focus)
            }
            .padding(.horizontal, TripSpace.inset)
            .padding(.bottom, TripSpace.inset)
            .frame(width: ideasWidth, height: Self.height, alignment: .bottom)
            .background(TripInk.panel.color)
        }
    }
}

/// What was done last with Undo beside it, or, while an entry is held, what letting go would do or why it can't.
struct TripFooter: View {
    let planner: TripPlanner
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>
    @State private var showsWhatToTry = false
    @Environment(\.tripMargin) private var margin

    var body: some View {
        let reason = notes.refusingGroupID.flatMap(reasons.refusalReason)
        HStack(spacing: TripSpace.control) {
            LastActionText(message: reason ?? notes.sentence ?? planner.lastAction)
                .foregroundStyle((reason == nil ? TripInk.text : TripInk.attention).color)
                .padding(.trailing, TripSpace.line)
            // They belong to what was done last. While an entry is held the sentence is about that one.
            if notes.heldEntryID == nil {
                if planner.undoStack.canUndo { Button("Undo", action: planner.undo).help("Undo the last change (⌘Z)") }
                if planner.undoStack.canRedo { Button("Redo", action: planner.redo).help("Do it again (⇧⌘Z)") }
            }
            Spacer(minLength: TripSpace.control)
            Button("Start over", action: planner.startOver).help("Go back to the trip as it was at the start")
            Button("What to try") { showsWhatToTry = true }
                .popover(isPresented: $showsWhatToTry, arrowEdge: .top) { TripWhatToTry() }
        }
        .buttonStyle(TripButtonStyle())
        .font(TripType.body)
        .padding(.leading, margin)
        // On the edge of the cards above them.
        .padding(.trailing, TripSpace.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: TripControl.height + TripSpace.control * 2)
        .background(TripInk.ground.color)
    }
}

struct TripWhatToTry: View {
    private let lines = [
        "Drag the tile museum into Saturday. The light at the line says when it would start.",
        "Take it once more and look at Monday: it lies in the dark, and says why.",
        "Move the castle behind the sardines, and watch the light of Friday move.",
        "Close Saturday, and drop an idea on its name.",
        "Click a card, then press 3 for the third day, or 0 for the ideas. Option and the arrows move it a step.",
        "Let it rain.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: TripSpace.part) {
            ForEach(lines, id: \.self) { line in Text(line).fixedSize(horizontal: false, vertical: true) }
        }
        .font(TripType.body)
        .foregroundStyle(TripInk.text.color)
        .padding(TripSpace.group)
        .frame(width: 336, alignment: .leading)
        .background(TripInk.panel.color)
    }
}
