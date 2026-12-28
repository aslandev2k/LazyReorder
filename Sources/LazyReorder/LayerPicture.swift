import AppKit

/// A picture of one part of a view, as it is on screen now.
///
/// `NSView.cacheDisplay(in:to:)` draws every layer of the window, whatever part is asked for, so its
/// time grows with all the app shows. It also draws a text field twice, which is seen when its
/// background is not solid (macOS 27.3). This leaves out the layers that lie elsewhere. It only relies on
/// what `CALayer` promises for any layer, never on which layers SwiftUI makes: one it can't look into
/// is drawn as a whole.
enum LayerPicture {
    /// - Parameters:
    ///   - area: in the coordinates of `root`.
    ///   - excludedLayer: a layer that is left out, with all in it.
    ///   - isFlipped: whether the root's y axis runs downwards, so that the top of the picture is at its low end.
    static func render(_ area: CGRect, in root: CALayer, excluding excludedLayer: CALayer? = nil, isFlipped: Bool, scale: CGFloat, colorSpace: CGColorSpace?) -> CGImage? {
        let width = Int((area.width * scale).rounded(.up)), height = Int((area.height * scale).rounded(.up))
        guard width > 0, height > 0, let space = colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              )
        else { return nil }
        if isFlipped {
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: scale, y: -scale)
        } else {
            context.scaleBy(x: scale, y: scale)
        }
        context.translateBy(x: -area.minX, y: -area.minY)
        var drawing = Drawing(context: context, root: root, area: area, excludedLayer: excludedLayer)
        drawing.draw(root)
        return context.makeImage()
    }

    /// Whether nothing of a layer is seen but what is in it, so that its sublayers can be drawn one by one.
    static func onlyHoldsSublayers(_ layer: CALayer) -> Bool {
        // The layer of a view, or a plain one. Any other kind may draw something of its own, or repeat what is in it.
        guard type(of: layer) == CALayer.self || layer.delegate is NSView, !hasCustomDrawing(layer) else { return false }
        return layer.contents == nil && layer.backgroundColor == nil && layer.borderWidth == 0 && layer.shadowOpacity == 0
            && layer.opacity == 1 && layer.mask == nil && !(layer.masksToBounds && layer.cornerRadius > 0)
            && layer.compositingFilter == nil && layer.filters?.isEmpty != false && layer.backgroundFilters?.isEmpty != false
            && CATransform3DIsIdentity(layer.sublayerTransform)
            // Drawn on its own, a layer keeps its opacity, mask and corners, but not the way it is blended.
            && layer.sublayers?.contains { $0.compositingFilter != nil } != true
    }

    private static func hasCustomDrawing(_ layer: CALayer) -> Bool {
        layer is CAShapeLayer || layer is CAGradientLayer || layer is CATextLayer || layer is CAReplicatorLayer
            || layer is CAEmitterLayer || layer is CATiledLayer || layer is CATransformLayer || layer is CAMetalLayer
    }

    private struct Drawing {
        let context: CGContext
        let root: CALayer
        let area: CGRect
        let excludedLayer: CALayer?
        /// What each layer can cover, worked out once.
        private var extents: [ObjectIdentifier: CGRect] = [:]

        init(context: CGContext, root: CALayer, area: CGRect, excludedLayer: CALayer?) {
            self.context = context
            self.root = root
            self.area = area
            self.excludedLayer = excludedLayer
        }

        mutating func draw(_ layer: CALayer) {
            guard layer !== excludedLayer, !layer.isHidden, layer.opacity > 0, extent(of: layer).intersects(area) else { return }
            context.saveGState()
            defer { context.restoreGState() }
            let origin = layer.convert(CGPoint.zero, to: root)
            let right = layer.convert(CGPoint(x: 1, y: 0), to: root), up = layer.convert(CGPoint(x: 0, y: 1), to: root)
            // The clip below is a box along the axes of the root.
            let isTurned = abs(right.y - origin.y) > 0.0001 || abs(up.x - origin.x) > 0.0001
            if let inside = layer.sublayers, LayerPicture.onlyHoldsSublayers(layer), !(layer.masksToBounds && isTurned) {
                if layer.masksToBounds { context.clip(to: layer.convert(layer.bounds, to: root)) }
                // Layers of the same height keep their order.
                for (_, next) in inside.enumerated().sorted(by: { ($0.element.zPosition, $0.offset) < ($1.element.zPosition, $1.offset) }) {
                    draw(next)
                }
            } else {
                context.concatenate(CGAffineTransform(
                    a: right.x - origin.x, b: right.y - origin.y, c: up.x - origin.x, d: up.y - origin.y, tx: origin.x, ty: origin.y
                ))
                layer.render(in: context)
            }
        }

        /// The part of the root a layer and all in it can cover.
        private mutating func extent(of layer: CALayer) -> CGRect {
            if let known = extents[ObjectIdentifier(layer)] { return known }
            var all = layer.convert(layer.bounds, to: root)
            if layer.shadowOpacity > 0 {
                all = all.insetBy(dx: -layer.shadowRadius * 3 - abs(layer.shadowOffset.width), dy: -layer.shadowRadius * 3 - abs(layer.shadowOffset.height))
            }
            // A shape's line may stand over the edge.
            if let shape = layer as? CAShapeLayer, let path = shape.path {
                all = all.union(shape.convert(path.boundingBoxOfPath.insetBy(dx: -shape.lineWidth, dy: -shape.lineWidth), to: root))
            }
            if !layer.masksToBounds { for next in layer.sublayers ?? [] { all = all.union(extent(of: next)) } }
            extents[ObjectIdentifier(layer)] = all
            return all
        }
    }
}
