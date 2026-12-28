import AppKit
import LazyReorder
import SwiftUI
import Testing
@testable import LazyReorderExamples

extension HiddenWindowPageTests {
    /// The page with mouse and key events, as a person has it.
    struct FormDragTests {
        private static let size = CGSize(width: 1_050, height: 1_100)
        private static let blockIDs = FormData.start.groups.flatMap(\.blocks).map(\.id)

        private func open(height: CGFloat = size.height) async throws -> HiddenPageWindow {
            try await HiddenPageWindow(FormPage(), size: CGSize(width: Self.size.width, height: height))
        }

        /// The blocks on screen of the library and of the form, from the top.
        private func order(_ page: HiddenPageWindow) -> (bank: [String], form: [String]) {
            let shown = page.shownElements.filter { Self.blockIDs.contains($0.identifier) }.sorted { $0.frame.minY < $1.frame.minY }
            let columns = FormColumns(pageWidth: Self.size.width), split = columns.margin + columns.bankWidth
            return (shown.filter { $0.frame.midX < split }.map(\.identifier), shown.filter { $0.frame.midX > split }.map(\.identifier))
        }

        /// What the grip of a block says, such as "Question 3, Pick one".
        private func gripLabel(of blockID: String, _ page: HiddenPageWindow) -> String {
            page.shownElements.first { $0.identifier == "grip of \(blockID)" }?.label ?? "not shown"
        }

        private func text(of label: String, in blockID: String, _ page: HiddenPageWindow) throws -> String {
            let frame = try page.frame(of: blockID)
            return page.shownElements.first { $0.label == label && frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }?.value ?? "no field"
        }

        private func click(_ label: String, in blockID: String, _ page: HiddenPageWindow) async throws {
            let frame = try page.frame(of: blockID)
            let element = try #require(page.shownElements.first { $0.label == label && frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) })
            try await page.press(at: CGPoint(x: element.frame.midX, y: element.frame.midY))
            try await page.release()
        }

        @Test func aDropFromTheLibraryLandsAtTheLineAndIsUndoneAndRedone() async throws {
            let page = try await open()
            defer { page.close() }
            let start = order(page)
            #expect(start.form.starts(with: ["welcome", "name", "age", "school"]))
            #expect(gripLabel(of: "age", page) == "Question 2, Pick one" && gripLabel(of: "machine", page) == "Short answer")

            try await page.dragAndDrop("grip of machine", to: try page.point(in: "age", x: 0.12, y: 0.2))
            #expect(order(page).form.starts(with: ["welcome", "name", "machine", "age"]) && !order(page).bank.contains("machine"))
            #expect(gripLabel(of: "machine", page) == "Question 2, Short answer" && gripLabel(of: "age", page) == "Question 3, Pick one")

            try await page.pressKey("z", modifiers: .command)
            #expect(order(page) == start)
            #expect(gripLabel(of: "age", page) == "Question 2, Pick one")
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(order(page).form.starts(with: ["welcome", "name", "machine", "age"]))
        }

        @Test func aBlockGoesToAnotherSectionAndBackIntoTheLibrary() async throws {
            let page = try await open(height: 1_700)
            defer { page.close() }
            // Up past the heading of its section, among those of the section above.
            try await page.dragAndDrop("grip of museum", to: try page.point(in: "age", x: 0.12, y: 0.2))
            #expect(order(page).form.starts(with: ["welcome", "name", "museum", "age"]))
            try await page.dragAndDrop("grip of museum", to: try page.point(in: "machine", y: 0.2))
            #expect(order(page).bank.starts(with: ["travel", "museum", "machine"]) && order(page).form.starts(with: ["welcome", "name", "age"]))

            try await page.pressKey("z", modifiers: .command)
            #expect(order(page).form.starts(with: ["welcome", "name", "museum", "age"]) && !order(page).bank.contains("museum"))
            try await page.pressKey("z", modifiers: .command)
            #expect(order(page).form.starts(with: ["welcome", "name", "age", "school", "class", "museum"]))
            try await page.pressKey("z", modifiers: [.command, .shift])
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(order(page).bank.starts(with: ["travel", "museum", "machine"]))
        }

