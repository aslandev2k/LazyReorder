import LazyReorder
import SwiftUI

typealias FormMove = LazyReorderMove<String, FormGroupID>

/// What was done last, or why it could not be done, for the place below the lists.
struct FormNotice: Equatable {
    let text: String
    /// Whether it tells of a change that Undo takes back.
    let tellsOfChange: Bool
    /// Tells two notices with the same words apart.
    let count: Int
}

/// The form that is put together, and all that can be done with it. A drop, the menu and the keys end in the same places.
@Observable final class FormEditor {
    /// A block that was just put down, for the mark that fades on it. The count tells two landings of one block apart.
    struct Landing: Equatable {
        let blockID: String
        let count: Int
        let time = ContinuousClock.now

        /// A row that is only scrolled back into view later shows nothing of it.
        var isRecent: Bool { time.duration(to: .now) < .milliseconds(300) }
    }

    private(set) var questionnaire = FormData.start
    private(set) var selectedBlockID: String?
    private(set) var notice: FormNotice?
    /// Until the first drop, the page says how to begin.
    private(set) var hasMovedABlock = false
    private(set) var landing: Landing?
    /// The block the lists are asked to show.
    private(set) var blockToShow: Landing?
    /// Shows only one kind of question in the bank.
    var bankKind: FormBlockKind?
    /// Nothing can be changed then. The form can still be filled in, as a visitor does.
    var isFormLocked = false {
        didSet { if isFormLocked { say("The form is locked. You can still fill it in at the right.") } else { hideNotice() } }
    }
    private var noticeCount = 0
    private var undoStack = UndoStack<FormQuestionnaire>()
    private var copyCount = 0

    var shownBankBlocks: [FormBlock] {
        questionnaire.blocks(in: .bank).filter { bankKind == nil || $0.kind == bankKind }
    }

    /// How many questions the library has, or how many of the chosen kind.
    var bankCountSentence: String {
        let count = questionnaire.blocks(in: .bank).count
        guard bankKind != nil else { return "\(count) to choose from" }
        return shownBankBlocks.isEmpty ? "None of this kind left" : "\(shownBankBlocks.count) of \(count) are of this kind"
    }

    // MARK: Moves

    func refusalReason(for move: FormMove) -> String? {
        FormRules.refusalReason(
            forMovingBlockID: move.itemID, toGroupID: move.destination.groupID, indexInGroup: move.destination.indexInGroup, in: questionnaire
        )
    }

    /// The groups that take a block at one of their places at least.
    func groupIDsWithRoom(forBlockID blockID: String) -> Set<FormGroupID> {
        Set(questionnaire.groups.filter { group in
            (0...group.blocks.count { $0.id != blockID }).contains { index in
                FormRules.refusalReason(forMovingBlockID: blockID, toGroupID: group.id, indexInGroup: index, in: questionnaire) == nil
            }
        }.map(\.id))
    }

    /// A move that the rules were asked about: that of a drop.
    func perform(_ move: FormMove) {
        // The data first, so that the first frame is right.
        guard let move = move.apply(to: &questionnaire.groups, items: \.blocks) else { return }
        hasMovedABlock = true
        undoStack.record(move) { move, questionnaire in _ = move.apply(to: &questionnaire.groups, items: \.blocks) }
        if move.destination.groupID == .bank { clearBankKind(hiding: move.itemID) }
        noteLanding(of: move.itemID)
        guard let block = questionnaire.block(withID: move.itemID) else { return }
        if move.destination.groupID == .bank {
            say("Put “\(block.title)” back into the library.", isChange: true)
        } else {
            let place = "Moved to “\(move.destination.groupID.title)”"
            say(questionnaire.questionNumbersByBlockID[move.itemID].map { "\(place). It is question \($0) now." } ?? "\(place).", isChange: true)
        }
    }

    /// A move of the menu or the keys: made only when the rules allow it, else a notice says why not.
    func performIfAllowed(_ move: FormMove?) {
        guard !isFormLocked, let move else { return }
        if let reason = refusalReason(for: move) {
            say(reason)
        } else {
            perform(move)
            show(move.itemID)
        }
    }

    /// One place up or down, at the end of a section into the next one.
    func move(ofBlockID blockID: String, stepsForward: Int) -> FormMove? {
        // One step is one block that is seen, also while the library shows only one kind.
        let shownGroups = questionnaire.groups.map { $0.id == .bank ? FormGroup(id: .bank, blocks: shownBankBlocks) : $0 }
        if let move = FormMove(itemID: blockID, stepsForwardInGroup: stepsForward, in: shownGroups, items: \.blocks) { return move }
        guard let groupID = questionnaire.place(ofBlockID: blockID)?.groupID,
              let section = FormGroupID.sections.firstIndex(of: groupID),
              FormGroupID.sections.indices.contains(section + stepsForward)
        else { return nil }
        let next = FormGroupID.sections[section + stepsForward]
        let nextBlockID = stepsForward > 0 ? questionnaire.blocks(in: next).first?.id : nil
        return FormMove(itemID: blockID, toGroupID: next, beforeItemID: nextBlockID, in: questionnaire.groups, items: \.blocks)
    }

