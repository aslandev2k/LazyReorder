// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LazyReorder",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "LazyReorder", targets: ["LazyReorder"]),
    ],
    targets: [
        .target(name: "LazyReorder", exclude: ["README.md"], swiftSettings: [.defaultIsolation(MainActor.self)]),
        // A window with long grouped lists, to try the library and to measure it. Not a product.
        .executableTarget(
            name: "LazyReorderDemo",
            dependencies: ["LazyReorder"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "LazyReorderTests",
            dependencies: ["LazyReorder"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "LazyReorderDemoTests",
            dependencies: ["LazyReorderDemo"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