        @Test func theNumbersAreRightInTheFirstPictureAfterTheRelease() async throws {
            let page = try await open()
            defer { page.close() }
            let place = try page.point(in: "age", x: 0.12, y: 0.2)
            try await page.hold("grip of machine", at: place)
            let up = try #require(NSEvent.mouseEvent(
                with: .leftMouseUp, location: CGPoint(x: place.x, y: Self.size.height - place.y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: page.window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: 0
            ))
            // No turn of the main thread between the release and the look at the page.
            page.window.sendEvent(up)
            page.host.layoutSubtreeIfNeeded()
            let labels = [gripLabel(of: "machine", page), gripLabel(of: "age", page)]
            #expect(labels == ["Question 2, Short answer", "Question 3, Pick one"])
            try await page.waitUntilStill()
        }

        @Test func aRefusedPlaceSaysWhyWhileTheBlockIsHeldAndTakesNothing() async throws {
            let page = try await open()
            defer { page.close() }
            let start = order(page), reason = "It has to follow question 3. Try below that one."
            try await page.hold("grip of class", at: try page.point(in: "age", x: 0.12, y: 0.2))
            try await page.waitUntil("the reason is read") { page.isShown(reason) }
            try await page.drag(to: try page.point(in: "welcome", x: 0.12, y: 0.2))
            try await page.waitUntil("the reason of the new place") { page.isShown("The welcome always comes first. Try below it.") && !page.isShown(reason) }
            try await page.release()
            #expect(order(page) == start)
            let isSaidAfter = page.isShown("The welcome always comes first.") || page.isShown("Moved")
            #expect(!isSaidAfter)
        }

        @Test func theWelcomeIsNotDragged() async throws {
            let page = try await open()
            defer { page.close() }
            let start = order(page)
            try await page.dragAndDrop("grip of welcome", to: try page.point(in: "age", x: 0.12, y: 0.8))
            #expect(order(page) == start)
        }

        @Test func escapeLetsTheBlockGoAndMovesNothing() async throws {
            let page = try await open()
            defer { page.close() }
            let start = order(page), rest = try await page.stillPicture()
            try await page.hold("grip of machine", at: try page.point(in: "age", x: 0.12, y: 0.2))
            let held = try await page.stillPicture()
            try await page.pressEscape()
            let after = try await page.stillPicture()
            #expect(held != rest && after == rest, "the picture, the line and the marks are gone")
            try await page.release()
            #expect(order(page) == start)
        }

        @Test func onlyTheGripDragsAndWhatIsInABlockWorks() async throws {
            let page = try await open()
            defer { page.close() }
            let start = order(page), place = try page.point(in: "welcome", y: 0.9)
            // Beside the grip: on the block itself, on its text, on a button.
            for label in ["Question", "Help text", "Remove 5 to 7"] {
                let frame = try page.frame(of: "age")
                let element = try #require(page.shownElements.first { $0.label == label && frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) })
                try await page.press(at: CGPoint(x: element.frame.midX, y: element.frame.midY))
                try await page.drag(to: place)
                try await page.release()
                #expect(order(page) == start, "a press on \(label)")
            }
            try await page.press(at: try page.point(in: "age", x: 0.985, y: 0.6))
            try await page.drag(to: place)
            try await page.release()
            #expect(order(page) == start)

            // The same way by the grip does move it.
            try await page.dragAndDrop("grip of age", to: place)
            #expect(order(page).form.starts(with: ["welcome", "age", "name"]))

            try await click("Remove 5 to 7", in: "age", page)
            #expect(page.shownFrame(of: "Remove 5 to 7") == nil)
        }

