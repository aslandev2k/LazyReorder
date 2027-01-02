import Foundation
import Testing

/// The folder of the library has a guide of its own, beside the README of the repository, so that it goes along in every
/// way to take the library. These are rules on the text of the two, and on the manifest of the archive of the library alone.
struct TwoReadmeTests {
    /// What stands in both files, word for word. "License" stands in both too, each in its own way.
    private static let sharedHeadings = ["Requirements", "From the archive", "The shortest example"]

    private struct Section { let heading: String, body: String }

    private static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    private func text(_ path: String) throws -> String {
        try String(contentsOf: Self.root.appending(path: path), encoding: .utf8)
    }

    private func frontPage() throws -> String { try text("README.md") }
    private func guide() throws -> String { try text("Sources/LazyReorder/README.md") }

    // MARK: - The rules

    /// A page by its headings below the title. What stands above the first one has no heading. A line of a code block is no
    /// heading.
    private static func sections(_ page: String) -> [Section] {
        var all = [Section(heading: "", body: "")], isInCode = false
        for line in page.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("```") { isInCode.toggle() }
            if !isInCode, line.hasPrefix("##") {
                all.append(Section(heading: String(line.drop { $0 == "#" || $0 == " " }), body: ""))
            } else {
                all[all.count - 1] = Section(heading: all[all.count - 1].heading, body: all[all.count - 1].body + line + "\n")
            }
        }
        return all
    }

    private static func body(_ heading: String, of page: String) -> String? {
        sections(page).first { $0.heading == heading }?.body.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The targets of the links of a text, without its code blocks.
    private static func links(_ text: String) -> [String] {
        let outsideOfCode = text.components(separatedBy: "```").enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element)
        return outsideOfCode.joined().matches(of: /\]\(([^)\s]+)\)/).map { String($0.1) }
    }

    /// The name a link has for a heading, as the site of the repository makes it.
    private static func anchor(_ heading: String) -> String {
        heading.lowercased().filter { $0.isLetter || $0.isNumber || " -_".contains($0) }.replacing(" ", with: "-")
    }

    private static func anchors(_ page: String) -> Set<String> { Set(sections(page).map { anchor($0.heading) }) }

    private static func faultsOfSharedSections(frontPage: String, guide: String, license: String) -> [String] {
        var faults: [String] = []
        let both = Set(sections(frontPage).map(\.heading)).intersection(sections(guide).map(\.heading)).subtracting([""])
        if both != Set(sharedHeadings + ["License"]) { faults.append("in both files: \(both.sorted())") }
        for heading in sharedHeadings {
            let ofFrontPage = body(heading, of: frontPage), ofGuide = body(heading, of: guide)
            if ofFrontPage != ofGuide { faults.append("\(heading): not the same words") }
            for link in links((ofFrontPage ?? "") + (ofGuide ?? "")) { faults.append("\(heading): a link to \(link)") }
        }
        if body("License", of: guide) != license.trimmingCharacters(in: .whitespacesAndNewlines) {
            faults.append("License: not the text of LICENSE")
        }
        return faults
    }

    /// Public names outside of the shared sections: what the library offers is said in the guide.
    private static func publicNames(outsideOfSharedSections frontPage: String) -> [String] {
        sections(frontPage).filter { !sharedHeadings.contains($0.heading) }
            .flatMap { ($0.heading + "\n" + $0.body).matches(of: /[lL]azyReorder[A-Z]\w*/).map { String($0.output) } }
            .filter { !["LazyReorderDemo", "LazyReorderExamples"].contains($0) }
    }

    /// Lists go both ways: what a page says outside of code names the vertical stack only beside the horizontal one. A row
    /// of a table counts by itself.
    private static func proseOfVerticalListsAlone(_ page: String) -> [String] {
        let prose = page.components(separatedBy: "```").enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element).joined()
        let blocks = prose.components(separatedBy: "\n\n").flatMap { $0.hasPrefix("|") ? $0.components(separatedBy: "\n") : [$0] }
        return blocks.filter { $0.contains("LazyVStack") && !$0.contains("LazyHStack") }
    }

    /// The guide is for using the library: not for this repository.
    private static func faultsOfGuide(_ guide: String) -> [String] {
        var faults = ["demo", "measur"].filter { guide.lowercased().contains($0) }
        if guide.contains("STANDARDS") { faults.append("STANDARDS") }
        let needed = sharedHeadings + [
            "Copy the folder into a target", "Saving the new order", "Horizontal lists", "Groups", "Headings", "Two lists and more", "Locks and handles",
            "The picture and the pulse", "What it does not do", "License",
        ]
        faults += needed.filter { body($0, of: guide) == nil }.map { "no section \($0)" }
        return faults
    }

    /// The guide goes where the repository does not, so it links to itself and to the web only.
    private static func deadLinks(frontPage: String, guide: String, fileExists: (String) -> Bool) -> [String] {
        let guidePath = "Sources/LazyReorder/README.md"
        var dead = links(guide).filter { !$0.hasPrefix("https://") && !($0.hasPrefix("#") && anchors(guide).contains(String($0.dropFirst()))) }
        for link in links(frontPage) where !link.hasPrefix("https://") {
            let parts = link.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            let (path, heading) = (parts[0], parts.count > 1 ? parts[1] : nil)
            if !path.isEmpty, !fileExists(path) { dead.append(link); continue }
            guard let heading else { continue }
            if !(path.isEmpty && anchors(frontPage).contains(heading) || path == guidePath && anchors(guide).contains(heading)) {
                dead.append(link)
            }
        }
        return dead
    }

    /// The manifest of the repository without what is not the library: the targets of the demo and the tests, each with the
    /// comment above it.
    private static func manifestOfLibrary(_ manifest: String) -> String {
        var kept: [Substring] = [], endOfTarget: String?
        for line in manifest.split(separator: "\n", omittingEmptySubsequences: false) {
            if let end = endOfTarget {
                if line == end { endOfTarget = nil }
                continue
            }
            let trimmed = line.drop { $0 == " " }
            if trimmed.hasPrefix(".executableTarget(") || trimmed.hasPrefix(".testTarget(") {
                endOfTarget = String(line.prefix { $0 == " " }) + "),"
                while kept.last?.drop(while: { $0 == " " }).hasPrefix("//") == true { kept.removeLast() }
                continue
            }
            kept.append(line)
        }
        return kept.joined(separator: "\n")
    }

    // MARK: - The files as they are

    @Test func sharedSectionsAreTheSame() throws {
        #expect(try Self.faultsOfSharedSections(frontPage: frontPage(), guide: guide(), license: text("LICENSE")) == [])
    }

    @Test func theFrontPageNamesNoAPI() throws {
        #expect(try Self.publicNames(outsideOfSharedSections: frontPage()) == [])
    }

    @Test func theFrontPageSaysWhatAnAppTakes() throws {
        let howToAdd = try #require(Self.body("How to add it", of: frontPage()))
        for said in ["`Sources/LazyReorder`", "no dependencies", "neither the demo nor the tests", "](Sources/LazyReorder/README.md"] {
            #expect(howToAdd.contains(said), "\(said)")
        }
    }

    @Test func theGuideStandsAlone() throws {
        #expect(try Self.faultsOfGuide(guide()) == [])
    }

    @Test func neitherPageKnowsOnlyVerticalLists() throws {
        #expect(try Self.proseOfVerticalListsAlone(frontPage()) == [])
        #expect(try Self.proseOfVerticalListsAlone(guide()) == [])
    }

    @Test func everyLinkLeadsSomewhere() throws {
        let dead = try Self.deadLinks(frontPage: frontPage(), guide: guide()) {
            FileManager.default.fileExists(atPath: Self.root.appending(path: $0).path)
        }
        #expect(dead == [])
    }

    /// The guide names the examples on the web, as they are not beside it in every way to take the library.
    @Test func everyLinkOfTheGuideToTheExamplesLeadsToAHeading() throws {
        let page = "https://github.com/aslandev2k/LazyReorder/blob/main/Examples/README.md#"
        let named = try Self.links(guide()).filter { $0.contains("/Examples/") }, anchors = try Self.anchors(text("Examples/README.md"))
        #expect(!named.isEmpty)
        #expect(named.filter { !$0.hasPrefix(page) || !anchors.contains(String($0.dropFirst(page.count))) } == [])
    }

    @Test func theArchiveHasTheManifestOfTheLibrary() throws {
        #expect(try Self.manifestOfLibrary(text("Package.swift")) == text("Archive/Package.swift"))
    }

    // MARK: - The rules refuse

    @Test func eachRuleRefusesAWrongText() {
        let license = "MIT License"
        let shared = Self.sharedHeadings.map { "## \($0)\n\nThe same.\n" }.joined() + "## License\n\n"
        let page = "# Title\n\n" + shared
        func faults(_ frontPage: String, _ guide: String) -> [String] {
            Self.faultsOfSharedSections(frontPage: frontPage, guide: guide, license: license)
        }
        #expect(faults(page + "See [it](LICENSE).", page + license) == [])
        #expect(faults(page, page.replacing("The same.", with: "Not quite.") + license) != [])
        let linked = page.replacing("The same.", with: "[The same](#requirements).")
        #expect(faults(linked, linked + license) != [])
        #expect(faults(page + "## Groups\n", page + license + "\n## Groups\n") != [])
        #expect(faults(page, page + "Another license") != [])

        #expect(Self.publicNames(outsideOfSharedSections: "## The shortest example\n`lazyReorderHandle`") == [])
        #expect(Self.publicNames(outsideOfSharedSections: "Run `LazyReorderDemo`, take LazyReorder.") == [])
        #expect(Self.publicNames(outsideOfSharedSections: "## More\n`lazyReorderHandle` and `LazyReorderMove`").count == 2)

        for word in ["The Demo shows it.", "Measured here.", "See STANDARDS.md."] {
            #expect(Self.faultsOfGuide(word).filter { !$0.hasPrefix("no section") }.count == 1, "\(word)")
        }
        #expect(Self.faultsOfGuide("## Groups\n").contains("no section Headings"))

        #expect(Self.proseOfVerticalListsAlone("A `LazyVStack` or a `LazyHStack`.\n\n```swift\nLazyVStack {}\n```\n") == [])
        #expect(Self.proseOfVerticalListsAlone("A `LazyVStack`.\n\nA `LazyHStack`.").count == 1)
        #expect(Self.proseOfVerticalListsAlone("| a `LazyVStack` |\n| a `LazyHStack` |").count == 1)

        let guide = "## Groups\n"
        func dead(_ frontPage: String, _ guide: String) -> [String] {
            Self.deadLinks(frontPage: frontPage, guide: guide) { ["LICENSE", "Sources/LazyReorder/README.md"].contains($0) }
        }
        #expect(dead("[a](LICENSE) [b](Sources/LazyReorder/README.md#groups)", guide + "[c](#groups) [d](https://swift.org)") == [])
        for link in ["[a](LICENSE)", "[b](#headings)", "[c](../Package.swift)"] {
            #expect(dead("", guide + link).count == 1, "in the guide: \(link)")
        }
        for link in ["[a](NOTICE)", "[b](#groups)", "[c](Sources/LazyReorder/README.md#headings)", "[d](LICENSE#groups)"] {
            #expect(dead(link, guide).count == 1, "on the front page: \(link)")
        }

        let manifest = """
            // swift-tools-version: 6.4
            platforms: [.macOS(.v27)],
            targets: [
                .target(name: "A", swiftSettings: [.defaultIsolation(MainActor.self)]),
                // Not a product.
                .executableTarget(
                    name: "Demo",
                    dependencies: ["A"]
                ),
                .testTarget(
                    name: "ATests"
                ),
            ]
            """
        let alone = """
            // swift-tools-version: 6.4
            platforms: [.macOS(.v27)],
            targets: [
                .target(name: "A", swiftSettings: [.defaultIsolation(MainActor.self)]),
            ]
            """
        #expect(Self.manifestOfLibrary(manifest) == alone)
        for (old, new) in [("6.4", "6.5"), (".v27", ".v28"), ("MainActor.self", "nil"), ("targets: [", "targets: [\n    .target(name: \"B\"),")] {
            #expect(Self.manifestOfLibrary(manifest.replacing(old, with: new)) != alone, "\(new)")
        }
    }
}
