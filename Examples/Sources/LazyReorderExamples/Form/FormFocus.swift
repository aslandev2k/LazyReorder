import SwiftUI

/// What has the keyboard: the lists, whose keys select and move blocks, or one field.
enum FormFocus: Hashable {
    case lists
    case title(blockID: String)
    case helpText(blockID: String)
    case option(blockID: String, optionID: String)
    case gradeName(blockID: String, isHighest: Bool)
    /// A field at the right. A date has three.
    case answer(_ answerID: String)

    var isTextField: Bool { self != .lists }

    /// The block whose field has the keyboard.
    var editedBlockID: String? {
        switch self {
        case .title(let blockID), .helpText(let blockID), .option(let blockID, _), .gradeName(let blockID, _): blockID
        case .lists, .answer: nil
        }
    }
}

extension FormEditor {
    /// A block that comes to the other list gets a new row there, and a field in it loses the keyboard. It is given back
    /// once that row is there.
    func keepingFocus(_ focus: FocusState<FormFocus?>.Binding, _ change: () -> Void) {
        let focused = focus.wrappedValue
        change()
        if let focused { Task { focus.wrappedValue = focused } }
    }
}

extension FormEditor {
    /// The new option is empty, so its field gets the keyboard.
    func addOption(toBlockID blockID: String, focusing focus: FocusState<FormFocus?>.Binding) {
        guard let optionID = addOption(toBlockID: blockID) else { return }
        // Its field is there once the row is evaluated again.
        Task { focus.wrappedValue = .option(blockID: blockID, optionID: optionID) }
    }
}

/// The keys of the lists. They are a field's own while one is edited.
///
/// It is a view beside the lists that has the keyboard, and not the lists: those would take it from a field at each press
/// on them, also when a block is dragged by its grip.
struct FormKeys: View {
    let editor: FormEditor
    @FocusState.Binding var focus: FormFocus?

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .focusable(!editor.isFormLocked)
            .focused($focus, equals: .lists)
            .focusEffectDisabled()
            .accessibilityHidden(true)
            .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
                guard focus == .lists else { return .ignored }
                let moves = press.modifiers.contains(.option)
                switch press.key {
                case .upArrow: moves ? editor.moveSelected(stepsForward: -1) : editor.selectNeighbor(stepsForward: -1)
                case .downArrow: moves ? editor.moveSelected(stepsForward: 1) : editor.selectNeighbor(stepsForward: 1)
                case .leftArrow: moves ? editor.moveSelectedToBank() : editor.selectFirst(inBank: true)
                default: moves ? editor.moveSelectedIntoForm() : editor.selectFirst(inBank: false)
                }
                return .handled
            }
            // The key above Return comes as this character, which is not that of `.delete`.
            .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7f}")]) { _ in
                guard focus == .lists, let blockID = editor.selectedBlockID else { return .ignored }
                editor.delete(blockID)
                return .handled
            }
            .background {
                Button("Duplicate") { if let blockID = editor.selectedBlockID { editor.duplicate(blockID) } }
                    .keyboardShortcut("d", modifiers: .command)
                    .disabled(focus != .lists || editor.selectedBlockID == nil)
                    .opacity(0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}