    /// To the end of a group, before the consent when that is there.
    func move(ofBlockID blockID: String, toEndOfGroupID groupID: FormGroupID) -> FormMove? {
        let consentID = questionnaire.blocks(in: groupID).last { $0.kind == .consent }?.id
        return FormMove(itemID: blockID, toGroupID: groupID, beforeItemID: consentID, in: questionnaire.groups, items: \.blocks)
    }

    func moveSelected(stepsForward: Int) {
        guard let selectedBlockID else { return }
        performIfAllowed(move(ofBlockID: selectedBlockID, stepsForward: stepsForward))
    }

    func moveSelectedToBank() {
        guard let selectedBlockID, questionnaire.place(ofBlockID: selectedBlockID)?.groupID != .bank else { return }
        performIfAllowed(move(ofBlockID: selectedBlockID, toEndOfGroupID: .bank))
    }

    /// Into the first section that takes it.
    func moveSelectedIntoForm() {
        guard let selectedBlockID, questionnaire.place(ofBlockID: selectedBlockID)?.groupID == .bank else { return }
        let moves = FormGroupID.sections.compactMap { move(ofBlockID: selectedBlockID, toEndOfGroupID: $0) }
        performIfAllowed(moves.first { refusalReason(for: $0) == nil } ?? moves.first)
    }

    // MARK: Selection

    func select(_ blockID: String?) {
        if selectedBlockID != blockID { selectedBlockID = blockID }
    }

    func selectNeighbor(stepsForward: Int) {
        let isInBank = selectedBlockID.flatMap(questionnaire.place)?.groupID == .bank
        let blockIDs = (isInBank ? shownBankBlocks : questionnaire.formBlocks).map(\.id)
        let index = selectedBlockID.flatMap(blockIDs.firstIndex).map { min(max($0 + stepsForward, 0), blockIDs.count - 1) } ?? 0
        guard blockIDs.indices.contains(index) else { return }
        select(blockIDs[index])
        show(blockIDs[index])
    }

    func selectFirst(inBank: Bool) {
        guard let first = (inBank ? shownBankBlocks : questionnaire.formBlocks).first else { return }
        select(first.id)
        show(first.id)
    }

    func show(_ blockID: String) { blockToShow = Landing(blockID: blockID, count: (blockToShow?.count ?? 0) + 1) }

    // MARK: Editing

    /// The text of a field. Typing is no step to undo here: the field has its own undo.
    func text(_ keyPath: WritableKeyPath<FormBlock, String>, ofBlockID blockID: String) -> Binding<String> {
        Binding { self.questionnaire.block(withID: blockID)?[keyPath: keyPath] ?? "" } set: { text in
            self.questionnaire.editBlock(withID: blockID) { $0[keyPath: keyPath] = text }
        }
    }

    func text(ofOptionID optionID: String, ofBlockID blockID: String) -> Binding<String> {
        Binding { self.questionnaire.block(withID: blockID)?.options.first { $0.id == optionID }?.text ?? "" } set: { text in
            self.questionnaire.editBlock(withID: blockID) { block in
                if let index = block.options.firstIndex(where: { $0.id == optionID }) { block.options[index].text = text }
            }
        }
    }

    /// Hands back the id of the new option.
    func addOption(toBlockID blockID: String) -> String? {
        guard let block = questionnaire.block(withID: blockID), block.options.count < FormBlock.optionCounts.upperBound else { return nil }
        copyCount += 1
        let kept = Kept(FormOption(id: "new option \(copyCount)", text: ""))
        let optionID = kept.value.id, index = block.options.count
        let insert = Self.insertion(of: kept, at: index, blockID: blockID), remove = Self.removal(of: kept, blockID: blockID)
        insert(&questionnaire)
        undoStack.record(undo: remove, redo: insert)
        // Said, although one sees it: else Undo would stand beside the sentence of the change before.
        say("Added an option.", isChange: true)
        return optionID
    }

    func removeOption(withID optionID: String, fromBlockID blockID: String) {
        if let reason = FormRules.refusalReason(forRemovingOptionID: optionID, ofBlockID: blockID, in: questionnaire) {
            say(reason)
            return
        }
        guard let block = questionnaire.block(withID: blockID), let index = block.options.firstIndex(where: { $0.id == optionID }) else { return }
        let kept = Kept(block.options[index])
        let insert = Self.insertion(of: kept, at: index, blockID: blockID), remove = Self.removal(of: kept, blockID: blockID)
        remove(&questionnaire)
        undoStack.record(undo: insert, redo: remove)
        say(kept.value.text.isEmpty ? "Removed an option." : "Removed the option “\(kept.value.text)”.", isChange: true)
    }