        @Test func aBlockGrowsWithItsTextAndItsOptionsAndTheRestFollows() async throws {
            let page = try await open()
            defer { page.close() }
            func gapBelowName() throws -> CGFloat { try page.frame(of: "age").minY - page.frame(of: "name").maxY }
            let name = try page.frame(of: "name"), age = try page.frame(of: "age"), gap = try gapBelowName()

            try await click("Question", in: "name", page)
            try await page.pressKey(.rightArrow)
            try await page.type(" you may write as much as you like here, and then some more of it")
            let grown = try page.frame(of: "name")
            #expect(grown.minY == name.minY && grown.height > name.height + 15)
            #expect(try gapBelowName() == gap, "what is below follows")
            #expect(try page.frame(of: "age").height == age.height)

            let before = try page.frame(of: "age"), below = try page.frame(of: "school")
            try await click("Add an option", in: "age", page)
            let after = try page.frame(of: "age")
            #expect(after.minY == before.minY && after.height > before.height + 20)
            #expect(try page.frame(of: "school").minY - below.minY == after.height - before.height)
            // The new option has the keyboard.
            try await page.type("99 or older")
            #expect(page.isShown("Remove 99 or older"))
        }

        @Test func commandZIsTheFieldsWhileOneTypesAndThePagesElse() async throws {
            let page = try await open()
            defer { page.close() }
            try await page.dragAndDrop("grip of machine", to: try page.point(in: "age", x: 0.12, y: 0.2))
            try await click("Question", in: "name", page)
            try await page.type("Who")
            #expect(try text(of: "Question", in: "name", page).contains("Who"))
            try await page.pressKey("z", modifiers: .command)
            #expect(order(page).form.starts(with: ["welcome", "name", "machine", "age"]), "the move is not undone")
            // The page left the keys alone, so the app's Edit menu has them. A test has no menu, so this does what it does.
            let fieldUndo = try #require(page.window.firstResponder?.undoManager)
            #expect(fieldUndo.canUndo)
            fieldUndo.undo()
            try await page.waitUntilStill()
            #expect(try text(of: "Question", in: "name", page) == "What should we call you?", "the typing is undone")

            try await page.click("grip of name")
            try await page.pressKey("z", modifiers: .command)
            #expect(order(page).form.starts(with: ["welcome", "name", "age"]))
        }

        @Test func aFieldThatHadTheKeyboardHasItAgainInTheForm() async throws {
            let page = try await open()
            defer { page.close() }
            try await click("Question", in: "machine", page)
            try await page.dragAndDrop("grip of machine", to: try page.point(in: "age", x: 0.12, y: 0.2))
            #expect(order(page).form.starts(with: ["welcome", "name", "machine", "age"]))
            // All of the text is selected, so what is typed takes its place.
            try await page.type("Gears or wheels")
            let typed = try text(of: "Question", in: "machine", page)
            #expect(typed == "Gears or wheels")
        }

        /// A test can't open a menu, so the entries of the block's menu stand beside the lists, as the buttons they are.
        private struct ListsBesideTheMenu: View {
            let blockID: String
            @State private var editor = FormEditor()
            @State private var drag = FormDragState()
            @FocusState private var focus: FormFocus?

            var body: some View {
                HStack(spacing: 0) {
                    FormBank(editor: editor, drag: drag, refusals: RefusalReasons(), focus: $focus).frame(width: 240)
                    FormSections(editor: editor, drag: drag, refusals: RefusalReasons(), focus: $focus)
                    if let block = editor.questionnaire.block(withID: blockID) {
                        VStack { FormBlockMenu(block: block, isInBank: true, editor: editor, focus: $focus) }.frame(width: 200)
                    }
                }
                .lazyReorderContainer(for: FormBlock.self, in: editor.questionnaire.groups.map(\.id)) { editor.perform($0) }
            }
        }

