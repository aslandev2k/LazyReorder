// swift-tools-version: 6.4
import PackageDescription

/// An app of whole pages that use LazyReorder. It takes the library as any app does.
let package = Package(
    name: "LazyReorderExamples",
    platforms: [.macOS(.v27)],
    dependencies: [
        // With a name, it is found also when the folder of the checkout is called something else.
        .package(name: "LazyReorder", path: ".."),
    ],
    targets: [
        .executableTarget(
            name: "LazyReorderExamples",
            dependencies: [.product(name: "LazyReorder", package: "LazyReorder")],
            exclude: ["Kanban/README.md", "Sprint/README.md", "Support/README.md", "Form/README.md", "Trip/README.md"],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "LazyReorderExamplesTests",
            dependencies: ["LazyReorderExamples", .product(name: "LazyReorder", package: "LazyReorder")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
    ]
)
