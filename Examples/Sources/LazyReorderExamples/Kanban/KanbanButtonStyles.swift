import SwiftUI

/// A small sign that is clicked: a plate of the hairline's tone under the pointer, bone while it is pressed.
struct KanbanSignButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { KanbanButtonFace(label: configuration.label, isOn: configuration.isPressed) }
}

/// A word that is on or off: on, it is ink on bone.
struct KanbanChoiceButtonStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        KanbanButtonFace(label: configuration.label.font(isOn ? .kanbanBold(12) : .kanbanMedium(12)), isOn: isOn || configuration.isPressed)
    }
}

private struct KanbanButtonFace<Label: View>: View {
    let label: Label
    let isOn: Bool
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .foregroundStyle(isOn ? KanbanColor.ink : isEnabled ? KanbanColor.bone : KanbanColor.ash.opacity(0.45))
            .background(isOn ? KanbanColor.bone : isHovered && isEnabled ? KanbanColor.hairline : .clear)
            .contentShape(.rect)
            .onHover { isHovered = $0 }
    }
}
