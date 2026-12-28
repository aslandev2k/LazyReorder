import SwiftUI

/// What the last drag, menu or key did, in the page's own type: it has no font, color or background of its own. It is
/// one line, so that no row moves when the words change, with all of it in the tooltip.
struct LastActionText: View {
    let message: String

    var body: some View {
        Text(message)
            .lineLimit(1)
            .help(message)
    }
}

#Preview {
    LastActionText(message: "Moved PAY-142 to Review")
        .padding()
    .preferredColorScheme(.dark)
}
