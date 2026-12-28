import SwiftUI
import Testing
@testable import LazyReorderExamples

struct PersonPictureTests {
    private typealias Picture = PersonPicture<Text>

    @Test func theInitialsAreThoseOfTheFirstAndTheLastWord() {
        #expect(Picture.initials(of: "Ada Lovelace") == "AL")
        #expect(Picture.initials(of: "  maria de la  Cruz ") == "MC")
        #expect(Picture.initials(of: "Prince") == "P")
        #expect(Picture.initials(of: "") == "")
    }

    @Test func aPersonHasOneColorOfThoseThereAre() {
        let names = ["Ada Lovelace", "Grace Hopper", "Alan Turing", "Edsger Dijkstra", "Barbara Liskov"]
        let indices = names.map { Picture.colorIndex(of: $0, colorCount: 6) }
        #expect(indices.allSatisfy { (0..<6).contains($0) } && Set(indices).count > 1)
        // The same at each start of the app, so it is written down here.
        #expect(Picture.colorIndex(of: "Ada", colorCount: 1_000) == 662)
        // A name long enough to run over the numbers.
        #expect((0..<6).contains(Picture.colorIndex(of: String(repeating: "Lovelace ", count: 100), colorCount: 6)))
    }
}
