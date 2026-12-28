import SwiftUI

/// The search field and the topics. A topic is a tab: the line under it says which one is on.
struct SupportFilterBar: View {
    static let height: CGFloat = 40
    @Bindable var desk: SupportDeskModel
    let isSearching: FocusState<Bool>.Binding
    let endSearch: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            searchField.frame(maxWidth: 260)
            Spacer(minLength: 12)
            tab("All", topic: nil)
            ForEach(SupportTopic.allCases) { topic in tab(topic.title, topic: topic) }
        }
        .padding(.leading, SupportBoard.margin)
        // The last word ends where the columns end, not the space around it.
        .padding(.trailing, SupportBoard.margin - SupportTopicTab.margin)
        .frame(height: Self.height)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11, weight: .bold)).foregroundStyle(SupportPaint.dimWhite.color).accessibilityHidden(true)
            TextField("", text: $desk.filter.text)
                .textFieldStyle(.plain)
                .font(SupportFont.medium(14))
                .foregroundStyle(SupportPaint.warmWhite.color)
                .focused(isSearching)
                .onSubmit(endSearch)
                .onExitCommand {
                    desk.filter.text = ""
                    endSearch()
                }
                .accessibilityLabel("Search")
                .background(alignment: .leading) {
                    if desk.filter.text.isEmpty {
                        Text("Search").font(SupportFont.medium(14)).foregroundStyle(SupportPaint.dimWhite.color).accessibilityHidden(true)
                    }
                }
            if !desk.filter.text.isEmpty {
                Button { desk.filter.text = "" } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)) }
                    .buttonStyle(.plain).foregroundStyle(SupportPaint.dimWhite.color).help("Clear the search").accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(SupportPaint.rail.color)
        .border((isSearching.wrappedValue ? SupportPaint.signal : .flap).color, width: 1)
        .contentShape(.rect)
        .onTapGesture { isSearching.wrappedValue = true }
        .help("Number, subject or customer")
    }

    private func tab(_ title: String, topic: SupportTopic?) -> some View {
        SupportTopicTab(title: title, isOn: desk.filter.topic == topic) { desk.filter.topic = topic }
    }
}

private struct SupportTopicTab: View {
    static let margin: CGFloat = 7
    let title: String
    let isOn: Bool
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: choose) {
            Text(title.uppercased())
                .font(SupportFont.bold(13))
                .foregroundStyle((isOn ? SupportPaint.signal : isHovered ? .warmWhite : .dimWhite).color)
                .padding(.horizontal, Self.margin)
                .frame(height: 28)
                .overlay(alignment: .bottom) { (isOn ? SupportPaint.signal : .clear).color.frame(height: 3).padding(.horizontal, Self.margin) }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title == "All" ? "All topics" : "Only \(title)")
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// What the last move did, whether it is saved, how many rows there are, and the switch that makes saving fail.
struct SupportBoardFoot: View {
    static let height: CGFloat = 62
    @Bindable var desk: SupportDeskModel
    let builtRows: SupportBuiltRowCounter

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                SupportSaveLamp(state: desk.saveState)
                LastActionText(message: desk.message).font(SupportFont.medium(15)).foregroundStyle(SupportPaint.warmWhite.color)
                Spacer(minLength: 0)
            }
            HStack {
                SupportBuiltRowsText(counter: builtRows, totalCount: desk.shownRequests[.queue]?.count ?? 0)
                Spacer()
                Toggle("Connection fails", isOn: $desk.connectionFails)
                    .toggleStyle(SupportLeverStyle())
                    .help("Every save is refused then, and the move is taken back")
            }
            .font(SupportFont.medium(13))
            .foregroundStyle(SupportPaint.dimWhite.color)
        }
        .padding(.horizontal, SupportBoard.margin)
        .frame(height: Self.height)
    }
}

private struct SupportSaveLamp: View {
    let state: SupportDeskModel.SaveState

    var body: some View {
        Text(words)
            .font(SupportFont.bold(12))
            .foregroundStyle((state == .failed ? SupportPaint.ink : state == .saving ? .amber : .dimWhite).color)
            .frame(width: 70, height: 20)
            .background((state == .failed ? SupportPaint.amber : .flap).color)
    }

    private var words: String {
        switch state {
        case .saved: "SAVED"
        case .saving: "SAVING"
        case .failed: "NOT SAVED"
        }
    }
}

/// A lever with two ends, as the switches of a board have: which end is down is seen without the color.
private struct SupportLeverStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                configuration.label
                HStack(spacing: 0) {
                    Text("NO").frame(width: 28, height: 20)
                        .foregroundStyle((configuration.isOn ? SupportPaint.dimWhite : .ink).color)
                        .background((configuration.isOn ? SupportPaint.flap : .dimWhite).color)
                    Text("YES").frame(width: 28, height: 20)
                        .foregroundStyle((configuration.isOn ? SupportPaint.ink : .dimWhite).color)
                        .background((configuration.isOn ? SupportPaint.amber : .flap).color)
                }
                .font(SupportFont.bold(12))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle("Connection fails", isOn: configuration.$isOn) }
    }
}

struct SupportWhatToTry: View {
    private static let lines = [
        ("DRAG", "Take a request. Gates that can't have it close and say why."),
        ("1 - 5", "Send the selected request to a gate. 0 puts it back in the queue."),
        ("ARROWS", "Up and down select, left and right change the list, with Option they move."),
        ("SHARE", "Share out the 10 most urgent, then take it back with Command-Z."),
        ("SEARCH", "Filter the queue, drop a request there, clear the filter: it stands beside its neighbour."),
        ("FAIL", "Turn on \u{201C}Connection fails\u{201D} and give a request away."),
    ]

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 10) {
            ForEach(Self.lines, id: \.0) { line in
                GridRow {
                    Text(line.0).font(SupportFont.heavy(15)).foregroundStyle(SupportPaint.signal.color)
                    Text(line.1).font(SupportFont.medium(15)).foregroundStyle(SupportPaint.warmWhite.color).frame(width: 300, alignment: .leading)
                }
            }
        }
        .padding(20)
        .background(SupportPaint.graphite.color)
    }
}
