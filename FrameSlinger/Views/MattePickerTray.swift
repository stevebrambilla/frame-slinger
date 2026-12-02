import SwiftUI

struct MattePickerTray: View {
    @Binding var selection: MatteOption

    var body: some View {
        VStack(spacing: 12) {
            styleRow

            Divider()
                .opacity(0.4)

            colorRow
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var styleRow: some View {
        HStack(spacing: 6) {
            ForEach(MatteOption.Style.allCases) { style in
                let isSelected = selection.style == style
                Button {
                    withAnimation(.smooth(duration: 0.2)) {
                        if style == .none {
                            selection = .none
                        } else {
                            selection = MatteOption(
                                style: style,
                                color: selection.color ?? .polar
                            )
                        }
                    }
                } label: {
                    VStack(spacing: 5) {
                        MatteStyleThumbnail(
                            style: style,
                            matteColor: selection.resolvedColor,
                            isSelected: isSelected
                        )
                        Text(style.displayName)
                            .font(.caption2.weight(isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 4)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.clear)
                    }
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var colorRow: some View {
        HStack(spacing: 10) {
            HStack(spacing: 7) {
                ForEach(MatteOption.ColorOption.allCases) { option in
                    let isSelected = selection.isEnabled && selection.resolvedColor == option
                    Button {
                        withAnimation(.smooth(duration: 0.16)) {
                            if selection.style == .none {
                                selection = MatteOption(style: .modern, color: option)
                            } else {
                                selection.color = option
                            }
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(option.swiftUIColor)
                                .frame(width: 20, height: 20)
                                .overlay {
                                    Circle()
                                        .strokeBorder(
                                            Color.primary.opacity(option.isDark ? 0.35 : 0.22),
                                            lineWidth: 0.75
                                        )
                                }

                            if isSelected {
                                Circle()
                                    .strokeBorder(Color.accentColor, lineWidth: 2)
                                    .frame(width: 26, height: 26)
                            }
                        }
                        .frame(width: 26, height: 26)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help(option.displayName)
                    .accessibilityLabel(option.displayName)
                }
            }
            .opacity(selection.isEnabled ? 1.0 : 0.45)

            Spacer(minLength: 8)

            Text(selection.isEnabled ? selection.resolvedColor.displayName : "No Matte")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 68, alignment: .trailing)
        }
        .animation(.smooth(duration: 0.18), value: selection.isEnabled)
    }
}

private struct MatteStyleThumbnail: View {
    let style: MatteOption.Style
    let matteColor: MatteOption.ColorOption
    let isSelected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(style == .none ? Color.primary.opacity(0.22) : matteColor.swiftUIColor)

            switch style {
            case .none:
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(Color.accentColor.opacity(isSelected ? 0.60 : 0.36))
                    .padding(1)
            case .modernThin:
                openingRect
                    .padding(3.5)
            case .modern:
                openingRect
                    .padding(5.5)
            case .modernWide:
                openingRect
                    .padding(7.5)
            case .shadowbox:
                openingRect
                    .shadow(
                        color: .black.opacity(matteColor.isDark ? 0.85 : 0.60),
                        radius: 2,
                        y: 1
                    )
                    .padding(2.5)
            case .flexible:
                openingRect
                    .padding(2)
            }
        }
        .frame(width: 44, height: 26)
        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.28), lineWidth: 0.75)
        }
    }

    private var openingRect: some View {
        // Use non-adaptive colors keyed to the matte board's own brightness rather than
        // system appearance, so the opening stays high-contrast in both Light and Dark mode.
        let colors: [Color] = matteColor.isDark
            ? [Color(white: 0.78), Color(white: 0.62)]
            : [Color(white: 0.34), Color(white: 0.22)]

        return Rectangle()
            .fill(
                LinearGradient(
                    colors: colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                Rectangle()
                    .strokeBorder(
                        matteColor.isDark
                            ? Color.white.opacity(0.22)
                            : Color.black.opacity(0.18),
                        lineWidth: 0.5
                    )
            }
    }
}
