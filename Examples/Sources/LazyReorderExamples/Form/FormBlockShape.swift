import SwiftUI

/// How the blocks of the form click together: each has a peg below that lies in the notch of the next one. The peg
/// stands out of the row's frame, so no row has another height for it. A question of the library has neither.
nonisolated enum FormJoint {
    /// From the left end of a block, in the middle of its colored side.
    static let center: CGFloat = 16
    static let pegWidth: CGFloat = 12
    /// Across the space between two blocks, and into the lower one.
    static let pegHeight: CGFloat = 18
    /// Seen between the peg and the notch.
    static let gap: CGFloat = 2
}

nonisolated struct FormBlockShape: Shape {
    /// Nothing goes above a block with no notch, and nothing below one with no peg.
    let hasNotch: Bool
    let hasPeg: Bool

    @MainActor init(_ block: FormBlock, isInBank: Bool) {
        hasNotch = !isInBank && block.kind != .welcome
        hasPeg = !isInBank && block.kind != .consent
    }

    func path(in rect: CGRect) -> Path {
        let corner: CGFloat = 8, center = rect.minX + FormJoint.center
        var path = Path(roundedRect: rect, cornerRadius: corner)
        if hasNotch {
            let width = FormJoint.pegWidth + 2 * FormJoint.gap, depth: CGFloat = 8
            path = path.subtracting(Path(roundedRect: CGRect(x: center - width / 2, y: rect.minY - depth, width: width, height: 2 * depth), cornerRadius: 4))
        }
        if hasPeg {
            // It begins inside of the block, so that only its lower corners are round.
            let peg = CGRect(x: center - FormJoint.pegWidth / 2, y: rect.maxY - corner, width: FormJoint.pegWidth, height: corner + FormJoint.pegHeight)
            path = path.union(Path(roundedRect: peg, cornerRadius: 4))
        }
        return path
    }
}

/// The drop line. In the form it is the line and the peg the held block would click in with.
struct FormDropLine: View {
    let length: CGFloat
    let isInBank: Bool

    var body: some View {
        Capsule()
            .frame(width: length, height: 4)
            .overlay(alignment: .topLeading) {
                if !isInBank {
                    RoundedRectangle(cornerRadius: 4)
                        .frame(width: FormJoint.pegWidth, height: FormJoint.pegHeight)
                        .offset(x: FormJoint.center - FormJoint.pegWidth / 2, y: -4)
                }
            }
            .foregroundStyle(FormColor.bone)
    }
}

/// The body of a block: a calm surface, with the color of its kind at the side.
struct FormBlockSurface: View {
    let block: FormBlock
    let isInBank: Bool
    var isLit = false

    var body: some View {
        let shape = FormBlockShape(block, isInBank: isInBank)
        shape
            // The library lies a step back, so that the form is what one sees first.
            .fill(isLit ? FormColor.litSurface : isInBank ? FormColor.recess : FormColor.surface)
            .overlay {
                shape.fill(block.kind.tint)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: FormSize.blockSide).padding(.bottom, -FormJoint.pegHeight)
                    }
            }
    }
}
