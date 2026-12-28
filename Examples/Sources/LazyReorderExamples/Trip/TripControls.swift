import SwiftUI

struct TripButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @State private var isUnderPointer = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(TripType.body)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle((configuration.isPressed ? TripInk.textOnLight : TripInk.text).color)
            .padding(.horizontal, TripSpace.part)
            .frame(height: TripControl.height)
            .background(
                (configuration.isPressed ? TripInk.lamp : isUnderPointer && isEnabled ? TripInk.cardUnderPointer : TripInk.card).color,
                in: .rect(cornerRadius: TripCorner.control, style: .continuous)
            )
            .contentShape(.rect)
            .onHover { isUnderPointer = $0 }
    }
}

/// A switch whose knob is the sun, and a cloud when it rains.
struct TripRainSwitchStyle: ToggleStyle {
    @State private var isUnderPointer = false

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: TripSpace.control) {
                configuration.label.font(TripType.body).foregroundStyle(TripInk.text.color)
                Capsule()
                    .fill((isUnderPointer ? TripInk.cardUnderPointer : TripInk.card).color)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill((configuration.isOn ? TripInk.glaze : TripInk.lamp).color).padding(TripSpace.line)
                    }
                    .frame(width: 40, height: 24)
            }
            .fixedSize()
            .frame(height: TripControl.height)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isUnderPointer = $0 }
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "on" : "off")
    }
}

struct TripSearchField: View {
    let planner: TripPlanner
    let focus: FocusState<TripFocus?>.Binding

    var body: some View {
        HStack(spacing: TripSpace.control) {
            Image(systemName: "magnifyingglass").foregroundStyle(TripInk.quietText.color)
            TextField("", text: Binding { planner.search } set: { planner.find($0) })
                .textFieldStyle(.plain)
                .foregroundStyle(TripInk.text.color)
                // Drawn by the page: the field's own words for this are too dim to read here.
                .overlay(alignment: .leading) {
                    if planner.search.isEmpty {
                        Text("Search the ideas").foregroundStyle(TripInk.quietText.color).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Search the ideas")
                .focused(focus, equals: .search)
                .onExitCommand { planner.find("") }
        }
        .font(TripType.body)
        // The glass stands on the edge of the names of the groups.
        .padding(.horizontal, TripSpace.inset)
        .frame(height: TripControl.height)
        .background(TripInk.card.color, in: .rect(cornerRadius: TripCorner.control, style: .continuous))
        .overlay {
            if focus.wrappedValue == .search {
                RoundedRectangle(cornerRadius: TripCorner.control, style: .continuous).strokeBorder(TripInk.lamp.color, lineWidth: 2)
            }
        }
        .contentShape(.rect)
        .onTapGesture { focus.wrappedValue = .search }
    }
}
