import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page as it looks, for people. What a picture must have in it is asked too.
    struct SupportPictureTests {
        private static func isPaper(_ color: PagePicture.Color) -> Bool { color.red > 0.96 && color.green > 0.93 && (0.85...0.91).contains(color.blue) }
        private static func isLamp(_ color: PagePicture.Color) -> Bool { color.red > 0.98 && (0.76...0.82).contains(color.green) && color.blue < 0.34 }

        /// How bright the ground of a person's card is in its lamp, at the upper edge beside the circle.
        private static func brightness(of person: SupportPerson, on page: HiddenPageWindow) throws -> Double {
            let color = try page.picture().color(at: page.point(in: person.name, x: 0.28, y: 0.06))
            return color.red - color.blue
        }

        @Test func lampsGoOnForThoseWhoCanTakeTheHeldRequestAndOutForTheOthers() async throws {
            let page = try await SupportPageTests.open(), people = SupportStartData.people
            defer { page.close() }
            let request = try SupportPageTests.waiting(.billing), row = try page.frame(of: "\(request.id)")
            try await page.writePicture(named: "support-1050x800-rest")
            let light = try people.map { try Self.brightness(of: $0, on: page) }
            #expect(light[2] > light[0] && light[0] > light[3] + 0.02, "at rest the light is as the room in their day: \(light)")
            let atRest = try page.picture()
            #expect(atRest.count(where: Self.isPaper) < 100 && atRest.count(where: Self.isLamp) < 3_000, "little yellow while nothing is held")

            try await page.hold("\(request.id)", at: CGPoint(x: row.midX, y: row.midY + 24))
            try await Task.sleep(for: .seconds(0.4))
            let heldLight = try people.map { try Self.brightness(of: $0, on: page) }
            for place in people.indices {
                let canHelp = [0, 2].contains(place)
                #expect(canHelp ? heldLight[place] > light[place] + 0.05 : heldLight[place] < 0, "\(people[place].name): \(light), then \(heldLight)")
            }
            try await page.writePicture(named: "support-1050x800-held")

            try await page.drag(to: try SupportPageTests.end(ofListOf: 3, on: page))
            try await Task.sleep(for: .seconds(0.4))
            let held = try page.picture(), paper = held.count(where: Self.isPaper)
            #expect(paper > 30_000 && paper < 288 * 68 * 4, "a note of light paper: \(paper) pixels of it")
            #expect(held.count(where: Self.isLamp) > atRest.count(where: Self.isLamp) + 8_000, "an edge of light around the one who would get it")
            try await page.writePicture(named: "support-1050x800-held-takes")

            try await page.drag(to: try SupportPageTests.end(ofListOf: 4, on: page))
            try await Task.sleep(for: .seconds(0.4))
            try await page.writePicture(named: "support-1050x800-held-refused")
            try await page.drag(to: try page.point(in: "39655", x: 0.4, y: 0.25))
            try await Task.sleep(for: .seconds(0.4))
            try await page.writePicture(named: "support-1050x800-held-refused-place")
            try await page.pressEscape()
            try await page.release()

            // From a person over the queue, which says that it takes it back.
            try await page.hold("39731", at: try page.point(in: "\(request.id)", x: 0.6, y: 0.25))
            try await page.waitUntil("the queue says so") { page.isShown("Let go to put it back") }
            try await Task.sleep(for: .seconds(0.4))
            try await page.writePicture(named: "support-1050x800-held-back-to-queue")
            try await page.pressEscape()
            try await page.release()
        }

        @Test func picturesOfWhatComesAfterAMove() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let request = try SupportPageTests.waiting(.billing)
            try await page.dragAndDrop("\(request.id)", to: try SupportPageTests.end(ofListOf: 3, on: page))
            let isUndoThere = page.isShown("Undo")
            #expect(isUndoThere)
            // The pulse of the drop, and the save.
            try await Task.sleep(for: .seconds(0.9))
            try await page.writePicture(named: "support-1050x800-dropped")
            try await page.click("Share out the 10 most important")
            try await Task.sleep(for: .seconds(0.9))
            try await page.writePicture(named: "support-1050x800-shared-out")

            try await page.click("Good to know")
            try await page.click("Connection fails")
            try await Task.sleep(for: .seconds(0.4))
            try await page.writePicture(named: "support-1050x800-notes")
            try await page.click("Close the notes")
            try await page.click("39655")
            try await page.pressKey("0")
            try await page.waitUntil("the save fails") { page.isShown("Not saved") }
            try await Task.sleep(for: .seconds(0.4))
            try await page.writePicture(named: "support-1050x800-save-failed")
        }

        @Test func aListThatHasScrolledCutsNoRow() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let request = try SupportPageTests.waiting(.billing)
            try await page.dragAndDrop("\(request.id)", to: try SupportPageTests.end(ofListOf: 1, on: page))
            try await page.waitUntil("the new last row is seen") { page.isShown("2 more above") }
            try await Task.sleep(for: .seconds(0.9))
            let picture = try page.picture(), priya = try page.frame(of: "Priya Raman"), last = try page.frame(of: "\(request.id)")
            /// The brightest point of a part of the list, at the left, where the subjects begin.
            func brightest(from top: CGFloat, to bottom: CGFloat) -> Double {
                var most = 0.0
                for x in stride(from: priya.maxX + 8, to: priya.maxX + 150, by: 0.5) {
                    for y in stride(from: top, to: bottom, by: 0.5) { most = max(most, picture.color(at: CGPoint(x: x, y: y)).red) }
                }
                return most
            }
            #expect(brightest(from: priya.minY + 2, to: priya.minY + 11) < 0.4, "nothing of the row above")
            #expect(brightest(from: last.minY, to: last.maxY) > 0.8, "the dropped one is there to be read")
            try await page.writePicture(named: "support-1050x800-scrolled")
        }

        @Test func picturesOfASearch() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            try await page.click("Refunds")
            try await page.click("Search")
            try await page.type("casa")
            try await Task.sleep(for: .seconds(0.4))
            try await page.writePicture(named: "support-1050x800-searched")
            try await page.type("zzz")
            try await page.waitUntil("nothing is found") { page.isShown("No request like this") }
            try await Task.sleep(for: .seconds(0.4))
            try await page.writePicture(named: "support-1050x800-nothing-found")
            try await page.click("Show all requests")
            try await page.waitUntil("all are back") { page.isShown("Important") && !page.isShown("No request like this") }
        }

        @Test func picturesOfTheSmallestAndTheLargestSize() async throws {
            for size in [CGSize(width: 870, height: 720), CGSize(width: 1_600, height: 1_000)] {
                let page = try await SupportPageTests.open(size: size)
                defer { page.close() }
                try await page.writePicture(named: "support-\(Int(size.width))x\(Int(size.height))-rest")
                let request = try SupportPageTests.waiting(.billing)
                try await page.hold("\(request.id)", at: try page.point(in: "39655", x: 0.45, y: 0.75))
                try await Task.sleep(for: .seconds(0.4))
                try await page.writePicture(named: "support-\(Int(size.width))x\(Int(size.height))-held")
                try await page.pressEscape()
                try await page.release()
            }
        }

        @Test func pictureOfTheThumbnail() async throws {
            let page = try await HiddenPageWindow(SupportThumbnail().frame(width: 44, height: 30).scaleEffect(4), size: CGSize(width: 220, height: 160))
            defer { page.close() }
            try await page.writePicture(named: "support-thumbnail")
        }
    }
}
