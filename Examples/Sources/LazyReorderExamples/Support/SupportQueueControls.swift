import SwiftUI

/// What one can do with those who wait: share them out, look for one, or look at one topic.
struct SupportQueueControls: View {
    let isWide: Bool
    @Bindable var desk: SupportDeskModel
    let isSearching: FocusState<Bool>.Binding
    @Binding var showsNotes: Bool
    let endSearch: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: SupportSpace.word) {
            HStack(spacing: SupportSpace.word) {
                Button("Share out the 10 most important") { desk.shareOut() }
                    .buttonStyle(SupportButtonStyle())
                    .help("Give each of them to the person with the most room who knows the topic")
                Spacer(minLength: 0)
                Button { showsNotes.toggle() } label: { Image(systemName: "questionmark") }
                    .buttonStyle(SupportButtonStyle(kind: .sign))
                    .help("Show what else you can do here")
                    .accessibilityLabel("Good to know")
            }
            if isWide {
                HStack(spacing: SupportSpace.part) {
                    searchField
                    // The last word ends in line with the times of the rows.
                    topics.fixedSize().padding(.trailing, SupportSpace.card - SupportSpace.word)
                }
            } else {
                searchField
                // The first word stands in line with all else, not the ground around it.
                topics.padding(.leading, SupportSpace.card - SupportSpace.word)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: SupportSpace.word) {
            Image(systemName: "magnifyingglass").font(SupportFont.text).foregroundStyle(SupportPaint.quietText).accessibilityHidden(true)
            TextField("", text: $desk.filter.text)
                .textFieldStyle(.plain)
                .font(SupportFont.text)
                .foregroundStyle(SupportPaint.text)
                .focused(isSearching)
                .onSubmit(endSearch)
                .onExitCommand {
                    desk.filter.text = ""
                    endSearch()
                }
                .accessibilityLabel("Search")
                .background(alignment: .leading) {
                    if desk.filter.text.isEmpty {
                        Text("Search all requests").font(SupportFont.text).foregroundStyle(SupportPaint.quietText)
                            .lineLimit(1).accessibilityHidden(true)
                    }
                }
            if !desk.filter.text.isEmpty {
                Button { desk.filter.text = "" } label: { Image(systemName: "xmark.circle.fill").font(SupportFont.text) }
                    .buttonStyle(.plain).foregroundStyle(SupportPaint.quietText).help("Clear the search").accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, SupportSpace.card)
        .frame(height: SupportSize.control)
        // A ground at rest, and an edge in its place while one types.
        .background {
            RoundedRectangle(cornerRadius: SupportCorner.control)
                .fill(isSearching.wrappedValue ? .clear : SupportPaint.card)
                .strokeBorder(isSearching.wrappedValue ? SupportPaint.selection : .clear, lineWidth: 2)
        }
        .contentShape(.rect)
        .onTapGesture { isSearching.wrappedValue = true }
        .pointerStyle(.horizontalText)
        .help("Search by customer, by problem or by the number of a request")
    }

    private var topics: some View {
        HStack(spacing: 0) {
            topic("All", nil)
            ForEach(SupportTopic.allCases) { topic($0.title, $0) }
        }
    }

    private func topic(_ title: String, _ topic: SupportTopic?) -> some View {
        SupportTopicButton(title: title, isOn: desk.filter.topic == topic) { desk.filter.topic = topic }
    }
}

private struct SupportTopicButton: View {
    let title: String
    let isOn: Bool
    let choose: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: choose) {
            Text(title)
                .font(SupportFont.text)
                .foregroundStyle(isOn || isHovered ? SupportPaint.text : SupportPaint.quietText)
                .fixedSize()
                .padding(.horizontal, SupportSpace.word)
                .frame(height: SupportSize.control)
                .background(isOn ? SupportPaint.raised : isHovered ? SupportPaint.card : .clear, in: .rect(cornerRadius: SupportCorner.control))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .focusEffectDisabled(false)
        .help(title == "All" ? "Show all topics" : "Show only \(title)")
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// What one need not know to begin, over the first rows: more ways to do things, and how the page is built.
struct SupportNotes: View {
    let isNarrow: Bool
    @Bindable var desk: SupportDeskModel
    let builtRows: SupportBuiltRowCounter
    let close: () -> Void

    private static let lines = [
        "Hold a request, and a light goes on over everyone who can take it.",
        "Or click a request and press the number that shows beside a name. 0 puts it back in the queue.",
        "Arrow keys go from request to request. With Option they move the request.",
        "Command-Z takes back any step.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: SupportSpace.part) {
            HStack {
                Text("Good to know").font(SupportFont.cardTitle(isNarrow: isNarrow))
                Spacer()
                Button(action: close) { Image(systemName: "xmark") }
                    .buttonStyle(SupportButtonStyle(kind: .sign)).help("Close (Esc)").accessibilityLabel("Close the notes")
            }
            ForEach(Self.lines, id: \.self) { Text($0) }
            SupportPaint.edge.frame(height: 1)
            SupportBuiltRowsText(counter: builtRows, totalCount: desk.shownRequests[.queue]?.count ?? 0)
                .foregroundStyle(SupportPaint.quietText)
            HStack {
                Toggle("Connection fails", isOn: $desk.connectionFails)
                    .toggleStyle(SupportSwitchStyle())
                    .help("Turn the connection off, to see a move taken back when it can't be saved")
                Spacer()
                Button("Start over") { desk.startOver() }
                    .buttonStyle(SupportButtonStyle())
                    .help("Go back to the first 10,000 requests")
            }
        }
        .font(SupportFont.text)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(SupportPaint.text)
        .padding(SupportSpace.card)
        .background { RoundedRectangle(cornerRadius: SupportCorner.card).fill(SupportPaint.raised).shadow(color: .black.opacity(0.45), radius: 18, y: 8) }
        // Its empty parts take no click for the rows below.
        .contentShape(.rect(cornerRadius: SupportCorner.card))
        .onTapGesture {}
    }
}