    func duplicate(_ blockID: String) {
        guard !isFormLocked, var copy = questionnaire.block(withID: blockID), !copy.kind.isLocked, let place = questionnaire.place(ofBlockID: blockID) else { return }
        if let reason = FormRules.refusalReason(forAddingBlockOfKind: copy.kind, toGroupID: place.groupID, in: questionnaire) {
            say(reason)
            return
        }
        copyCount += 1
        copy.id = "\(blockID) copy \(copyCount)"
        let kept = Kept(copy), copyID = copy.id, copyPlace = FormPlace(groupID: place.groupID, indexInGroup: place.indexInGroup + 1)
        questionnaire.insert(copy, at: copyPlace)
        undoStack.record { questionnaire in
            if let block = questionnaire.removeBlock(withID: copyID) { kept.value = block }
        } redo: { questionnaire in
            questionnaire.insert(kept.value, at: copyPlace)
        }
        noteLanding(of: copyID)
        select(copyID)
        show(copyID)
        say("Made a copy, right below.", isChange: true)
    }

    func delete(_ blockID: String) {
        guard !isFormLocked, let place = questionnaire.place(ofBlockID: blockID) else { return }
        if let reason = FormRules.refusalReason(forDeletingBlockID: blockID, in: questionnaire) {
            say(reason)
            return
        }
        guard let block = questionnaire.removeBlock(withID: blockID) else { return }
        let kept = Kept(block)
        undoStack.record { questionnaire in
            questionnaire.insert(kept.value, at: place)
        } redo: { questionnaire in
            if let block = questionnaire.removeBlock(withID: blockID) { kept.value = block }
        }
        if selectedBlockID == blockID {
            let left = questionnaire.blocks(in: place.groupID)
            select(left.isEmpty ? nil : left[min(place.indexInGroup, left.count - 1)].id)
        }
        say("Deleted “\(block.title)”.", isChange: true)
    }

    // MARK: Undo

    var canUndo: Bool { undoStack.canUndo && !isFormLocked }
    var canRedo: Bool { undoStack.canRedo && !isFormLocked }

    func undo() {
        guard canUndo else { return }
        undoStack.undo(in: &questionnaire)
        finishStep(saying: "Undone.")
    }

    func redo() {
        guard canRedo else { return }
        undoStack.redo(in: &questionnaire)
        finishStep(saying: "Done again.")
    }

    /// The form as it was at first. It can be undone like all else.
    func startOver() {
        let other = Kept(FormData.start)
        func swapForms(_ questionnaire: inout FormQuestionnaire) { swap(&questionnaire, &other.value) }
        swapForms(&questionnaire)
        undoStack.record(undo: swapForms, redo: swapForms)
        finishStep(saying: "This is the form you started with.", isChange: true)
    }

    private func finishStep(saying text: String, isChange: Bool = false) {
        bankKind = nil
        if let selectedBlockID, questionnaire.place(ofBlockID: selectedBlockID) == nil { select(nil) }
        say(text, isChange: isChange)
    }

    // MARK: Notices

    func hideNotice() { if notice != nil { notice = nil } }

    private func say(_ text: String, isChange: Bool = false) {
        noticeCount += 1
        notice = FormNotice(text: text, tellsOfChange: isChange, count: noticeCount)
    }

    // MARK: Parts

    /// A block that went back to the bank is seen there, whatever kind the bank shows.
    private func clearBankKind(hiding blockID: String) {
        if let bankKind, questionnaire.block(withID: blockID)?.kind != bankKind { self.bankKind = nil }
    }

    private func noteLanding(of blockID: String) { landing = Landing(blockID: blockID, count: (landing?.count ?? 0) + 1) }

    private static func insertion(of kept: Kept<FormOption>, at index: Int, blockID: String) -> (inout FormQuestionnaire) -> Void {
        { questionnaire in
            questionnaire.editBlock(withID: blockID) { $0.options.insert(kept.value, at: min(index, $0.options.count)) }
        }
    }

    private static func removal(of kept: Kept<FormOption>, blockID: String) -> (inout FormQuestionnaire) -> Void {
        { questionnaire in
            questionnaire.editBlock(withID: blockID) { block in
                guard let index = block.options.firstIndex(where: { $0.id == kept.value.id }) else { return }
                kept.value = block.options.remove(at: index)
            }
        }
    }

    /// What a step took away, as it was then: a text that was typed after the step comes back too.
    private final class Kept<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
    }
}
