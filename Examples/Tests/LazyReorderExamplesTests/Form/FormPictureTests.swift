import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The pictures of the page, at the sizes it is made for.
    struct FormPictureTests {
        @Test(arguments: [("smallest", 870, 720), ("beside-the-sidebar", 1_050, 800), ("largest", 1_600, 1_000)])
        func thePageAtRestHeldRefusedAndAfterADrop(name: String, width: Int, height: Int) async throws {
            let page = try await HiddenPageWindow(FormPage(), size: CGSize(width: width, height: height))
            defer { page.close() }
            try await page.writePicture(named: "form-rest-\(name)")

            let place = try page.point(in: "age", x: 0.3, y: 0.2)
            try await page.hold("grip of machine", at: place)
            try await page.writePicture(named: "form-held-\(name)")
            try await page.drag(to: try page.point(in: "welcome", x: 0.3, y: 0.2))
            try await page.waitUntil("the reason is read") { page.isShown("The welcome always comes first. Try below it.") }
            try await page.writePicture(named: "form-refused-\(name)")
            try await page.drag(to: place)
            try await page.release()
            try await page.writePicture(named: "form-dropped-\(name)")
        }

        @Test func theRestOfTheForm() async throws {
            let page = try await HiddenPageWindow(FormPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            try await page.click("grip of age")
            try await page.writePicture(named: "form-selected")
            try await page.click("Show 5. Which day were you here?")
            try await page.writePicture(named: "form-second-section")
            try await page.click("Show 9. What was broken, and where was it?")
            try await page.writePicture(named: "form-depending-question")
            try await page.click("Show May we keep your answers?")
            try await page.writePicture(named: "form-closing")
            try await page.click("Show 7. How much fun was it?")
            let title = try #require(page.shownElements.first { $0.label == "Question" && $0.value == "How much fun was it?" })
            try await page.press(at: CGPoint(x: title.frame.maxX - 4, y: title.frame.midY))
            try await page.release()
            try await page.type(" Really?")
            try await page.writePicture(named: "form-field-edited")
            try await page.click("Show 3. Did you come with your school?")
            try await page.hold("grip of school", at: try page.point(in: "machine", x: 0.6, y: 0.8))
            try await page.waitUntil("the library refuses it") { page.isShown("Question 4 waits for it. Put that one back first.") }
            try await page.writePicture(named: "form-held-tall-refused-by-the-library")
            try await page.pressEscape()
            try await page.release()
        }

        @Test func whatIsSeldomSeen() async throws {
            let page = try await HiddenPageWindow(FormPage(), size: CGSize(width: 1_050, height: 800))
            defer { page.close() }
            try await page.hold("grip of meal", at: try page.point(in: "age", x: 0.3, y: 0.2))
            try await page.waitUntil("no section takes it") { page.isShown("Put the question it goes with into the form first.") }
            try await page.writePicture(named: "form-held-fits-nowhere")
            try await page.pressEscape()
            try await page.release()
            try await page.click("Show every kind")
            try await page.writePicture(named: "form-kinds-open")
            try await page.click("Show only Message")
            try await page.writePicture(named: "form-one-kind")
            try await page.dragAndDrop("grip of lost", to: try page.point(in: "age", x: 0.3, y: 0.2))
            try await page.writePicture(named: "form-library-empty")
            try await page.click("Lock form")
            try await page.writePicture(named: "form-locked")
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
