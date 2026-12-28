import SwiftUI

/// The sidebar with the pages, and the page that is open, which has all of its room.
struct ExamplesWindow<Content: View>: View {
    @ViewBuilder let content: (ExamplePage) -> Content
    @State private var shownPage: ExamplePage? = .kanban
    /// A page that was opened once stays, so that what was done on it is still there on the way back.
    @State private var openedPages: Set<ExamplePage> = [.kanban]
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(ExamplePage.allCases, selection: $shownPage) { page in
                HStack(spacing: 10) {
                    page.thumbnail.frame(width: 44, height: 30).accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        Text(page.title)
                        Text(page.summary).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tag(page)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 230, max: 280)
        } detail: {
            ZStack {
                ForEach(ExamplePage.allCases.filter(openedPages.contains)) { page in
                    let isShown = page == shownPage
                    content(page)
                        // Unseen, and deaf to the pointer and to keys: its Command-Z must not reach it.
                        .opacity(isShown ? 1 : 0)
                        .allowsHitTesting(isShown)
                        .disabled(!isShown)
                        .accessibilityHidden(!isShown)
                        .zIndex(isShown ? 1 : 0)
                }
            }
            // Up to the window's top edge. With the sidebar hidden the window's buttons lie over that corner, so the
            // page starts below them then.
            .ignoresSafeArea(.container, edges: columnVisibility == .detailOnly ? [] : .top)
            .navigationTitle(shownPage?.title ?? "")
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        // The pages are made for the dark, also on a Mac that is set to light.
        .preferredColorScheme(.dark)
        .onChange(of: shownPage) { previous, page in
            // A click beside the rows selects nothing: the page stays.
            if let page { openedPages.insert(page) } else { shownPage = previous }
        }
        .frame(minWidth: 1_100, minHeight: 720)
    }
}
