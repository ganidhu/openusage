import SwiftUI

struct TokenCentralToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                configuration.isOn.toggle()
            }
        } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(configuration.isOn ? TokenCentralSettingsTheme.deepBlack : TokenCentralSettingsTheme.controlFill)
                    .frame(width: 42, height: 24)
                    .overlay {
                        Capsule(style: .continuous)
                            .stroke(TokenCentralSettingsTheme.border, lineWidth: 1)
                    }

                Circle()
                    .fill(configuration.isOn ? TokenCentralSettingsTheme.limeCream : TokenCentralSettingsTheme.greyOlive)
                    .frame(width: 18, height: 18)
                    .padding(3)
                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) {
                configuration.label
            }
            .toggleStyle(.switch)
        }
        .focusEffectDisabled()
    }
}



struct TokenCentralKeycapPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TokenCentralKeycapPrimaryButton(configuration: configuration)
    }
}

private struct TokenCentralKeycapPrimaryButton: View {
    let configuration: ButtonStyle.Configuration
    @State private var isHovered = false

    private var isPressed: Bool { configuration.isPressed }

    var body: some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(TokenCentralSettingsTheme.deepBlack)
            .padding(.horizontal, 18)
            .frame(minHeight: 34)
            .background {
                Capsule(style: .continuous)
                    .fill(TokenCentralSettingsTheme.limeCream)
                    .overlay {
                        Capsule(style: .continuous)
                            .fill(Color.black.opacity(isPressed ? 0.08 : 0))
                    }
                    .overlay(alignment: .top) {
                        Capsule(style: .continuous)
                            .stroke(Color.white.opacity(isPressed ? 0.10 : 0.34), lineWidth: 1)
                            .padding(0.5)
                            .mask(
                                LinearGradient(
                                    colors: [.white, .clear],
                                    startPoint: .top,
                                    endPoint: .center
                                )
                            )
                    }
            }
            .scaleEffect(isPressed ? 0.96 : (isHovered ? 1.015 : 1))
            .offset(y: isPressed ? 1.5 : (isHovered ? -0.5 : 0))
            .shadow(
                color: TokenCentralSettingsTheme.limeCream.opacity(isPressed ? 0.10 : (isHovered ? 0.36 : 0.24)),
                radius: isPressed ? 3 : (isHovered ? 14 : 10),
                y: isPressed ? 1 : (isHovered ? 6 : 4)
            )
            .shadow(
                color: Color.black.opacity(isPressed ? 0.05 : 0.12),
                radius: isPressed ? 2 : 7,
                y: isPressed ? 1 : 3
            )
            .animation(.spring(response: 0.28, dampingFraction: 0.78), value: isPressed)
            .animation(.timingCurve(0.22, 1, 0.32, 1, duration: 0.32), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

struct TokenCentralPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(TokenCentralSettingsTheme.deepBlack)
            .padding(.horizontal, 15)
            .frame(height: 32)
            .background(
                Capsule(style: .continuous)
                    .fill(TokenCentralSettingsTheme.limeCream)
            )
            .shadow(color: TokenCentralSettingsTheme.limeCream.opacity(configuration.isPressed ? 0.08 : 0.22), radius: 8, y: 3)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct TokenCentralSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(TokenCentralSettingsTheme.primaryText)
            .padding(.horizontal, 13)
            .frame(height: 30)
            .background(
                Capsule(style: .continuous)
                    .fill(TokenCentralSettingsTheme.controlFill)
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(TokenCentralSettingsTheme.border, lineWidth: 1)
            }
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct TokenCentralIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 30, height: 30)
            .foregroundStyle(TokenCentralSettingsTheme.primaryText)
            .background(
                Circle()
                    .fill(TokenCentralSettingsTheme.controlFill)
            )
            .overlay {
                Circle().stroke(TokenCentralSettingsTheme.border, lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
    }
}

struct TokenCentralControlSurface: ViewModifier {
    var cornerRadius: CGFloat = 9

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 5)
            .frame(minHeight: 30)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(TokenCentralSettingsTheme.controlFill)
            )
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(TokenCentralSettingsTheme.border, lineWidth: 1)
            }
    }
}

extension View {
    func tokencentralControlSurface(cornerRadius: CGFloat = 9) -> some View {
        modifier(TokenCentralControlSurface(cornerRadius: cornerRadius))
    }
}

