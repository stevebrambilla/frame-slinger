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
                            matteColor: selection.resolvedColor.swiftUIColor,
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
    let matteColor: Color
    let isSelected: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .fill(style == .none ? Color.primary.opacity(0.22) : matteColor)

            switch style {
            case .none:
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(Color.accentColor.opacity(isSelected ? 0.55 : 0.30))
                    .padding(1)
            case .modernThin:
                openingRect
                    .padding(3)
            case .modern:
                openingRect
                    .padding(5.5)
            case .modernWide:
                openingRect
                    .padding(8)
            case .shadowbox:
                openingRect
                    .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
                    .padding(6)
            case .flexible:
                openingRect
                    .frame(width: 17, height: 19)
            case .panoramic:
                openingRect
                    .padding(.horizontal, 3.5)
                    .padding(.vertical, 8.5)
            }
        }
        .frame(width: 44, height: 26)
        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.22), lineWidth: 0.75)
        }
    }

    private var openingRect: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [
                        Color.secondary.opacity(0.55),
                        Color.secondary.opacity(0.82),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
    }
}
