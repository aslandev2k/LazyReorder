import Foundation
import Testing
@testable import LazyReorderExamples

extension ExamplePage {
    /// The folder of the page, as its list of features stands in it.
    var folder: String { rawValue.capitalized }
}

/// The lists of what each page uses of the library: they name all of its public names that the code of the page uses, and
/// no other. Both are read as text, so nothing here knows how a page is built.
struct ReadmeFeatureListTests {
    private static let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    private static let pages = examples.appending(path: "Sources/LazyReorderExamples")

    private static func text(_ file: URL) throws -> String { try String(contentsOf: file, encoding: .utf8) }
    private static func list(of page: ExamplePage) -> URL { pages.appending(path: "\(page.folder)/README.md") }

    /// The Swift files of a folder without their comments, which may name what is not used.
    private static func code(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
            .map { try text($0).replacing(/\/\/[^\n]*/, with: "") }
    }

    /// A word is taken with `\w+` alone: for `\b` there is no border at the dot of `move.source`.
    private static func words(_ pattern: Regex<(Substring, Substring)>, in text: String) -> Set<String> {
        Set(text.matches(of: pattern).map { String($0.1) })
    }

    // MARK: - The library

    /// The labels between the parentheses that open at `start`, not those of calls inside of them, and the labels of the
    /// closures that follow. It reads a declaration as well as a call.
    private static func labels(from start: String.Index, in text: String) -> Set<String> {
        func end(of start: String.Index, keeping outer: inout String) -> String.Index {
            var depth = 0, index = start
            while index < text.endIndex {
                let character = text[index]
                if ")]}".contains(character) { depth -= 1 }
                if depth <= 1 { outer.append(character) }
                if "([{".contains(character) { depth += 1 }
                index = text.index(after: index)
                if depth == 0 { break }
            }
            return index
        }
        var outer = "", skipped = ""
        var index = end(of: start, keeping: &outer)
        var labels = words(/[(,]\s*(?:@\w+\s+)*(\w+)(?:\s+\w+)?\s*:/, in: outer)
        while let closure = text[index...].prefixMatch(of: /\s*(?:(\w+)\s*:\s*)?\{/) {
            if let label = closure.1 { labels.insert(String(label)) }
            index = end(of: text.index(before: closure.range.upperBound), keeping: &skipped)
        }
        return labels
    }

    private struct LibraryNames {
        /// Types and modifiers.
        var callables: Set<String> = []
        /// Read behind a dot.
        var members: Set<String> = []
        /// What a call can be given, without the plain words that every call has.
        var labels: Set<String> = []
        var all: Set<String> { callables.union(members).union(labels) }
    }

    private static let library: LibraryNames = {
        var names = LibraryNames()
        for file in (try? code(in: examples.deletingLastPathComponent().appending(path: "Sources/LazyReorder"))) ?? [] {
            let modifiers = words(/public func (lazyReorder\w+)/, in: file)
            names.callables.formUnion(modifiers.union(words(/public (?:struct|enum) (\w+)/, in: file)))
            names.members.formUnion(words(/public (?:static )?(?:let|var|func) (\w+)/, in: file).subtracting(modifiers))
            for match in file.matches(of: /public enum [\s\S]*?\n\}/) { names.members.formUnion(words(/\bcase (\w+)/, in: String(match.output))) }
            for declaration in file.matches(of: /public (?:func|init)[^(]*/) { names.labels.formUnion(labels(from: declaration.range.upperBound, in: file)) }
        }
        // Every view has a body.
        names.members.remove("body")
        names.labels.subtract(["_", "for", "in", "of", "to", "items", "move", "row", "content"])
        return names
    }()

    // MARK: - What a page uses

    private struct Use {
        var used: Set<String> = []
        /// The page has a name of its own that is written the same, and the text does not tell which of the two is meant.
        var unclear: Set<String> = []
    }

    /// Names that a page declares too, and yet uses those of the library: looked up in its code.
    private static let libraryNamesThatThePageDeclaresToo: [ExamplePage: Set<String>] = [
        .sprint: ["apply", "isOpenedByDrag"], .form: ["length"], .trip: ["apply", "isTargeted", "length"],
    ]

    private static func use(by page: ExamplePage) throws -> Use {
        let own = try code(in: pages.appending(path: page.folder)).joined(separator: "\n")
        let ownWords = words(/(\w+)/, in: own)
        // Of the shared files those that the page uses, by what they declare.
        let shared = try code(in: pages.appending(path: "Shared")).filter { file in
            !words(/(?:struct|class|enum) (\w+)/, in: file).union(words(/\n {4}func (\w+)/, in: file)).isDisjoint(with: ownWords)
        }
        let code = ([own] + shared).joined(separator: "\n")

        var use = Use()
        use.used = library.callables.intersection(words(/(\w+)/, in: code))
        // A page can call a type by a name of its own.
        let called = library.callables.union(words(/typealias (\w+) = LazyReorder/, in: code))
        for call in code.matches(of: /(\w+)\(/) where called.contains(String(call.1)) {
            use.used.formUnion(labels(from: code.index(before: call.range.upperBound), in: code).intersection(library.labels))
        }
        let read = library.members.intersection(words(/\.(\w+)/, in: code))
        // Behind the place of a move it is the library's in any case.
        let clear = read.subtracting(words(/\b(?:let|var|func|case) (\w+)/, in: code)).union(read.intersection(words(/\.(?:source|destination)\??\.(\w+)/, in: code)))
        use.used.formUnion(clear.union(read.intersection(libraryNamesThatThePageDeclaresToo[page] ?? [])))
        use.unclear = read.subtracting(use.used)
        return use
    }

    /// The names of the library that a text has in code font, in a sentence or in a block.
    private static func names(inCodeOf text: String) -> Set<String> {
        let code = text.components(separatedBy: "`").enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element).joined(separator: " ")
        return words(/(\w+)/, in: code).intersection(library.all)
    }

    // MARK: - The rules

    @Test func thePublicNamesOfTheLibraryAreFound() {
        // One of each kind: a type, a modifier, a property, a case, a label of a modifier, of a view and of a move.
        for name in ["LazyReorderMove", "lazyReorderStyle", "nextItemID", "began", "whenDragEnds", "showsDropPulse", "opensGroupAfter", "isOpen", "stepsForward"] {
            #expect(Self.library.all.contains(name), "\(name)")
        }
        #expect(Self.library.all.isDisjoint(with: ["body", "for", "state", "status", "DragState"]))
    }

    @Test(arguments: ExamplePage.allCases) func aPageListsAllThatItUsesOfTheLibraryAndNothingElse(_ page: ExamplePage) throws {
        let use = try Self.use(by: page), named = Self.names(inCodeOf: try Self.text(Self.list(of: page)))
        #expect(use.used.count > 20)
        #expect(use.used.subtracting(named).sorted() == [], "used by the page, and not in its list")
        #expect(named.subtracting(use.used).subtracting(use.unclear).sorted() == [], "in the list, and not used by the page")
    }

    @Test(arguments: ExamplePage.allCases) func eachEntryOfAListNamesTheLibraryAndLeadsToAFile(_ page: ExamplePage) throws {
        let parts = try Self.text(Self.list(of: page)).components(separatedBy: "\n## Without any code here\n")
        try #require(parts.count == 2)
        #expect(parts[1].contains("\n- "))
        let entries = parts[0].components(separatedBy: "\n### ").dropFirst()
        #expect(entries.count > 10)
        for entry in entries {
            #expect(entry.contains(/\]\([\w.\/]+\.swift\)/) && !Self.names(inCodeOf: entry).isEmpty, "\(entry.prefix { $0 != "\n" })")
        }
    }

    @Test func theOverviewLeadsFromEachPublicNameToThePagesThatUseIt() throws {
        let rows = try Self.text(Self.examples.appending(path: "README.md")).split(separator: "\n").filter { $0.hasPrefix("| `") }
            .map { $0.split(separator: "|").map(String.init) }
        let uses = try ExamplePage.allCases.map { page in (page, try Self.use(by: page)) }
        for name in Self.library.all.sorted() {
            let found = rows.filter { Self.names(inCodeOf: $0[0]).contains(name) }
            #expect(found.count == 1, "\(name)")
            guard let pages = found.first?[1] else { continue }
            for (page, use) in uses where !use.unclear.contains(name) {
                #expect(pages.contains("/\(page.folder)/README.md)") == use.used.contains(name), "\(name), \(page.title)")
            }
            #expect(pages.contains("/README.md)") != pages.contains("](../Sources/LazyReorder/README.md#"), "\(name): a page, else the guide")
        }
    }

    @Test func everyLinkLeadsSomewhere() throws {
        func anchors(_ text: String) -> Set<String> {
            // As the site of the repository makes them.
            Set(text.matches(of: /\n#+ ([^\n]+)/).map { heading in
                heading.1.lowercased().filter { $0.isLetter || $0.isNumber || " -_".contains($0) }.replacing(" ", with: "-")
            })
        }
        for file in [Self.examples.appending(path: "README.md")] + ExamplePage.allCases.map(Self.list) {
            let text = try Self.text(file), links = Self.words(/\]\(([^)\s]+)\)/, in: text)
            #expect(links.count > 5)
            for link in links {
                let parts = link.split(separator: "#", maxSplits: 1).map(String.init)
                let target = file.deletingLastPathComponent().appending(path: parts[0]).standardizedFileURL
                #expect(FileManager.default.fileExists(atPath: target.path), "\(link)")
                if parts.count > 1 { #expect(anchors((try? Self.text(target)) ?? "").contains(parts[1]), "\(link)") }
            }
        }
    }

    /// Else each build of the examples warns of them.
    @Test func thePackageLeavesTheListsOut() throws {
        let manifest = try Self.text(Self.examples.appending(path: "Package.swift"))
        for page in ExamplePage.allCases { #expect(manifest.contains("\"\(page.folder)/README.md\"")) }
    }
}
