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
    ]
)
