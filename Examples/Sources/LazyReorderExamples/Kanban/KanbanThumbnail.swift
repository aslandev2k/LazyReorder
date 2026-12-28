import SwiftUI

/// The page in small, for the sidebar: a figure that is filled in part, the thick rule and one urgent card.
struct KanbanThumbnail: View {
    var body: some View {
        GeometryReader { place in
            let figure = KanbanLettering("3", fontSize: place.size.height * 1.02)
            let half = place.size.width / 2
            KanbanColor.bone.frame(width: place.size.width - 8, height: 2).offset(x: 4, y: 3)
            ZStack {
                figure.fill(KanbanColor.bone).mask(alignment: .bottom) { Rectangle().frame(height: figure.size.height * 0.66) }
                figure.stroke(KanbanColor.bone, lineWidth: 0.75)
            }
            .frame(width: figure.size.width, height: figure.size.height)
            .offset(x: 5, y: 6)
            VStack(spacing: 2) {
                KanbanColor.vermilion.frame(height: 10)
                KanbanColor.ash.frame(height: 1)
                KanbanColor.ash.frame(height: 1).padding(.trailing, 5)
            }
            .frame(width: half - 6)
            .offset(x: half + 2, y: 7.5)
        }
        .background(KanbanColor.ink)
        .overlay { Rectangle().strokeBorder(KanbanColor.hairline, lineWidth: 0.5) }
    }
}

#Preview {
    KanbanThumbnail().frame(width: 44, height: 30).padding().preferredColorScheme(.dark)
}
