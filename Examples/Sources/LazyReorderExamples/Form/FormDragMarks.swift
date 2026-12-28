import LazyReorder
import SwiftUI

// What is seen of a drag beside the line. Each is a small view in an overlay, so that only it is evaluated while a block
// is held, and each changes paint and no size, so that no block moves.

/// Which groups have room for the held block, worked out once when it is taken. A `LazyReorderGroupReader` answers for the
/// end of a group the pointer is not in, and the end of the last section is behind the consent, where nothing goes.
@Observable final class FormDragState {
    var takingGroupIDs: Set<FormGroupID> = []
}

/// The ground of the heading of a section. It is lit where the block would land, hatched where it is not taken, and has
/// a line below where another section would take the block. It is no bar, so that nobody takes it for the drop line.
struct FormSectionMark: View {
    let groupID: FormGroupID
    let drag: FormDragState

    var body: some View {
        LazyReorderGroupReader(of: groupID) { group in
            ZStack(alignment: .bottom) {
                FormColor.ground
                if group.isTargeted {
                    FormColor.edge
                    if !group.acceptsHeldItem { FormHatch().fill(FormColor.ground).clipped() }
                }
                (isTaker(group) ? FormColor.bone : FormColor.edge).frame(height: 2)
            }
        }
    }

    private func isTaker(_ group: LazyReorderGroupState) -> Bool {
        group.isTargeted ? group.acceptsHeldItem : drag.takingGroupIDs.contains(groupID)
    }
}

/// The rim of the box. It is lit when a block would land in it, and brighter than at rest when it could.
struct FormGroupRim: View {
    let groupID: FormGroupID
    let drag: FormDragState

    var body: some View {
        LazyReorderGroupReader(of: groupID) { group in
            let isLit = group.isTargeted && group.acceptsHeldItem
            Rectangle().fill(isLit ? FormColor.bone : !group.isTargeted && drag.takingGroupIDs.contains(groupID) ? FormColor.quiet : FormColor.raised).frame(width: 6)
        }
        .allowsHitTesting(false)
    }
}

/// Beside the line a block shows the holes for its pegs. Where a block is not taken, the nearest one is hatched.
struct FormPegHoles: View {
    let block: FormBlock

    var body: some View {
        LazyReorderRowReader { row in
            if let edge = row.dropLineEdge {
                HStack {
                    ForEach(0..<4, id: \.self) { _ in
                        Capsule().fill(FormColor.ink).frame(width: 18, height: 7).frame(maxWidth: .infinity)
                    }
                }
                .padding(.leading, FormBlock.edgeWidth)
                .padding(edge == .top ? .top : .bottom, edge == .top ? 4 : 10)
                .frame(maxHeight: .infinity, alignment: edge == .top ? .top : .bottom)
            } else if row.isNearestToPointer {
                FormHatch()
                    .fill(FormColor.ground.opacity(0.5))
                    .clipShape(FormPieceShape(kind: block.kind, partCount: block.edgePartCount))
            }
        }
        .allowsHitTesting(false)
    }
}

/// The compartment of the box nearest to the pointer, where the box does not take the block.
struct FormCompartmentMark: View {
    var body: some View {
        LazyReorderRowReader { row in
            if row.isNearestToPointer, row.dropLineEdge == nil { FormHatch().fill(FormColor.edge.opacity(0.7)).clipped() }
        }
        .allowsHitTesting(false)
    }
}

/// Why the group under the pointer does not take the block, with a square peg over a round hole.
struct FormRefusalSign: View {
    let groupID: FormGroupID
    let refusals: RefusalReasons<FormGroupID>

