import LazyReorder
import SwiftUI

// What is seen of a drag beside the line. Each is a small view or modifier, so that only it is evaluated while a block
// is held, and each changes paint and no size, so that no block moves.

/// Which groups have room for the held block, worked out once when it is taken; `nil` while none is held. A
/// `LazyReorderGroupReader` answers for the end of a group the pointer is not in, and the end of the last section is
/// behind the consent, where nothing goes.
@Observable final class FormDragState {
    var takingGroupIDs: Set<FormGroupID>?
    /// Why the place under the pointer refuses the held block.
    var refusalReason: String?

    var isBlockHeld: Bool { takingGroupIDs != nil }

    /// A block is held that has no place anywhere in this group.
    func refusesEverywhere(_ groupID: FormGroupID) -> Bool { takingGroupIDs.map { !$0.contains(groupID) } ?? false }
}

/// What can't take the held block goes back into the dark, so that what can is what one sees.
struct FormStepBack: ViewModifier {
    let groupID: FormGroupID
    let drag: FormDragState

    func body(content: Content) -> some View { content.opacity(drag.refusesEverywhere(groupID) ? 0.35 : 1) }
}

/// Below the name of a section: how many questions still fit in, and while a block is held, if it does, or why not.
struct FormRoomNote: View {
    let section: FormGroupID
    let room: String
    let drag: FormDragState
    let refusals: RefusalReasons<FormGroupID>

    var body: some View {
        LazyReorderGroupReader(of: section) { group in
            Text(text(group)).foregroundStyle(drag.isBlockHeld && !drag.refusesEverywhere(section) ? FormColor.bone : FormColor.quiet)
        }
        .modifier(FormRefusalInPlace(groupID: section, refusals: refusals))
    }

    private func text(_ group: LazyReorderGroupState) -> String {
        if !drag.isBlockHeld { return room }
        if drag.refusesEverywhere(section) { return "It can’t go here" }
        return group.isTargeted ? "Let go to place it" : "It fits in here"
    }
}

/// While the place under the pointer is refused, the reason stands where the line below the name of its group stands. It
/// lies over that line, so nothing moves for it.
struct FormRefusalInPlace: ViewModifier {
    let groupID: FormGroupID
    let refusals: RefusalReasons<FormGroupID>

    func body(content: Content) -> some View {
        content
            .modifier(FormClearWhileRefused(groupID: groupID))
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                RefusalReasonReader(of: groupID, in: refusals) { reason in
                    FormRefusalText(text: reason)
                        .preference(key: FormShownRefusal.self, value: reason)
                }
            }
    }
}

/// Makes room for a reason: the line it takes the place of, and in the library the filter, which it may reach.
struct FormClearWhileRefused: ViewModifier {
    let groupID: FormGroupID

    func body(content: Content) -> some View {
        LazyReorderGroupReader(of: groupID) { group in content.opacity(group.isTargeted && !group.acceptsHeldItem ? 0 : 1) }
    }
}

private struct FormRefusalText: View {
    let text: String

    var body: some View {
        // Two lines in the narrow library, one in the form.
        Text(text).font(.formText).monospacedDigit().foregroundStyle(FormColor.needsYou).lineLimit(2).formWrappedText()
    }
}

/// The reason that stands below the name of a group now, for the held block.
struct FormShownRefusal: PreferenceKey {
    static var defaultValue: String? { nil }

    static func reduce(value: inout String?, nextValue: () -> String?) { value = value ?? nextValue() }
}

/// The block beside a place that is refused is in the dark. Where the place is taken, the drop line is there instead.
struct FormRefusedPlaceVeil: View {
    let block: FormBlock
    let isInBank: Bool

    var body: some View {
        LazyReorderRowReader { row in
            if row.isNearestToPointer, row.dropLineEdge == nil { FormBlockShape(block, isInBank: isInBank).fill(FormColor.ground.opacity(0.6)) }
        }
        .allowsHitTesting(false)
    }
}

