import SwiftUI

/// The name of the city and the trip in one sentence, whose numbers follow each move. The upper 52 points lie under the
/// window's title bar, so that only type goes there.
struct TripHeader: View {
    @Bindable var planner: TripPlanner
    let ideasWidth: CGFloat
    let focus: FocusState<TripFocus?>.Binding
    @State private var showsWhatToTry = false

    static let height: CGFloat = 156

    var body: some View {
        HStack(spacing: 0) {
            trip.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            ideas.frame(width: ideasWidth).frame(maxHeight: .infinity).background(TripInk.deep.color)
        }
        .foregroundStyle(TripInk.paper.color)
        .frame(height: Self.height)
    }

    private var trip: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                // Its serif begins right of the L's own edge: moved so that the letter stands on the margin.
                Text("Lisbon").font(TripType.light(92)).fixedSize().padding(.leading, -4)
                Text("9 to 12 April 2027").font(TripType.text(14, .semibold)).foregroundStyle(TripInk.quiet.color)
            }
            .frame(height: 104, alignment: .bottom)
            HStack(alignment: .firstTextBaseline) {
                Text(sentence).font(TripType.text(13.5, .semibold)).lineLimit(1).help(sentence)
                Spacer(minLength: 16)
                Toggle("If it rains", isOn: $planner.isRaining)
                    .toggleStyle(TripSwitchStyle())
                    .help("Shows which entries are out in the rain")
            }
            .padding(.top, 14)
        }
        .padding(.leading, TripRowLayout.margin)
        .padding(.trailing, TripRowLayout.margin)
    }

    private var ideas: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                TripIconButton(title: "Undo", symbol: "arrow.uturn.backward", action: planner.undo).disabled(!planner.undoStack.canUndo)
                TripIconButton(title: "Redo", symbol: "arrow.uturn.forward", action: planner.redo).disabled(!planner.undoStack.canRedo)
                Spacer(minLength: 4)
                Button("Start over", action: planner.startOver).buttonStyle(TripButtonStyle())
                Button("What to try") { showsWhatToTry = true }
                    .buttonStyle(TripButtonStyle())
                    .popover(isPresented: $showsWhatToTry, arrowEdge: .bottom) { TripWhatToTry() }
            }
            .padding(.top, 56)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .bold)).foregroundStyle(TripInk.quiet.color)
                TextField("Search the ideas", text: Binding { planner.search } set: { planner.find($0) })
                    .textFieldStyle(.plain)
                    .font(TripType.text(14))
                    .focused(focus, equals: .search)
                    .onExitCommand { planner.find("") }
            }
            .frame(height: 34)
            .overlay(alignment: .bottom) {
                Rectangle().fill((focus.wrappedValue == .search ? TripInk.tram : TripInk.line).color).frame(height: focus.wrappedValue == .search ? 2 : 1)
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 16)
    }

    private var sentence: String {
        let planned = planner.days.flatMap(\.entries), all = planner.groups.flatMap(\.entries)
        let walking = planner.days.compactMap { group in group.day.map { TripSchedule(entries: group.entries, day: $0).minutesOnFoot } }.reduce(0, +)
        return "\(planned.count) of \(all.count) planned, €\(planned.reduce(0) { $0 + $1.price }) each, \(TripTime.lengthText(minutes: walking)) on foot"
    }
}

/// What was done last, why a held entry is refused, and what the keys do.
struct TripFooter: View {
    let planner: TripPlanner
    let notes: TripDragNotes
    let reasons: RefusalReasons<TripGroup.ID>

    var body: some View {
        HStack {
            // The words on the heading can lie under the ticket in the hand, those down here never do.
            LastActionText(message: notes.refusingGroupID.flatMap(reasons.refusalReason) ?? planner.lastAction)
                .font(TripType.text(12.5, .semibold))
                .foregroundStyle(TripInk.paper.color)
            Spacer(minLength: 24)
            Text("Keys: 1 to 4 for a day, 0 for the ideas").font(TripType.text(12)).foregroundStyle(TripInk.quiet.color).fixedSize()
        }
        .padding(.horizontal, TripRowLayout.margin)
        .frame(height: 38)
        .background(TripInk.ground.color)
    }
}

struct TripWhatToTry: View {
    private let lines = [
        "Drag the tile museum into Saturday. The line says when it would start.",
        "Hold it over Monday: the day says why it won't have it.",
        "Move the castle behind the sardines, and watch the light of Friday move.",
        "Close Saturday, and drop an idea on its name.",
        "Click an entry, then press 3. Option and the arrows move it a step.",
        "Let it rain.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(lines, id: \.self) { line in Text(line).fixedSize(horizontal: false, vertical: true) }
        }
        .font(TripType.text(13.5))
        .foregroundStyle(TripInk.paper.color)
        .padding(20)
        .frame(width: 320, alignment: .leading)
        .background(TripInk.ground.color)
    }
}

private struct TripButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TripType.text(12.5, .bold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle((configuration.isPressed ? TripInk.deep : TripInk.paper).color)
            .padding(.horizontal, 9)
            .frame(minWidth: 30, minHeight: 28)
            .background(configuration.isPressed ? TripInk.tram.color : TripInk.line.color.opacity(isHovered && isEnabled ? 1 : 0.45))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}

private struct TripIconButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: symbol) }
            .buttonStyle(TripButtonStyle())
            .accessibilityLabel(title)
            .help(title)
    }
}

/// A switch whose knob is the sun, and behind a cloud when it rains.
private struct TripSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                configuration.label.font(TripType.text(12.5, .bold))
                Capsule()
                    .fill(configuration.isOn ? TripInk.cobalt.color : TripInk.line.color)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill((configuration.isOn ? TripInk.glaze : TripInk.tram).color).padding(3)
                    }
                    .frame(width: 36, height: 20)
            }
            .fixedSize()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "on" : "off")
    }
}
