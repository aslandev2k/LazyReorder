import SwiftUI

/// The pages of the app, in the order of the sidebar. A page is its folder and `Shared/`.
///
/// All pages are one module, so the names of a page's files and of its types begin with the page's name.
enum ExamplePage: String, CaseIterable, Identifiable {
    case kanban, sprint, support, form, trip

    var id: Self { self }

    var title: String {
        switch self {
        case .kanban: "Kanban board"
        case .sprint: "Sprint planning"
        case .support: "Support desk"
        case .form: "Form builder"
        case .trip: "Trip planner"
        }
    }

    var summary: String {
        switch self {
        case .kanban: "A payments team's board"
        case .sprint: "A backlog and its sprints"
        case .support: "Requests shared out"
        case .form: "Questions in sections"
        case .trip: "Four days in Lisbon"
        }
    }

    /// A small drawing of the page, for the sidebar.
    @ViewBuilder var thumbnail: some View {
        switch self {
        case .kanban: KanbanThumbnail()
        case .sprint: SprintThumbnail()
        case .support: SupportThumbnail()
        case .form: FormThumbnail()
        case .trip: TripThumbnail()
        }
    }

    /// A page keeps its own data and draws all of itself, up to the edges. It puts nothing in the window's toolbar:
    /// a page that was opened stays in the window, unseen, and its toolbar items would stay too.
    @ViewBuilder var content: some View {
        switch self {
        case .kanban: KanbanPage()
        case .sprint: SprintPage()
        case .support: SupportPage()
        case .form: FormPage()
        case .trip: TripPage()
        }
    }
}