struct TokenCentralMenuPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    var width: CGFloat = 164
    let title: (Option) -> String

    @State private var isExpanded = false
    @State private var hoveredIndex: Int?

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                isExpanded.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                Text(title(selection))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(TokenCentralSettingsTheme.primaryText)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(TokenCentralSettingsTheme.rowIconText)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
            }
            .padding(.horizontal, 11)
            .frame(width: width, height: 31)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(TokenCentralSettingsTheme.controlFill)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isExpanded ? TokenCentralSettingsTheme.primaryText.opacity(0.12) : TokenCentralSettingsTheme.border, lineWidth: 1)
            }
            .shadow(color: .black.opacity(isExpanded ? 0.06 : 0.02), radius: isExpanded ? 9 : 3, y: 3)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .popover(isPresented: $isExpanded, arrowEdge: .bottom) {
            ScrollView {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    let selected = option == selection
                    let hovered = hoveredIndex == index

                    Button {
                        guard selection != option else {
                            isExpanded = false
                            return
                        }
                        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                        selection = option
                        isExpanded = false
                    } label: {
                        HStack(spacing: 9) {
                            Text(title(option))
                                .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(TokenCentralSettingsTheme.primaryText)
                                .lineLimit(1)

                            Spacer(minLength: 12)

                            if selected {
                                Circle()
                                    .fill(TokenCentralSettingsTheme.limeCream)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 31)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(
                                    selected
                                        ? TokenCentralSettingsTheme.subtleFillStrong
                                        : (hovered ? TokenCentralSettingsTheme.subtleFill : Color.clear)
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.1)) {
                            hoveredIndex = hovering ? index : nil
                        }
                    }
                }
            }
            .padding(6)
            }
            .frame(width: max(width, 178), height: min(CGFloat(options.count) * 34 + 12, 330))
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(TokenCentralSettingsTheme.card)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(TokenCentralSettingsTheme.border, lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.13), radius: 22, y: 10)
            .padding(4)
        }
    }
}

struct TokenCentralSegmentedPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    var hapticFeedback: Bool = false
    var allowsScrubbing: Bool = false
    let title: (Option) -> String

    @Namespace private var selectionMotion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredIndex: Int?
    @State private var isScrubbing = false

    init(
        options: [Option],
        selection: Binding<Option>,
        hapticFeedback: Bool = false,
        allowsScrubbing: Bool = false,
        title: @escaping (Option) -> String
    ) {
        self.options = options
        self._selection = selection
        self.hapticFeedback = hapticFeedback
        self.allowsScrubbing = allowsScrubbing
        self.title = title
    }

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 3) {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    let selected = option == selection
                    let hovered = hoveredIndex == index

                    Button {
                        select(option)
                    } label: {
                        Text(title(option))
                            .font(.system(size: 11, weight: selected ? .bold : .semibold))
                            .foregroundStyle(selected ? TokenCentralSettingsTheme.deepBlack : TokenCentralSettingsTheme.secondaryText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 29)
                            .background {
                                if selected {
                                    Capsule(style: .continuous)
                                        .fill(TokenCentralSettingsTheme.limeCream)
                                        .shadow(color: TokenCentralSettingsTheme.limeCream.opacity(0.24), radius: isScrubbing ? 9 : 5, y: 2)
                                        .matchedGeometryEffect(id: "tokencentralSegmentSelection", in: selectionMotion)
                                } else if hovered {
                                    Capsule(style: .continuous)
                                        .fill(TokenCentralSettingsTheme.subtleFill)
                                }
                            }
                            .scaleEffect(selected && isScrubbing ? 1.025 : 1)
                            .contentShape(Capsule(style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .onHover { hovering in
                        withAnimation(.easeOut(duration: 0.12)) {
                            hoveredIndex = hovering ? index : nil
                        }
                    }
                }
            }
            .padding(3)
            .background(
                Capsule(style: .continuous)
                    .fill(TokenCentralSettingsTheme.controlFill)
            )
            .overlay {
                Capsule(style: .continuous)
                    .stroke(TokenCentralSettingsTheme.border, lineWidth: 1)
            }
            .contentShape(Capsule(style: .continuous))
            .simultaneousGesture(
                DragGesture(minimumDistance: allowsScrubbing ? 0 : .infinity)
                    .onChanged { value in
                        guard allowsScrubbing, !options.isEmpty else { return }
                        isScrubbing = true
                        let inset: CGFloat = 3
                        let usableWidth = max(1, proxy.size.width - inset * 2)
                        let localX = min(max(value.location.x - inset, 0), usableWidth - 0.001)
                        let index = min(options.count - 1, max(0, Int((localX / usableWidth) * CGFloat(options.count))))
                        select(options[index])
                    }
                    .onEnded { _ in
                        guard allowsScrubbing else { return }
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                            isScrubbing = false
                        }
                    }
            )
        }
        .frame(height: 35)
    }

    private func select(_ option: Option) {
        guard option != selection else { return }

        if hapticFeedback {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }

        if reduceMotion {
            selection = option
        } else {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78, blendDuration: 0.08)) {
                selection = option
            }
        }
    }
}
