import SwiftUI

/// The top of the page: what it is for, what needs a look, and what each person still has to do.
struct SprintHeader: View {
    let planner: SprintPlanner
    let isSearching: FocusState<Bool>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: SprintSpace.inset) {
                Text("Plan the next sprints").font(SprintType.title).foregroundStyle(SprintColor.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text(SprintDay.today.longText).font(SprintType.text).foregroundStyle(SprintColor.quietText)
            }
            .sprintTextInsets()
            .frame(height: SprintLayout.titleBarHeight, alignment: .bottom)
            HStack(spacing: SprintSpace.inset) {
                attentionText.font(SprintType.sentence).foregroundStyle(SprintColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, SprintSpace.beforeText)
                Spacer(minLength: 0)
                SprintSearchField(planner: planner, isSearching: isSearching)
            }
            .frame(height: SprintLayout.controlHeight)
            .padding(.top, SprintSpace.line)
            SprintTeam(planner: planner).padding(.leading, SprintSpace.beforeText)
        }
    }

    /// The numbers of the page as one sentence. They follow each move.
    private var attentionText: Text {
        let unestimated = SprintWords.unestimatedText(in: planner.plan)
        guard let overfull = SprintWords.overfullText(in: planner.plan) else {
            return Text(unestimated.map { "Every sprint fits. \($0)." } ?? "Every sprint fits, and every issue has an estimate.")
        }
        let marked = Text(overfull).foregroundStyle(SprintColor.attention)
        return unestimated.map { Text("\(marked), and \($0).") } ?? Text("\(marked).")
    }
}

/// Who is busy, as one quiet line: each person with the open points in all sprints. A click marks what that person works on.
private struct SprintTeam: View {
    let planner: SprintPlanner

    var body: some View {
        let loads = planner.plan.loads(of: SprintPlan.team)
        let most = loads.map(\.points).max() ?? 0
        HStack(spacing: SprintSpace.pair) {
            Text("Points still to do").font(SprintType.text).foregroundStyle(SprintColor.quietText).fixedSize()
            HStack(spacing: 0) {
                ForEach(loads) { load in
                    SprintTeamMember(planner: planner, load: load, isBusiest: most > 0 && loads.filter { $0.points == most }.map(\.id) == [load.id])
                }
            }
        }
        .frame(height: SprintLayout.controlHeight)
    }
}

private struct SprintTeamMember: View {
    let planner: SprintPlanner
    let load: SprintPersonLoad
    let isBusiest: Bool
    @State private var isHovered = false

    var body: some View {
        let isOn = planner.searchText == load.name, shape = RoundedRectangle(cornerRadius: SprintCorner.control)
        Button { planner.toggleSearch(for: load.name) } label: {
            HStack(alignment: .firstTextBaseline, spacing: SprintSpace.line) {
                Text(load.firstName).foregroundStyle(SprintColor.text).sprintClickableUnderline(isHovered: isHovered)
                Text("\(load.points)\(isBusiest ? ", the most" : "")").foregroundStyle(SprintColor.quietText)
            }
            .font(SprintType.text)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, SprintSpace.pair)
            .frame(height: SprintLayout.controlHeight)
            .background(SprintColor.raisedCard.opacity(isOn ? 1 : isHovered ? 0.6 : 0), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .sprintFocusRing()
        .pointerStyle(.link)
        .onHover { isHovered = $0 }
        .help(isOn ? "Show everybody's issues again" : "Show what \(load.name) works on")
        .accessibilityLabel("\(load.name): \(workText)")
    }

    private var workText: String {
        load.points == 0 ? "Nothing planned" : "\(SprintWords.points(load.points))\(isBusiest ? ", the most" : " to do")"
    }
}

/// Return selects the next issue that is found. The others grow faint and stay where they are: the order is the plan.
private struct SprintSearchField: View {
    @Bindable var planner: SprintPlanner
    let isSearching: FocusState<Bool>.Binding

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SprintCorner.control)
        HStack(spacing: SprintSpace.pair) {
            Image(systemName: "magnifyingglass").font(SprintType.symbol).foregroundStyle(SprintColor.quietText)
            TextField("Find an issue or a person", text: $planner.searchText)
                .textFieldStyle(.plain)
                .font(SprintType.text)
                .foregroundStyle(SprintColor.text)
                .focused(isSearching)
                .onSubmit { planner.selectNextFound() }
            if !planner.searchText.isEmpty {
                let count = planner.foundIssueIDs.count
                Text(count == 0 ? "None" : "\(count) found").font(SprintType.small).foregroundStyle(SprintColor.quietText).fixedSize()
                    .help("Return goes to the next one")
                Button { planner.searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(SprintType.symbol).foregroundStyle(SprintColor.quietText)
                }
                .buttonStyle(.plain).help("Show everything again").accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, SprintSpace.cards)
        .frame(width: 240, height: SprintLayout.controlHeight)
        .background(SprintColor.well, in: shape)
        .overlay { if isSearching.wrappedValue { shape.strokeBorder(SprintColor.lamp, lineWidth: 2) } }
    }
}
