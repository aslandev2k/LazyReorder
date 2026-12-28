import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The pictures of the page, at the sizes it is made for.
    struct FormPictureTests {
        @Test(arguments: [("smallest", 870, 720), ("beside-the-sidebar", 1_050, 800), ("largest", 1_600, 1_000)])
        func thePageAtRestHeldAndRefused(name: String, width: Int, height: Int) async throws {
            let page = try await HiddenPageWindow(FormPage(), size: CGSize(width: width, height: height))
            defer { page.close() }
            try await page.writePicture(named: "form-rest-\(name)")

            try await page.hold("edge of machine", at: try page.point(in: "age", x: 0.12, y: 0.2))
            try await page.writePicture(named: "form-held-\(name)")
            try await page.drag(to: try page.point(in: "welcome", x: 0.12, y: 0.2))
            try await page.waitUntil("the reason is read") { page.isShown("Nothing goes before the welcome.") }
            try await page.writePicture(named: "form-refused-\(name)")
            try await page.pressEscape()
            try await page.release()
        }

        @Test func theRestOfTheFormAndWhatIsSeldomSeen() async throws {
            let page = try await HiddenPageWindow(FormPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            try await page.click("Show 5. Which day were you here?")
            try await page.writePicture(named: "form-second-section")
            try await page.click("Show 9. What was broken, and where was it?")
            try await page.writePicture(named: "form-notched-block")
            try await page.click("Show May we keep your answers?")
            try await page.writePicture(named: "form-closing")
            try await page.click("Show 7. How much fun was it?")
            try await page.press(at: try page.point(in: "fun", x: 0.88, y: 0.12))
            try await page.release()
            try await page.type(" Really?")
            try await page.writePicture(named: "form-field-edited")
            try await page.click("Show 3. Did you come with your school?")
            try await page.hold("edge of school", at: try page.point(in: "machine", x: 0.6, y: 0.8))
            try await page.waitUntil("the box refuses it") { page.isShown("Take that one out first.") }
            try await page.writePicture(named: "form-held-tall-refused-by-the-box")
            try await page.pressEscape()
            try await page.release()
            try await page.click("Show only Date")
            try await page.click("Preview only")
            try await page.writePicture(named: "form-preview-only")
            try await page.click("What to try")
            try await page.writePicture(named: "form-what-to-try")
        }

        @Test func theSmallDrawingOfThePage() async throws {
            let page = try await HiddenPageWindow(FormThumbnail().frame(width: 44, height: 30).scaleEffect(6), size: CGSize(width: 320, height: 220))
            defer { page.close() }
            try await page.writePicture(named: "form-thumbnail")
        }
    }
}