        @Test func aFieldHasTheKeyboardAgainWhenTheMenuMovesItsBlockOutOfView() async throws {
            let page = try await HiddenPageWindow(ListsBesideTheMenu(blockID: "machine"), size: CGSize(width: 1_050, height: 700))
            defer { page.close() }
            #expect(page.shownFrame(of: "consent") == nil, "the end of the form is out of view, and its rows are not there")
            try await click("Question", in: "machine", page)
            try await page.click("Move to “Closing”")
            #expect(gripLabel(of: "machine", page) == "Question 12, Short answer")
            try await page.type("Gears or wheels")
            #expect(try text(of: "Question", in: "machine", page) == "Gears or wheels")
        }

        @Test func theKeysMoveIntoTheFormAndBackIntoTheLibrary() async throws {
            let page = try await open(height: 2_800)
            defer { page.close() }
            try await page.click("grip of machine")
            try await page.pressKey(.rightArrow, modifiers: .option)
            #expect(gripLabel(of: "machine", page) == "Question 5, Short answer" && !order(page).bank.contains("machine"))
            try await page.pressKey(.leftArrow, modifiers: .option)
            #expect(gripLabel(of: "machine", page) == "Short answer" && !order(page).form.contains("machine"))
            try await page.pressKey("z", modifiers: .command)
            #expect(gripLabel(of: "machine", page) == "Question 5, Short answer")
            try await page.pressKey("z", modifiers: .command)
            #expect(gripLabel(of: "machine", page) == "Short answer" && !order(page).form.contains("machine"))
            try await page.pressKey("z", modifiers: [.command, .shift])
            #expect(gripLabel(of: "machine", page) == "Question 5, Short answer")
        }

        @Test func theKeysSelectAndMoveAndDuplicateAndDelete() async throws {
            let page = try await open()
            defer { page.close() }
            try await page.click("grip of name")
            try await page.pressKey(.downArrow, modifiers: .option)
            #expect(gripLabel(of: "name", page) == "Question 2, Short answer")
            try await page.pressKey(.upArrow, modifiers: .option)
            #expect(gripLabel(of: "name", page) == "Question 1, Short answer")
            try await page.pressKey(.upArrow, modifiers: .option)
            #expect(page.isShown("The welcome always comes first. Try below it."))
            try await page.pressKey(.downArrow)
            try await page.pressKey("d", modifiers: .command)
            #expect(gripLabel(of: "school", page) == "Question 4, Pick one", "a copy of the block below stands before it")
            try await page.pressKey(.delete)
            #expect(gripLabel(of: "school", page) == "Question 3, Pick one")
        }

        @Test func theVisitorSeesAQuestionOnceItsAnswerIsGiven() async throws {
            let page = try await open()
            defer { page.close() }
            let answer = "Answer to Which school, and which class?"
            #expect(page.shownFrame(of: answer) == nil)
            // The first "Yes" of the form is that of question 3.
            let yes = try #require(page.shownElements.filter { $0.label == "Answer Yes" }.min { $0.frame.minY < $1.frame.minY })
            try await page.press(at: CGPoint(x: yes.frame.midX, y: yes.frame.midY))
            try await page.release()
            #expect(page.shownFrame(of: answer) != nil)
        }

        @Test func lockingTheFormTurnsDraggingAndEditingOffAndTheFormCanStillBeFilledIn() async throws {
            let page = try await open()
            defer { page.close() }
            let start = order(page)
            try await page.click("Lock form")
            try await page.dragAndDrop("grip of machine", to: try page.point(in: "age", x: 0.12, y: 0.2))
            #expect(order(page) == start)
            try await page.press(at: try page.point(in: "name", x: 0.4, y: 0.35))
            try await page.release()
            try await page.type("x")
            #expect(page.shownElements.contains { $0.value == "What should we call you?" || $0.label == "What should we call you?" })
            try await page.click("Answer to What should we call you?")
            try await page.type("Ada")
            #expect(page.shownElements.contains { $0.value == "Ada" })

            try await page.click("Unlock form")
            try await page.dragAndDrop("grip of machine", to: try page.point(in: "age", x: 0.12, y: 0.2))
            #expect(order(page).form.contains("machine"))
        }
    }
}
