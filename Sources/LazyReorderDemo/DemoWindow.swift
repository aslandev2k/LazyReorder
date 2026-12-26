import LazyReorder
import SwiftUI

/// The cases on the left, the open one beside them.
struct DemoWindow: View {
    let desk: DemoDesk

    var body: some View {
        NavigationSplitView {
            List(selection: Binding { desk.current.id } set: { open($0) }) {
                ForEach(DemoCase.sections) { section in
                    Section(section.title) {
                        ForEach(section.cases) { Text($0.title).tag($0.id) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 220)
        } detail: {
            DemoCasePage(desk: desk)
                // Another model: scrolled to the start again, and with no text left in a field.
                .id(ObjectIdentifier(desk.model))
                .navigationTitle(desk.current.title)
                .toolbar {
                    Button("Start Over", systemImage: "arrow.counterclockwise") { desk.startOver() }
                        .help("Puts the case back as it was at the start (Command-R)")
                }
        }
    }

    private func open(_ id: DemoCase.ID?) {
        guard id != desk.current.id, let next = DemoCase.all.first(where: { $0.id == id }) else { return }
        desk.open(next)
    }
}

/// What to try, the lists, and what the app was told.
struct DemoCasePage: View {
    let desk: DemoDesk

    var body: some View {
        let model = desk.model, hand = desk.hand
        VStack(alignment: .leading, spacing: 0) {
            CaseText(demoCase: desk.current)
            Divider()
            DemoListsView(model: model)
                .background(ViewFinder { hand.view = $0 })
            Divider()
            MovesText(model: model, isPaused: hand.isOn)
            Divider()
            CaseBar(demoCase: desk.current, model: model, hand: hand)
        }
    }
}

private struct CaseText: View {
    let demoCase: DemoCase

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 4) {
                line("Try", demoCase.toTry)
                line("Expect", demoCase.toExpect)
                line("Standards", demoCase.standards.joined(separator: ", "))
            }
            Text(demoCase.state()).foregroundStyle(.secondary)
        }
        .padding(12)
    }

    private func line(_ name: String, _ text: String) -> some View {
        GridRow {
            Text(name).fontWeight(.semibold)
            Text(text)
        }
    }
}

/// The last moves the app was told of. As high with none as with many, so that no list changes its size at a drop.
private struct MovesText: View {
    let model: DemoModel
    /// Stands still while drags are recorded, so that it is not measured itself.
    let isPaused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isPaused {
                Text("Moves are not shown while recording").foregroundStyle(.secondary)
            } else {
                Text("Moves the app was told of: \(model.told.count)").fontWeight(.semibold).monospacedDigit()
                ForEach(Array(model.told.enumerated().suffix(3).reversed()), id: \.offset) { number, call in
                    Text("\(number + 1). \(model.words(for: call))").lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 92, alignment: .topLeading)
    }
}

private struct CaseBar: View {
    let demoCase: DemoCase
    @Bindable var model: DemoModel
    let hand: HandRecording

    var body: some View {
        HStack(spacing: 12) {
            BuiltText(model: model, isPaused: hand.isOn)
            Text(hand.text).lineLimit(1).truncationMode(.tail).help(hand.text)
            Spacer()
            if demoCase.way() == .system {
                Picker("Drag", selection: $model.way) {
                    ForEach(DragWay.possible, id: \.self) { Text($0.rawValue) }
                }
                .fixedSize()
            }
            if demoCase.canRecord {
                Toggle("Record", isOn: Binding { hand.isOn } set: { hand.turn($0) })
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

/// How many rows are built. Stands still while drags are recorded, so that it is not measured itself.
private struct BuiltText: View {
    let model: DemoModel
    let isPaused: Bool
    @State private var text = ""

    var body: some View {
        Text(text)
            .monospacedDigit()
            .task(id: isPaused) {
                while !isPaused, !Task.isCancelled {
                    let new = "Built: \(model.built.inList.now) of \(model.lists.itemCount), still kept: \(model.built.kept.now)"
                    if new != text { text = new }
                    try? await Task.sleep(for: .milliseconds(500), tolerance: .milliseconds(250))
                }
            }
    }
}

/// Hands out the AppKit view behind a SwiftUI one, to know which part of the screen it covers.
private struct ViewFinder: NSViewRepresentable {
    let found: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        found(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}
