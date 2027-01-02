import Foundation
import Testing
@testable import LazyReorderDemo

struct DemoCommandTests {
    @Test func readsWhatIsAsked() throws {
        #expect(try DemoCommand.parse([]) == .window)
        #expect(try DemoCommand.parse(["--help"]) == .help)
        #expect(try DemoCommand.parse(["--probe"]) == .probe)
        #expect(try DemoCommand.parse(["--measure", "system"]) == .measure(.init()))
        #expect(try DemoCommand.parse(["--measure", "library"]) == .measure(.init(provider: .library, mouse: .queue)))
        #expect(try DemoCommand.parse(["--measure", "closing", "--drops", "3"]) == .measure(.init(provider: .library, drops: 3, mouse: .queue, closesOpenedGroup: true)))
        #expect(try DemoCommand.parse(["--measure", "library", "--mouse", "pointer"]) == .measure(.init(provider: .library, mouse: .pointer)))
        #expect(try DemoCommand.parse(["--measure", "library", "--whole-screen"]) == .measure(.init(provider: .library, mouse: .queue, recordsWholeScreen: true)))
        #expect(try DemoCommand.parse(["--measure", "library", "--picture", "decorated"]) == .measure(.init(provider: .library, mouse: .queue, hasDecoratedPicture: true)))
        #expect(try DemoCommand.parse(["--measure", "library", "--rows", "handle"]) == .measure(.init(provider: .library, mouse: .queue, hasHandles: true)))
        #expect(try DemoCommand.parse(["--measure", "library", "--lists", "across"]) == .measure(.init(provider: .library, mouse: .queue, goesToOtherList: true)))
        #expect(try DemoCommand.parse(["--measure", "library", "--list-axis", "horizontal"]) == .measure(.init(provider: .library, mouse: .queue, listAxis: .horizontal)))
        #expect(try DemoCommand.parse(["--check", "horizontal"]) == .check(.horizontal))
        #expect(try DemoCommand.parse(["--scroll"]) == .scroll(drops: 20) && DemoCommand.parse(["--scroll", "--drops", "3"]) == .scroll(drops: 3))
        #expect(try DemoCommand.parse(["--scroll", "--readers", "light"]) == .scroll(drops: 20, readers: .light) && DemoCommand.parse(["--scroll", "--readers", "slow"]) == .scroll(drops: 20, readers: .slow))
        #expect(try DemoCommand.parse(["--first-press"]) == .firstPress(.same))
        #expect(try DemoCommand.parse(["--first-press", "--heights", "mixed"]) == .firstPress(.mixed))
        #expect(try DemoCommand.parse(["--measure", "system", "--drops", "4", "--mouse", "queue", "--heights", "mixed", "--file", "a.json"])
            == .measure(.init(provider: .system, drops: 4, mouse: .queue, heights: .mixed, outputPath: "a.json")))
    }

    @Test(arguments: [["--drag"], ["--measure"], ["--measure", "none"], ["--measure", "system", "--drops", "0"], ["--measure", "system", "--mouse"], ["--probe", "x"],
                      ["--measure", "system", "--whole-screen"], ["--first-press", "--drops", "2"], ["--first-press", "--heights"], ["--scroll", "--drops", "0"], ["--scroll", "--heights", "same"], ["--scroll", "--readers"], ["--scroll", "--readers", "fast"], ["--scroll", "--readers", "light", "--drops", "3"],
                      ["--measure", "system", "--picture", "decorated"], ["--measure", "closing", "--picture", "decorated"], ["--measure", "library", "--picture"],
                      ["--measure", "library", "--picture", "plain"], ["--measure", "system", "--rows", "handle"], ["--measure", "library", "--rows", "plain"],
                      ["--measure", "closing", "--lists", "across"], ["--measure", "library", "--lists"], ["--measure", "library", "--rows", "handle", "--lists", "across"],
                      ["--measure", "system", "--list-axis", "horizontal"], ["--measure", "closing", "--list-axis", "horizontal"], ["--measure", "library", "--list-axis"],
                      ["--measure", "library", "--list-axis", "sideways"], ["--measure", "library", "--list-axis", "horizontal", "--rows", "handle"],
                      ["--measure", "library", "--list-axis", "horizontal", "--lists", "across"]] as [[String]])
    func refusesUnknownArguments(arguments: [String]) {
        #expect(throws: DemoCommand.UsageError.self) { try DemoCommand.parse(arguments) }
    }
}
