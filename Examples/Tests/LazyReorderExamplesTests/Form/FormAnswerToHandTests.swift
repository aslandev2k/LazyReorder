import AppKit
import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// What the page says and shows to the one who works with it: at rest, in a block, while one is held and after a drop.
    struct FormAnswerToHandTests {
        private func open(width: CGFloat = 1_050, height: CGFloat = 1_100) async throws -> HiddenPageWindow {
            try await HiddenPageWindow(FormPage(), size: CGSize(width: width, height: height))
        }

        private func blockFrames(_ page: HiddenPageWindow) -> [String: CGRect] {
            let blockIDs = Set(FormData.start.groups.flatMap(\.blocks).map(\.id))
            return Dictionary(page.shownElements.filter { blockIDs.contains($0.identifier) }.map { ($0.identifier, $0.frame) }) { first, _ in first }
        }

        @Test func aDropIsToldWithUndoBesideIt() async throws {
            let page = try await open()
            defer { page.close() }
            #expect(page.isShown("Drag one into the form") && page.shownFrame(of: "Undo this") == nil)
            try await page.dragAndDrop("grip of machine", to: try page.point(in: "age", x: 0.12, y: 0.2))
            #expect(page.isShown("Moved to “About you”. It is question 2 now."))
            #expect(page.isShown("17 to choose from") && !page.isShown("Drag one into the form"), "nobody has to be told any more")
            try await page.click("Undo this")
            let isBack = page.shownElements.contains { $0.identifier == "grip of machine" && $0.label == "Short answer" }
            #expect(isBack && page.isShown("Undone.") && page.shownFrame(of: "Undo this") == nil)
        }

        @Test func eachSectionSaysIfTheHeldBlockFitsIn() async throws {
            let page = try await open(height: 1_900)
            defer { page.close() }
            #expect(page.isShown("Room for 2 more questions") && page.isShown("Room for 1 more question"))
            try await page.hold("grip of machine", at: try page.point(in: "age", x: 0.12, y: 0.2))
            try await page.waitUntil("the section says it") { page.isShown("Let go to place it") }
            #expect(page.isShown("It fits in here") && !page.isShown("It can’t go here") && !page.isShown("Room for"))
            try await page.drag(to: try page.point(in: "welcome", x: 0.12, y: 0.2))
            try await page.waitUntil("the place is refused") { page.isShown("The welcome always comes first. Try below it.") && !page.isShown("Let go to place it") }
            try await page.pressEscape()
            try await page.release()
            #expect(page.isShown("Room for 2 more questions") && !page.isShown("It fits in here"))

            // This one waits for a question that is not in the form.
            try await page.hold("grip of meal", at: try page.point(in: "age", x: 0.12, y: 0.2))
            try await page.waitUntil("no section takes it") { page.isShown("It can’t go here") && !page.isShown("It fits in here") }
            #expect(page.isShown("Put the question it goes with into the form first."))
            try await page.pressEscape()
            try await page.release()
        }

        /// The reason stands right below the name of the section, and goes with the held block, which may hide that line.
        @Test(arguments: [870, 1_050, 1_600]) func theReasonStandsBelowTheNameOfItsGroupAndWithTheHeldBlock(width: Int) async throws {
            let page = try await open(width: CGFloat(width), height: 1_000)
            defer { page.close() }
            let rest = blockFrames(page)
            func expectReason(_ reason: String, below name: String, at pointer: CGPoint) async throws -> CGRect {
                try await page.waitUntil("the reason is read") { page.isShown(reason) }
                let title = try page.frame(of: name), line = try page.frame(of: reason)
                #expect(line.minX == title.minX && line.minY >= title.maxY && line.minY < title.maxY + 8, "\(reason): \(line), \(title)")
                // A plate the color of bone below the block, on which nothing else is.
                let below = CGRect(x: pointer.x - 20, y: pointer.y, width: 180, height: 180)
                let bonePointCount = try await page.stillPicture().count(in: below) { $0.red > 0.9 && $0.green > 0.85 && $0.blue > 0.75 }
                #expect(bonePointCount > 6_000, "\(reason): \(bonePointCount)")
                #expect(blockFrames(page) == rest, "nothing moves for it")
                return line
            }
            let first = try page.point(in: "welcome", x: 0.12, y: 0.2)
            try await page.hold("grip of machine", at: first)
            let line = try await expectReason("The welcome always comes first. Try below it.", below: "About you", at: first)
            // The held block is whole: it lies over that line, and nothing cuts it.
            let heldPointCount = try await page.stillPicture().count(in: line) { $0.blue > 0.22 && $0.red < 0.35 && $0.green < 0.2 }
            #expect(heldPointCount > 1_000)
            try await page.pressEscape()
            try await page.release()
            let library = try page.point(in: "travel", x: 0.5, y: 0.5)
            try await page.hold("grip of school", at: library)
            _ = try await expectReason("Question 4 waits for it. Put that one back first.", below: "Question library", at: library)
            try await page.pressEscape()
            try await page.release()
        }

        @Test func whatEditsABlockShowsInTheBlockOneWorksInAndNothingMovesForIt() async throws {
            let page = try await open()
            defer { page.close() }
            let rest = blockFrames(page), remove = try page.frame(of: "Remove 5 to 7")
            func isButtonSeen() async throws -> Bool {
                let picture = try await page.stillPicture(), ground = picture.color(at: CGPoint(x: remove.minX + 1, y: remove.minY + 1))
                return picture.count(in: remove) { abs($0.red - ground.red) > 0.15 } > 10
            }
            let isSeenAtRest = try await isButtonSeen()
            #expect(!isSeenAtRest)
            try await page.click("grip of age")
            let isSeenWhenSelected = try await isButtonSeen()
            #expect(isSeenWhenSelected)
            #expect(blockFrames(page) == rest)

            try await page.hold("grip of machine", at: try page.point(in: "age", x: 0.12, y: 0.2))
            try await page.waitUntil("it is held") { page.isShown("Let go to place it") }
            #expect(blockFrames(page) == rest, "no block has another size or place while one is held")
            try await page.pressEscape()
            try await page.release()
        }

        @Test(arguments: [870, 1_050, 1_600]) func noTitleIsCut(width: Int) async throws {
            let page = try await open(width: CGFloat(width), height: 3_200)
            defer { page.close() }
            let descriptor = try #require(NSFont.systemFont(ofSize: 15, weight: .semibold).fontDescriptor.withDesign(.rounded))
            let small = try #require(NSFont.systemFont(ofSize: 14, weight: .semibold).fontDescriptor.withDesign(.rounded))
            let columns = FormColumns(pageWidth: CGFloat(width)), split = columns.margin + columns.bankWidth
            let titles = page.shownElements.filter { $0.label == "Question" && $0.value != "Hello, explorer!" }
            #expect(titles.count > 25)
            for title in titles {
                let font = try #require(title.frame.minX < split ? NSFont(descriptor: small, size: 14) : NSFont(descriptor: descriptor, size: 15))
                let needed = (title.value as NSString).boundingRect(
                    with: CGSize(width: title.frame.width, height: .infinity), options: .usesLineFragmentOrigin, attributes: [.font: font]
                )
                #expect(title.frame.height >= needed.height - 2, "\(title.value): \(title.frame.height) of \(needed.height)")
            }
        }

        @Test func wordsThatAreMissingAreSaidAndAClickLeadsThere() async throws {
            let page = try await open(height: 800)
            defer { page.close() }
            #expect(page.isShown("Ready for visitors"))
            let frame = try page.frame(of: "age")
            let add = try #require(page.shownElements.first { $0.label == "Add an option" && frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) })
            try await page.press(at: CGPoint(x: add.frame.midX, y: add.frame.midY))
            try await page.release()
            #expect(page.isShown("1 block still needs words") && !page.isShown("Ready for visitors"))
            try await page.click("Show May we keep your answers?")
            #expect(page.shownFrame(of: "age") == nil, "it is out of view")
            let link = try #require(page.shownElements.first { $0.label.contains("still needs words") })
            try await page.press(at: CGPoint(x: link.frame.midX, y: link.frame.midY))
            try await page.release()
            #expect(page.shownFrame(of: "age") != nil)
        }
    }
}