    var body: some View {
        RefusalReasonReader(of: groupID, in: refusals) { reason in
            HStack(spacing: 14) {
                // A square peg over a round hole.
                Circle()
                    .fill(FormColor.ink)
                    .frame(width: 30, height: 30)
                    .overlay {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(FormColor.quiet)
                            .strokeBorder(FormColor.ink, lineWidth: 2.5)
                            .frame(width: 26, height: 26)
                            .rotationEffect(.degrees(14))
                            .offset(x: 7, y: -7)
                    }
                    .padding(.top, 6)
                    .padding(.trailing, 6)
                Text(reason)
                    .font(.form(14, .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(FormColor.ink)
            .padding(12)
            .background(FormColor.bone, in: .rect(cornerRadius: 10))
            .background(FormColor.recess, in: .rect(cornerRadius: 10).offset(y: 6))
            .padding(12)
        }
    }
}

/// The space of a group with no blocks: the outline of one that could stand there.
struct FormEmptySpace: View {
    let groupID: FormGroupID
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).font(.form(15, .heavy)).foregroundStyle(FormColor.bone)
            Text("Hold a block here and let go").font(.form(13)).foregroundStyle(FormColor.quiet)
        }
        .padding(.leading, 24)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
        .background {
            LazyReorderGroupReader(of: groupID) { group in
                let isLit = group.isTargeted && group.acceptsHeldItem
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(isLit ? FormColor.bone : FormColor.edge, style: StrokeStyle(lineWidth: isLit ? 5 : 2, dash: isLit ? [] : [7, 6]))
            }
        }
    }
}

/// The picture in the hand: the block lifted off the floor, with a hard shadow. A block of the form is smaller there than
/// in the list, since a tall one would hide the form.
struct FormHeldBlock: View {
    let block: FormBlock
    let rowPicture: LazyReorderHeldRowPicture
    let isFromBank: Bool
    /// The block right below, when its tongue reaches into this one.
    let blockNotchedIntoIt: FormBlock?

    var body: some View {
        // The picture has the ground around the row in it: only what is wood goes along.
        Group {
            if isFromBank {
                rowPicture
                    // Lighter than in the box, and only where it is dark.
                    .overlay { FormColor.raised.blendMode(.lighten) }
                    .clipShape(.rect(cornerRadius: 10))
                    .background(FormColor.edge, in: .rect(cornerRadius: 10).offset(y: 5))
            } else {
                rowPicture
                    .mask { FormPiece(kind: block.kind, partCount: block.edgePartCount).padding(.leading, block.indentInForm) }
                    .overlay(alignment: .bottomLeading) { if let blockNotchedIntoIt { notch(for: blockNotchedIntoIt) } }
            }
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.5), radius: 0, x: 8, y: 14)
        .scaleEffect(isFromBank ? 1 : 0.78)
        .rotationEffect(.degrees(-2.5))
    }

    /// The tongue of the other block stays in the list: where it was, this one has a hole.
    private func notch(for other: FormBlock) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 11, topTrailingRadius: 11)
            .frame(width: 50, height: 20)
            .padding(.leading, other.indentInForm + FormBlock.tongueInset - 3)
            .blendMode(.destinationOut)
    }
}

/// A block that was just put down is light for a moment. It begins after the first frame, which has the block in its
/// place already.
struct FormLandingMark: View {
    let block: FormBlock
    let editor: FormEditor
    @State private var opacity = 0.0
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let landing = editor.landing?.blockID == block.id ? editor.landing : nil
        FormPieceShape(kind: block.kind, partCount: block.edgePartCount)
            .fill(.white, style: FillStyle(eoFill: true))
            .opacity(opacity)
            .allowsHitTesting(false)
            .onChange(of: landing) { _, landing in if landing != nil { flash() } }
            // A row that comes from the other list is new.
            .onAppear { if landing?.isRecent == true { flash() } }
    }

    private func flash() {
        guard !reducesMotion else { return }
        opacity = 0.55
        withAnimation(.easeOut(duration: 0.45)) { opacity = 0 }
    }
}

/// Slanted bars, for what is not taken.
nonisolated struct FormHatch: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: 14) {
            path.addLines([
                CGPoint(x: x, y: rect.maxY), CGPoint(x: x + rect.height, y: rect.minY),
                CGPoint(x: x + rect.height + 6, y: rect.minY), CGPoint(x: x + 6, y: rect.maxY),
            ])
            path.closeSubpath()
        }
        return path
    }
}
