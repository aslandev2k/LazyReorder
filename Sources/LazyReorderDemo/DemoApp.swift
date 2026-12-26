import LazyReorder
import SwiftUI

@main
struct DemoApp: App {
    var body: some Scene {
        Window("LazyReorder", id: "demo") {
            HStack(spacing: 0) {
                DemoList(groups: DemoGroup.sample(items: 10_000, groups: 20))
                Divider()
                DemoList(groups: DemoGroup.sample(items: 10, groups: 3))
            }
        }
        .defaultSize(width: 760, height: 640)
    }
}

/// One lazy list with fixed headings. Dragging comes with the library.
struct DemoList: View {
    @State var groups: [DemoGroup]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(groups) { group in
                    Text(group.title)
                        .font(.headline)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                    ForEach(group.items) { item in
                        DemoRow(item: item)
                    }
                }
            }
        }
    }
}

struct DemoRow: View {
    let item: DemoItem

    var body: some View {
        Text(item.title)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: item.height, maxHeight: item.height, alignment: .leading)
            .background(Color(hue: item.hue, saturation: 0.5, brightness: 0.5).opacity(0.35))
    }
}
