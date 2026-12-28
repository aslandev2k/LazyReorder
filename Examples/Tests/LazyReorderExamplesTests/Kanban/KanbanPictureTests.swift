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
            // Right above the pointer, where the held card is, and away from the edges of the column.
            let row = try page.frame(of: "PAY-134")
            let above = CGRect(x: row.minX + 12, y: row.minY + row.height * 0.8 - 44, width: row.width - 24, height: 32)
            func litCount() throws -> Int { try page.picture().count(in: above) { $0.red > 0.24 && $0.red < 0.5 && $0.red - $0.blue > 0.06 } }
            let held = try litCount()
            try await page.pressEscape()
            let rest = try litCount()
            #expect(held > rest + 10_000, "the held card is lit")
            try await page.hold("PAY-142", at: try page.point(in: "PAY-124", y: 0.8))
            try await page.writePicture(named: "kanban-refused-\(name)")
            try await page.pressEscape()
        }

        /// The held card is as wide as the column, so the reason has to stand elsewhere than the card.
        @Test(arguments: [
            ("PAY-142", "PAY-124", "Testing only takes cards from Review.", "kanban-refused-at-the-foot"),
            // A card with a title of three lines, over the first column.
            ("PAY-131", "PAY-171", "Backlog doesn't take cards from Review.", "kanban-refused-by-backlog"),
        ])
        func theReasonIsReadWhereverInTheColumnTheCardIsHeld(_ cardID: String, _ firstInColumn: String, _ words: String, _ pictureName: String) async throws {
            let page = try await HiddenPageWindow(KanbanPage(), size: CGSize(width: 870, height: 720))
            defer { page.close() }
            // It starts folded at this width.
            if !page.isShown(firstInColumn) { try await page.click("Unfold Backlog") }
            try await page.waitUntilStill()
            let column = try page.frame(of: firstInColumn)
            func seenPartOfReason() async throws -> Int {
                let reason = try #require(page.shownElements.first { $0.texts.contains { text in text.contains(words) } })
                #expect(CGRect(x: 0, y: 0, width: 870, height: 720).contains(reason.frame), "all of it is on the page")
                return try await page.stillPicture().count(in: reason.frame) { $0.red > 0.9 && $0.green > 0.88 && $0.blue > 0.8 }
            }
            // Where the words of the footer are.
            let foot = CGRect(x: column.midX - 30, y: 720 - KanbanGrid.footerHeight / 2 - 9, width: 60, height: 18)
            func groundCount() throws -> Int { try page.picture().count(in: foot) { $0.red < 0.13 && $0.green < 0.11 } }
            #expect(try groundCount() > 2_000)
            try await page.hold(cardID, at: CGPoint(x: column.midX, y: column.minY + 20))
            let whole = try await seenPartOfReason()
            #expect(whole > 10_000)
            // Down to the last points of the column.
            let lowest = 720 - KanbanGrid.footerHeight - 4
            for y in Array(stride(from: column.minY + 60, to: lowest, by: 40)) + [lowest] {
                try await page.drag(to: CGPoint(x: column.midX, y: y))
                let seen = try await seenPartOfReason()
                #expect(seen > whole * 97 / 100, "the reason is covered with the pointer at \(y)")
            }
            #expect(try groundCount() < 40, "the words at the foot of the page are under the held card")
            try await page.writePicture(named: pictureName)
            try await page.pressEscape()
        }

        @Test func theOtherStatesOfThePage() async throws {
            let page = try await HiddenPageWindow(KanbanPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            // A pinned, urgent card over the wrong place of a column that takes it.
            try await page.hold("PAY-138", at: try page.point(in: "PAY-129", y: 0.6))
            try await page.writePicture(named: "kanban-wrong-place")
            // Where it may go: on top.
            let onTop = try page.point(in: "PAY-134", y: 0.2)
            try await page.drag(to: onTop)
            try await page.writePicture(named: "kanban-pinned-held")
            let held = CGRect(x: onTop.x - 60, y: onTop.y - 30, width: 120, height: 60)
            #expect(try page.picture().count(in: held) { $0.red > 0.21 && $0.red < 0.4 && $0.red - $0.blue > 0.07 } > 10_000, "it stays warm in the hand")
            try await page.pressEscape()
            // At the edge of the window the note goes as far to the side as it has to.
            try await page.hold("PAY-142", at: CGPoint(x: 1_000, y: 500))
            try await page.writePicture(named: "kanban-strip-refuses")
            try await page.pressEscape()
            // Testing is empty then, and the strip has the pulse behind it.
            try await page.dragAndDrop("PAY-124", to: CGPoint(x: 1_000, y: 500))
            try await page.writePicture(named: "kanban-after-the-drop")
            try await page.click("PAY-142")
            try await page.writePicture(named: "kanban-selected")
            try await page.click("Ada Lindqvist")
            try await page.writePicture(named: "kanban-filtered")
            try await page.click("Show all")
            try await page.click("Find a card")
            try await page.type("pay-13")
            try await page.writePicture(named: "kanban-searched")
            try await page.click("Show all")
            try await page.click("What to try")
            try await page.waitUntil("the sheet is there") { page.isShown("Pick up a card") }
            try await page.writePicture(named: "kanban-what-to-try")
        }

        @Test func thePageStandsInItsWindowWithItsThumbnail() async throws {
            let window = try await HiddenPageWindow(ExamplesWindow { $0.content }, size: CGSize(width: 1_100, height: 772), hasTitleBar: true)
            defer { window.close() }
            // The smallest the app's window gets: 720 points below the title bar. The controls are below the title bar, and take a click there.
            try await window.click("Read only")
            let isReadOnly = window.isShown("Read only is on. All cards stay where they are.")
            #expect(isReadOnly)
            try await window.writePicture(named: "kanban-in-the-window")
        }
    }
}
