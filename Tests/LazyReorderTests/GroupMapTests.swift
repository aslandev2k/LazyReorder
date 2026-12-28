import Foundation
import Testing

/// `Tests/GroupMap.md` says which tests a change needs. It has to know every source file and every test of the library.
struct GroupMapTests {
    private let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

    /// The lines of the map under a heading, up to the next one.
    private func section(_ heading: String) throws -> [Substring] {
        let lines = try String(contentsOf: tests.deletingLastPathComponent().appending(path: "GroupMap.md"), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
        let start = try #require(lines.firstIndex { $0 == heading }, "the map has no \(heading)")
        return Array(lines[(start + 1)...].prefix { !$0.hasPrefix("## ") })
    }

    /// The table of a section without its head, each row in cells.
    private func rows(_ heading: String) throws -> [[String]] {
        try section(heading).filter { $0.hasPrefix("|") }.dropFirst(2).map { $0.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) } }
    }

    /// What a filter chooses between, at its `|` outside of all brackets.
    private func alternatives(_ filter: Substring) -> [String] {
        var parts = [""], depth = 0
        for letter in filter {
            depth += letter == "(" ? 1 : letter == ")" ? -1 : 0
            if letter == "|", depth == 0 { parts.append("") } else { parts[parts.count - 1].append(letter) }
        }
        return parts
    }

    private func names(_ cell: String) -> [String] { cell.split(separator: ", ").map { $0.replacingOccurrences(of: "`", with: "") } }

    /// The suite of each test and its name, from the source files: its suite is the nearest type or extension above that is indented less.
    private func declared() throws -> [(suite: String, name: String)] {
        var all: [(suite: String, name: String)] = []
        for file in try FileManager.default.contentsOfDirectory(atPath: tests.path) where file.hasSuffix(".swift") {
            var types: [(indent: Int, name: String)] = [], test: Int?
            for line in try String(contentsOf: tests.appending(path: file), encoding: .utf8).split(separator: "\n") {
                let indent = line.prefix { $0 == " " }.count
                if let type = line.firstMatch(of: /^ *(?:@Suite(?:\([^)]*\))? )?(?:private )?(?:nonisolated )?(?:final )?(?:struct|class|extension) (?:\w+\.)*(\w+)/) { types.append((indent, String(type.1))) }
                if line.dropFirst(indent).hasPrefix("@Test") { test = indent }
                if let at = test, let function = line.firstMatch(of: /func (\w+)/) {
                    if let suite = types.last(where: { $0.indent < at }) { all.append((suite.name, String(function.1))) }
                    test = nil
                }
            }
        }
        return all
    }

    @Test func everySourceFileHasARow() throws {
        let sources = tests.deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources/LazyReorder")
        let files = try #require(FileManager.default.enumerator(atPath: sources.path)).compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }
        #expect(files.count > 10, "the sources are not where they are looked for: \(files)")
        let rows = try rows("## Files of Sources/LazyReorder")
        let missing = Set(files).subtracting(rows.flatMap { names($0[0]) }).sorted()
        #expect(missing.isEmpty, "no row in Tests/GroupMap.md for \(missing)")
        let testBatches = try section("## Groups of the library").filter { $0.hasPrefix("### ") }.map { String($0.dropFirst(4)) }
        let named = try rows.flatMap { names($0[1]) } + self.rows("## Files every drag passes through").flatMap { names($0[2]) }
        let unknown = Set(named).subtracting(testBatches + ["by what the change does"]).sorted()
        #expect(unknown.isEmpty, "rows of the map name groups it does not have: \(unknown)")
    }

    @Test func everySuiteIsInATestBatch() throws {
        let declared = try declared()
        #expect(declared.count > 400, "the tests were not all read: \(declared.count)")
        let filters = try section("## Groups of the library").compactMap { $0.firstMatch(of: /\.\*\((.*)\)'/)?.1 }
        let parts = try filters.flatMap(alternatives).map { (text: $0, regex: try Regex($0)) }
        // As a filter sees a test: `Suite/name(`.
        let asFiltered = declared.map { "\($0.suite)/\($0.name)(" }
        let missing = asFiltered.filter { test in !parts.contains { test.contains($0.regex) } }.sorted()
        #expect(missing.isEmpty, "in no group of Tests/GroupMap.md: \(missing)")
        // A name that is none runs nothing and fails nothing, so each one is looked up.
        let unknown = try parts.filter { part in !asFiltered.contains { $0.contains(part.regex) } }.map(\.text)
            + self.rows("## Files every drag passes through").flatMap { names($0[1]) }.filter { name in !declared.contains { $0.name == name } }
        #expect(unknown.isEmpty, "Tests/GroupMap.md names suites or tests that are not there: \(unknown)")
    }
}
