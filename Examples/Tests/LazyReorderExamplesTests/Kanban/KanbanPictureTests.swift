import CoreGraphics
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page to look at, at the sizes the window can have, at rest and while a card is held.
    struct KanbanPictureTests {
        @Test(arguments: [("smallest", 870, 720), ("beside-the-sidebar", 1_050, 800), ("largest", 1_600, 1_000)])
        func everyColumnIsSeenAtRestAndWhileACardIsHeld(_ name: String, _ width: CGFloat, _ height: CGFloat) async throws {
            let page = try await HiddenPageWindow(KanbanPage(), size: CGSize(width: width, height: height))
            defer { page.close() }
            for columnID in KanbanColumnID.allCases {
                let head = try #require(page.shownElements.first { $0.label.hasPrefix("\(columnID.title), ") }, "\(columnID)")
                #expect(head.frame.minX >= 0 && head.frame.maxX <= width, "\(columnID) is in the window")
            }
            try await page.writePicture(named: "kanban-rest-\(name)")
            try await page.hold("PAY-142", at: try page.point(in: "PAY-134", y: 0.8))
            try await page.writePicture(named: "kanban-held-\(name)")
            // Beside the line, where the sheet hangs: it is bone-white, where the row is ink.
            let line = try page.frame(of: "PAY-134").maxY
            let sheet = CGRect(x: try page.frame(of: "PAY-134").midX, y: line - 60, width: 20, height: 100)
            let boneCount = try page.picture().count(in: sheet) { $0.red > 0.85 && $0.green > 0.8 && $0.blue > 0.75 }
            #expect(boneCount > 3_000, "the held card is printed on bone")
            try await page.drag(to: try page.point(in: "PAY-124", y: 0.8))
            try await page.writePicture(named: "kanban-refused-\(name)")
            try await page.pressEscape()
        }

        /// The held card is as wide as the column, so the reason has to stand elsewhere than the card.
        @Test(arguments: [
            ("PAY-142", "PAY-124", "Testing takes cards from Review only.", "kanban-refused-at-the-foot"),
            // A card with a title of three lines, over the first column.
            ("PAY-131", "PAY-171", "Review cards go back to Ready first.", "kanban-refused-by-backlog"),
        ])
        func theReasonIsReadWhereverInTheColumnTheCardIsHeld(_ cardID: String, _ firstInColumn: String, _ words: String, _ pictureName: String) async throws {
            let page = try await HiddenPageWindow(KanbanPage(), size: CGSize(width: 870, height: 720))
            defer { page.close() }
            let column = try page.frame(of: firstInColumn)
            func seenPartOfReason() async throws -> Int {
                let reason = try #require(page.shownElements.first { $0.texts.contains { text in text.contains(words) } })
                return try await page.stillPicture().count(in: reason.frame) { $0.red > 0.9 && $0.green < 0.4 && $0.blue < 0.25 }
            }
            try await page.hold(cardID, at: CGPoint(x: column.midX, y: column.minY + 20))
            let whole = try await seenPartOfReason()
            #expect(whole > 10_000)
            for y in stride(from: column.minY + 60, to: 680, by: 40) {
                try await page.drag(to: CGPoint(x: column.midX, y: y))
                let seen = try await seenPartOfReason()
                #expect(seen > whole * 97 / 100, "the reason is covered with the pointer at \(y)")
            }
            // The right end of the footer has words at rest, and only the sheet's stock and type now.
            let ash = try page.picture().count(in: CGRect(x: column.midX, y: 694, width: 60, height: 18)) {
                abs($0.red - 0.627) < 0.02 && abs($0.green - 0.604) < 0.02 && abs($0.blue - 0.549) < 0.02
            }
            #expect(ash < 20, "the footer is under the held card")
            try await page.writePicture(named: pictureName)
            try await page.pressEscape()
        }

        @Test func theOtherStatesOfThePage() async throws {
            let page = try await HiddenPageWindow(KanbanPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            // A pinned, urgent card over the wrong place of a column that takes it.
            try await page.hold("PAY-138", at: try page.point(in: "PAY-166", y: 0.6))
            try await page.writePicture(named: "kanban-wrong-place")
            try await page.pressEscape()
            // The folded column has no room for its reason: it stands over the one beside it.
            try await page.hold("PAY-142", at: CGPoint(x: 1_000, y: 500))
            try await page.writePicture(named: "kanban-strip-refuses")
            try await page.pressEscape()
            // Testing is empty then, and the strip has the pulse behind it.
            try await page.dragAndDrop("PAY-124", to: CGPoint(x: 1_000, y: 500))
            try await page.click("PAY-142")
            try await page.click("Ada Lindqvist")
            try await page.writePicture(named: "kanban-filtered")
            try await page.click("Clear the filter")
            try await page.click("What to try")
            try await page.waitUntil("the sheet is there") { page.isShown("Take a card and look") }
            try await page.writePicture(named: "kanban-what-to-try")
        }

        @Test func thePageStandsInItsWindowWithItsThumbnail() async throws {
            let window = try await HiddenPageWindow(ExamplesWindow { $0.content }, size: CGSize(width: 1_100, height: 772), hasTitleBar: true)
            defer { window.close() }
            // The smallest the app's window gets: 720 points below the title bar. The controls are below the title bar, and take a click there.
            try await window.click("Read only")
            let isReadOnly = window.isShown("Read only. The cards stay where they are.")
            #expect(isReadOnly)
            try await window.writePicture(named: "kanban-in-the-window")
        }
    }
}