/// The space of a group with no blocks: the outline of one that could stand there.
struct FormEmptySpace: View {
    let groupID: FormGroupID
    let text: String
    /// What one can do about it, if anything.
    let advice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: FormSpace.line) {
            Text(text).foregroundStyle(FormColor.bone)
            if let advice { Text(advice).foregroundStyle(FormColor.quiet) }
        }
        .font(.formText)
        .formWrappedText()
        .padding([.vertical, .trailing], FormSpace.inset)
        .padding(.leading, FormSpace.textEdge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            LazyReorderGroupReader(of: groupID) { group in
                let isLit = group.isTargeted && group.acceptsHeldItem, shape = RoundedRectangle(cornerRadius: FormSize.corner)
                shape
                    .fill(isLit ? FormColor.litSurface : .clear)
                    .strokeBorder(isLit ? FormColor.bone : FormColor.edge, style: StrokeStyle(lineWidth: isLit ? 2 : 1, dash: isLit ? [] : [6, 5]))
            }
        }
    }
}

/// The picture in the hand: the block itself, lifted into the light. One of the form is smaller there than in the list,
/// since a tall one would hide the form.
///
/// Over the first place of a section it hides the line with the reason, so the reason goes with the block too.
struct FormHeldBlock: View {
    let block: FormBlock
    let rowPicture: LazyReorderHeldRowPicture
    let isFromBank: Bool
    let isSelected: Bool
    let drag: FormDragState

    var body: some View {
        let shape = FormBlockShape(block, isInBank: isFromBank), scale = isFromBank ? 1 : 0.8
        rowPicture
            // The picture has the ground around the block in it, and its peg ends with the row.
            .mask {
                shape
                    // Without the outline of the selection, and a point more for its soft edge: the shadow says that it is in the hand.
                    .overlay { if isSelected { shape.stroke(lineWidth: 2 * FormSize.outline + 2).blendMode(.destinationOut) } }
                    .compositingGroup()
            }
            .background { FormBlockSurface(block: block, isInBank: isFromBank, isLit: isSelected) }
            .overlay { shape.fill(FormColor.surface.opacity(0.5)).blendMode(.plusLighter) }
            .compositingGroup()
            .shadow(color: .black.opacity(0.6), radius: FormSpace.part, y: FormSpace.word)
            .scaleEffect(scale, anchor: .topLeading)
            .overlay {
                GeometryReader { geometry in
                    // Right of the peg, which only a block of the form has.
                    let inset = isFromBank ? 0 : FormSize.blockSide
                    if let reason = drag.refusalReason {
                        FormHeldRefusal(reason: reason)
                            .frame(width: geometry.size.width * scale - inset, alignment: .leading)
                            .offset(x: inset, y: geometry.size.height * scale + FormSpace.word)
                    }
                }
            }
            .rotationEffect(.degrees(-1.5))
    }
}

private struct FormHeldRefusal: View {
    let reason: String

    var body: some View {
        Text(reason)
            .font(.formText)
            .monospacedDigit()
            .foregroundStyle(FormColor.ink)
            .formWrappedText()
            .padding(.horizontal, FormSpace.part)
            .padding(.vertical, FormSpace.word)
            .background(FormColor.bone, in: .rect(cornerRadius: FormSize.corner))
            // It is read below the name of the section.
            .accessibilityHidden(true)
    }
}

/// A block that was just put down is light for a moment. It begins after the first frame, which has the block in its
/// place already.
struct FormLandingLight: View {
    let block: FormBlock
    let isInBank: Bool
    let editor: FormEditor
    @State private var opacity = 0.0
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let landing = editor.landing?.blockID == block.id ? editor.landing : nil
        FormBlockShape(block, isInBank: isInBank)
            .fill(FormColor.bone)
            .opacity(opacity)
            .allowsHitTesting(false)
            .onChange(of: landing) { _, landing in if landing != nil { glow() } }
            // A row that comes from the other list is new.
            .onAppear { if landing?.isRecent == true { glow() } }
    }

    private func glow() {
        guard !reducesMotion else { return }
        opacity = 0.35
        withAnimation(.easeOut(duration: 0.5)) { opacity = 0 }
    }
}
