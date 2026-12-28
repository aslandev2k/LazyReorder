import AppKit
import Metal
import QuartzCore
import Testing

/// What a page showed, two pixels for a point, in sRGB.
struct PagePicture: Equatable {
    let width: Int
    let height: Int
    /// Blue, green, red and alpha of each pixel, from the top left one.
    let bytes: [UInt8]

    struct Color: Equatable {
        let red, green, blue: Double
    }

    /// - Parameter point: from the top left corner of the page, in points.
    func color(at point: CGPoint) -> Color {
        let x = min(max(Int(point.x * 2), 0), width - 1), y = min(max(Int(point.y * 2), 0), height - 1)
        let start = (y * width + x) * 4
        return Color(red: Double(bytes[start + 2]) / 255, green: Double(bytes[start + 1]) / 255, blue: Double(bytes[start]) / 255)
    }

    /// How many pixels of a part of the page have a color like this.
    func count(in area: CGRect? = nil, where isWanted: (Color) -> Bool) -> Int {
        let area = area ?? CGRect(x: 0, y: 0, width: width / 2, height: height / 2)
        var count = 0
        for y in stride(from: area.minY, to: area.maxY, by: 0.5) {
            for x in stride(from: area.minX, to: area.maxX, by: 0.5) where isWanted(color(at: CGPoint(x: x, y: y))) { count += 1 }
        }
        return count
    }

    func pngData() throws -> Data {
        let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let image = try #require(CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
        return try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }
}

extension HiddenPageWindow {
    /// `Examples/.build/pictures`, which git does not see.
    static let picturesFolder: URL = {
        var folder = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { folder.deleteLastPathComponent() }
        return folder.appending(path: ".build/pictures", directoryHint: .isDirectory)
    }()

    private static let device = MTLCreateSystemDefaultDevice()
    private static let queue = device?.makeCommandQueue()

    /// What is shown now. Drawn as the display would draw it, so that gradients, `Canvas`, shadows, blend modes and
    /// filters are in it: `cacheDisplay` leaves the filters out, `blur` or `rotation3DEffect` among them.
    func picture() throws -> PagePicture {
        let device = try #require(Self.device), queue = try #require(Self.queue), layer = try #require(host.layer)
        let width = Int(size.width) * 2, height = Int(size.height) * 2
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        let texture = try #require(device.makeTexture(descriptor: descriptor))
        let renderer = CARenderer(mtlTexture: texture, options: [
            kCARendererMetalCommandQueue: queue, kCARendererColorSpace: try #require(CGColorSpace(name: CGColorSpace.sRGB)),
        ])
        // It draws a point as a pixel, so the layer is twice as large for this one picture.
        let transform = layer.transform
        func setTransform(_ new: CATransform3D) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.transform = new
            CATransaction.commit()
            CATransaction.flush()
        }
        setTransform(CATransform3DMakeScale(2, 2, 1))
        renderer.layer = layer
        renderer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        // Without it the renderer does not have the layer yet, and draws nothing.
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        renderer.layer = nil
        setTransform(transform)
        let drawn = try #require(queue.makeCommandBuffer())
        drawn.commit()
        drawn.waitUntilCompleted()
        // The first row of the texture is the lowest one of the page.
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { rows in
            for row in 0..<height {
                texture.getBytes(
                    rows.baseAddress! + row * width * 4, bytesPerRow: width * 4,
                    from: MTLRegionMake2D(0, height - 1 - row, width, 1), mipmapLevel: 0
                )
            }
        }
        return PagePicture(width: width, height: height, bytes: bytes)
    }

    /// The picture of the page once it has stood still, so that no animation is half way.
    func stillPicture() async throws -> PagePicture {
        let end = ContinuousClock.now + .seconds(5)
        var last = try picture()
        while ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(50))
            let now = try picture()
            if now == last { return now }
            last = now
        }
        Issue.record("the picture did not stand still")
        return last
    }

    /// Writes `<name>.png` into `picturesFolder`. An item that is held is in it, with the line and the marks.
    @discardableResult func writePicture(named name: String) async throws -> URL {
        try FileManager.default.createDirectory(at: Self.picturesFolder, withIntermediateDirectories: true)
        let file = Self.picturesFolder.appending(path: "\(name).png")
        try await stillPicture().pngData().write(to: file)
        return file
    }
}
