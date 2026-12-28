import SwiftUI

/// The row of the held item as it was seen at the press, in its size. A container gives it to a `preview:` that takes two
/// values, to put a look of your own around it, such as a shadow. An app can't make one itself.
///
/// It is a picture, not the row: what changes in the row after the press is not in it. The library holds it at the point
/// where the row was taken, also with padding, a scale or a turn around it. Of two of them in one preview the first counts.
public struct LazyReorderHeldRowPicture: View {
    private let held: HeldPicture
    /// Told where the point the row was taken at is drawn in the preview, after all that the app has put around this view.
    private let grabPointDrawn: (Namespace.ID, CGPoint) -> Void
    private let disappeared: (Namespace.ID) -> Void
    /// Tells this one from another one in the same preview.
    @Namespace private var pictureID

    init(_ held: HeldPicture, grabPointDrawn: @escaping (Namespace.ID, CGPoint) -> Void, disappeared: @escaping (Namespace.ID) -> Void) {
        self.held = held
        self.grabPointDrawn = grabPointDrawn
        self.disappeared = disappeared
    }

    public var body: some View {
        Group {
            // Clear when no picture could be taken.
            if let image = held.rowImage { Image(decorative: image, scale: held.rowImageScale) } else { Color.clear }
        }
        .frame(width: held.rowImageSize.width, height: held.rowImageSize.height)
        .overlay(alignment: .topLeading) {
            // Nothing to see, where the row was taken: its own place in the preview is where that point is drawn.
            Color.clear
                .frame(width: 1, height: 1)
                .onGeometryChange(for: CGPoint.self) {
                    let frame = $0.frame(in: .named(HeldPreviewSpace()))
                    return CGPoint(x: frame.midX, y: frame.midY)
                } action: { grabPointDrawn(pictureID, $0) }
                .onDisappear { disappeared(pictureID) }
                .offset(x: held.grabPoint.x - 0.5, y: held.grabPoint.y - 0.5)
        }
        // The picture is not mirrored, and the point in it is counted from the left.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The name of the coordinates of the area of the row, around the preview of an app.
nonisolated struct HeldPreviewSpace: Hashable, Sendable {}
