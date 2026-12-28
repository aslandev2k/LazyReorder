import SwiftUI

/// The page in small, for the sidebar: the requests that wait, and two people, one of them in the light.
struct SupportThumbnail: View {
    var body: some View {
        HStack(spacing: SupportSpace.line) {
            VStack(alignment: .leading, spacing: SupportSpace.line) {
                ForEach([12, 14, 10], id: \.self) { width in
                    Capsule().fill(SupportPaint.text.opacity(0.55)).frame(width: width, height: 2)
                }
            }
            .frame(width: 14, alignment: .leading)
            VStack(spacing: SupportSpace.line) {
                ForEach(SupportStartData.people.prefix(2)) { person in
                    Circle().fill(SupportPaint.color(of: person)).frame(width: 5, height: 5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background { RoundedRectangle(cornerRadius: 3).fill(SupportPaint.raised).strokeBorder(person.id == 1 ? SupportPaint.lamp : .clear, lineWidth: 1) }
                }
            }
        }
        .padding(SupportSpace.line)
        .background(SupportPaint.desk, in: .rect(cornerRadius: 5))
    }
}

#Preview {
    SupportThumbnail().frame(width: 44, height: 30).padding().preferredColorScheme(.dark)
}
