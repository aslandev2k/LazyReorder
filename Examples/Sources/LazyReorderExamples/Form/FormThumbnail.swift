import SwiftUI

/// The page in small, for the sidebar: three blocks that click together.
struct FormThumbnail: View {
    private static let kinds: [FormBlockKind] = [.shortText, .choice, .longText]

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Self.kinds, id: \.self) { kind in
                HStack(spacing: 0) {
                    kind.paint.face.frame(width: 6)
                    FormColor.edge.overlay(alignment: .leading) { Capsule().fill(FormColor.quiet).frame(width: 14, height: 2).offset(x: 4) }
                }
                .frame(width: 32, height: 7)
                .clipShape(.rect(cornerRadius: 2))
                .overlay(alignment: .bottomLeading) {
                    if kind != .longText { kind.paint.face.frame(width: 3, height: 3).offset(x: 1.5, y: 3) }
                }
                .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FormColor.ground, in: .rect(cornerRadius: 4))
    }
}
