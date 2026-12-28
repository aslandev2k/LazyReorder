import SwiftUI

/// The page in small, for the sidebar: a sprint with its bar, a little too full, over two of its cards.
struct SprintThumbnail: View {
    /// Between things that touch, in a drawing of this size.
    private static let hairline: CGFloat = 2

    var body: some View {
        VStack(alignment: .leading, spacing: Self.hairline) {
            HStack(spacing: Self.hairline) {
                HStack(spacing: 0) {
                    SprintColor.epic(.offline).frame(width: 12)
                    SprintColor.epic(.gates).frame(width: 8)
                    SprintColor.epic(.timetables).frame(width: 8)
                }
                .clipShape(Capsule())
                Capsule().fill(SprintColor.attention).frame(width: 6)
            }
            .frame(height: 6)
            ForEach([20, 14], id: \.self) { titleWidth in
                Capsule().fill(SprintColor.raisedCard)
                    .overlay(alignment: .leading) {
                        Capsule().fill(SprintColor.text).frame(width: titleWidth, height: Self.hairline).padding(.leading, SprintSpace.line)
                    }
            }
        }
        .padding(SprintSpace.line)
        .background(SprintColor.ground)
    }
}

#Preview {
    SprintThumbnail().frame(width: 44, height: 30).padding()
}
