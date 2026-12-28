import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page as it looks, for people. What a picture must have in it is asked too.
    struct SupportPictureTests {
        @Test func theHeldRequestIsABoardingPassAndNotItsRow() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let request = try SupportPageTests.waiting(.billing), row = try page.frame(of: "\(request.id)")
            try await page.writePicture(named: "support-1050x800-rest")
            func isPaper(_ color: PagePicture.Color) -> Bool { color.red > 0.95 && color.green > 0.93 && (0.85...0.95).contains(color.blue) }
            let atRest = try page.picture().count(where: isPaper)

            let place = SupportPageTests.end(ofGate: 3, on: page)
            try await page.hold("\(request.id)", at: place)
            try await Task.sleep(for: .seconds(0.45))
            let held = try page.picture(), paper = held.count(where: isPaper)
            #expect(atRest < 100 && paper > 15_000, "a label of paper: \(paper) pixels of it")
            #expect(paper < Int(row.width * row.height * 4), "smaller than the row")
            try await page.writePicture(named: "support-1050x800-held-takes")

            try await page.drag(to: SupportPageTests.end(ofGate: 2, on: page))
            try await Task.sleep(for: .seconds(0.45))
            try await page.writePicture(named: "support-1050x800-held-refused")
            try await page.drag(to: try page.point(in: "39655", x: 0.4, y: 0.25))
            try await Task.sleep(for: .seconds(0.45))
            try await page.writePicture(named: "support-1050x800-held-refused-place")
            try await page.pressEscape()
            try await page.release()

            // From a gate over the queue, which says that it takes it back.
            try await page.hold("39731", at: try page.point(in: "\(request.id)", x: 0.6, y: 0.25))
            try await page.waitUntil("the queue says so") { page.isShown("LET GO TO PUT IT BACK IN THE QUEUE") }
            try await Task.sleep(for: .seconds(0.45))
            try await page.writePicture(named: "support-1050x800-held-back-to-queue")
            try await page.pressEscape()
            try await page.release()
        }

        @Test func pictureOfTheFlapsWhileTheyTurn() async throws {
            let page = try await SupportPageTests.open()
            defer { page.close() }
            let still = try page.picture()
            try await page.click("Share out 10")
            let turning = try page.picture()
            #expect(turning != still)
            try FileManager.default.createDirectory(at: HiddenPageWindow.picturesFolder, withIntermediateDirectories: true)
            try turning.pngData().write(to: HiddenPageWindow.picturesFolder.appending(path: "support-1050x800-turning.png"))
            try await Task.sleep(for: .seconds(0.9))
            try await page.click("39207")
            try await page.writePicture(named: "support-1050x800-shared-out")
            try await page.click("Connection fails")
            try await page.pressKey("0")
            try await page.waitUntil("the save fails") { page.isShown("NOT SAVED") }
            try await Task.sleep(for: .seconds(0.9))
            try await page.writePicture(named: "support-1050x800-save-failed")

            // A filter turns the whole board.
            try await page.click("Shipping")
            try page.picture().pngData().write(to: HiddenPageWindow.picturesFolder.appending(path: "support-1050x800-turning-filter.png"))
        }

        @Test func picturesOfTheSmallestAndTheLargestSize() async throws {
            for size in [CGSize(width: 870, height: 720), CGSize(width: 1_600, height: 1_000)] {
                let page = try await SupportPageTests.open(size: size)
                defer { page.close() }
                try await page.writePicture(named: "support-\(Int(size.width))x\(Int(size.height))-rest")
                let request = try SupportPageTests.waiting(.refund)
                try await page.hold("\(request.id)", at: try page.point(in: "39207", x: 0.45, y: 0.75))
                try await Task.sleep(for: .seconds(0.45))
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
