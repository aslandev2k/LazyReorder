import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// Pictures of the page to look at, each with what has to be seen in it.
    struct SprintPictureTests {
        private static let sizes = [
            "smallest": CGSize(width: 870, height: 720), "start": CGSize(width: 1_050, height: 800), "largest": CGSize(width: 1_600, height: 1_000),
        ]

        private func isCoral(_ color: PagePicture.Color) -> Bool { color.red > 0.95 && color.green > 0.55 && color.green < 0.7 && color.blue < 0.6 }

        /// Takes an issue near its title, as people do, and holds it over a heading or the upper half of another one.
        private func hold(_ issueID: String, over otherID: String, in page: HiddenPageWindow) async throws {
            try await page.press(at: try page.point(in: issueID, x: 0.25, y: 0.7))
            let point = try page.point(in: otherID, x: 0.4, y: 0.3)
            // The name of a heading is short: right of it, so that the card is not half out of the window.
            try await page.drag(to: otherID.hasPrefix("Sprint") ? CGPoint(x: point.x + 120, y: point.y) : point)
        }

        @Test(arguments: ["smallest", "start", "largest"]) func thePageAtRestAndWithAnIssueHeld(sizeName: String) async throws {
            let size = try #require(Self.sizes[sizeName])
            let page = try await HiddenPageWindow(SprintPage(), size: size)
            defer { page.close() }
            let rest = try await page.stillPicture()
            try await page.writePicture(named: "sprint-\(sizeName)-rest")
            for corner in [CGPoint(x: 1, y: 1), CGPoint(x: size.width - 1, y: size.height - 1)] {
                #expect(rest.color(at: corner).blue > 0.15 && rest.color(at: corner).red < 0.2, "blue up to the edge")
            }

            // Over a place that takes it: 3 points into room for 3. All of the card is in view in the smallest window too.
            try await hold("FT-252", over: "Sprint 24", in: page)
            try await page.waitUntil("the sprint would take it") { page.isShown("Drop it here") }
            try await page.writePicture(named: "sprint-\(sizeName)-held")
            let taken = try await page.stillPicture()
            try await page.pressEscape()
            try await page.release()
            // Over the same sprint, which refuses 8 points.
            try await hold("FT-243", over: "Sprint 24", in: page)
            try await page.waitUntil("the sprint says why not") { page.isShown("Sprint 24 has room for 3 points, and this one has 8.") }
            try await page.writePicture(named: "sprint-\(sizeName)-refused")
            let refused = try await page.stillPicture()
            #expect(refused.count(where: isCoral) > taken.count(where: isCoral) + 20_000, "more than the bar alone: the reason on the held card")
            try await page.pressEscape()
            try await page.release()
        }

        @Test func theHeadingThatOpensUnderAnIssueAndWhatIsLeftOfIt() async throws {
            let page = try await HiddenPageWindow(SprintPage(), size: CGSize(width: 1_050, height: 1_500))
            defer { page.close() }
            try await page.hold("FT-232", at: CGPoint(x: 300, y: try page.point(in: "Sprint 26").y))
            try await page.writePicture(named: "sprint-heading")
            try await page.waitUntil("it opens") { page.isShown("Drop it here, as the first one of Sprint 26") }
            try await page.writePicture(named: "sprint-opened")
            try await page.release()
            try await page.writePicture(named: "sprint-dropped")
            try await page.click("FT-227")
            try await page.click("What to try")
            try await page.writePicture(named: "sprint-notes")
            try await page.click("Got it")
            try await page.click("Finish sprint")
            try await page.writePicture(named: "sprint-completed")
            try await page.click("Find an issue or a person")
            try await page.type("pier")
            try await page.writePicture(named: "sprint-search")
        }

        @Test func aPlaceThatRefusesInTheSameSprintAndWhatIsSaidAfterIt() async throws {
            let page = try await HiddenPageWindow(SprintPage(), size: CGSize(width: 1_050, height: 1_000))
            defer { page.close() }
            try await hold("FT-248", over: "FT-226", in: page)
            try await page.writePicture(named: "sprint-line")
            try await page.pressEscape()
            try await page.release()
            try await hold("FT-226", over: "FT-224", in: page)
            try await page.writePicture(named: "sprint-waits-refused")
            try await page.release()
            try await page.writePicture(named: "sprint-waits-after")
            let isSaid = page.isShown("Nothing moved. This one waits for")
            #expect(isSaid)
        }

        @Test func theNotesInTheSmallestWindow() async throws {
            let page = try await HiddenPageWindow(SprintPage(), size: CGSize(width: 870, height: 720))
            defer { page.close() }
            try await page.click("What to try")
            try await page.writePicture(named: "sprint-smallest-notes")
        }

        @Test func theThumbnail() async throws {
            let page = try await HiddenPageWindow(SprintThumbnail().frame(width: 44, height: 30), size: CGSize(width: 60, height: 46))
            defer { page.close() }
            try await page.writePicture(named: "sprint-thumbnail")
            let picture = try await page.stillPicture()
            let coralCount = picture.count(where: isCoral)
            #expect(coralCount > 0, "what does not fit")
        }
    }
}
