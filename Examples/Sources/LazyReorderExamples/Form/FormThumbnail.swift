import SwiftUI

/// The page in small, for the sidebar: a few blocks of the tower on the aubergine floor.
struct FormThumbnail: View {
    private static let rows: [[(kind: FormBlockKind, width: CGFloat, height: CGFloat)]] = [
        [(.welcome, 11, 8), (.rating, 12, 12), (.consent, 12, 6)],
        [(.shortText, 10, 10), (.choice, 12, 16)],
        [(.date, 11, 13), (.longText, 12, 13)],
    ]

    var body: some View {
        HStack(alignment: .bottom, spacing: 1) {
            ForEach(Self.rows.indices, id: \.self) { column in
                VStack(spacing: 0) {
                    ForEach(Self.rows[column].indices, id: \.self) { row in
                        let piece = Self.rows[column][row]
                        FormPiece(kind: piece.kind, partCount: 3, isCutOnBothSides: true, cornerRadius: 1, sideHeight: 1)
                            .frame(width: piece.width, height: piece.height)
                    }
                }
            }
        }
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .background(FormColor.ground, in: .rect(cornerRadius: 4))
    }
}
