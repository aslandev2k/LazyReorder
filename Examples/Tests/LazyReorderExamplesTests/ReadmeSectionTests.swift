import Foundation
import Testing
@testable import LazyReorderExamples

/// Rules on what stands in the folder of the repository, around this package.
struct ReadmeSectionTests {
    private static let examples: URL = {
        var folder = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { folder.deleteLastPathComponent() }
        return folder
    }()

    private func text(_ path: String) throws -> String {
        try String(contentsOf: Self.examples.deletingLastPathComponent().appending(path: path), encoding: .utf8)
    }

    private func section(_ heading: String) throws -> Substring {
        let readme = try text("README.md")
        let start = try #require(readme.range(of: "\n## \(heading)\n"), "no section \(heading)")
        let rest = readme[start.upperBound...]
        return rest[..<(rest.range(of: "\n## ")?.lowerBound ?? rest.endIndex)]
    }

    @Test func theReadmeSaysWhatTheExamplesAreAndHowToOpenThem() throws {
        let examples = try section("Examples")
        #expect(examples.contains("swift run --package-path Examples LazyReorderExamples"))
        for page in ExamplePage.allCases {
            let row = examples.split(separator: "\n").first { $0.hasPrefix("| \(page.title) |") }
            // What it is, and what of the library it shows.
            #expect(row?.split(separator: "|").count == 3, "\(page.title)")
        }
        #expect(try section("How to add it").contains("Examples/"))
    }

    @Test func anAppThatAddsTheLibraryBuildsNoExample() throws {
        #expect(try !text("Package.swift").contains("Examples"))
    }

    @Test func theExamplesUseOnlyThePublicAPIOfTheLibrary() throws {
        // In two parts, so that this file is not found by it.
        let forbidden = try Regex("@testable" + #" import LazyReorder\b"#)
        let files = try #require(FileManager.default.enumerator(at: Self.examples, includingPropertiesForKeys: nil))
        var read = 0
        for case let file as URL in files where file.pathExtension == "swift" && !file.path.contains("/.build/") {
            read += 1
            #expect(try !String(contentsOf: file, encoding: .utf8).contains(forbidden), "\(file.lastPathComponent)")
        }
        #expect(read > 10)
    }
}
