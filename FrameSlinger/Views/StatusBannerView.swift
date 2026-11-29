import SwiftUI

struct StatusBannerView: View {
    let status: SlingStatus
    let selectedTV: FrameTV?
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            statusIcon

            Text(displayText)
                .font(.subheadline)
                .fontWeight(isEmphasized ? .medium : .regular)
                .foregroundStyle(textColor)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if isDismissible {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Dismiss")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .glassEffect(bannerGlass, in: Capsule())
        .animation(.smooth(duration: 0.25), value: status)
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch status {
        case .idle:
            Image(systemName: selectedTV == nil ? "tv.slash" : "tv")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        case .processingImage, .connecting, .uploading, .displaying:
            ProgressView()
                .controlSize(.small)
        case .awaitingApproval:
            Image(systemName: "hand.tap.fill")
                .font(.subheadline)
                .foregroundStyle(.orange)
                .symbolEffect(.pulse)
        case .succeeded:
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.red)
        }
    }

    private var displayText: String {
        if let message = status.message {
            return message
        }
        if let tv = selectedTV {
            return "Ready for \(tv.name)"
        }
        return "Select a Frame TV to begin"
    }

    private var isEmphasized: Bool {
        switch status {
        case .idle: return false
        default: return true
        }
    }

    private var isDismissible: Bool {
        switch status {
        case .succeeded, .failed: return true
        default: return false
        }
    }

    private var textColor: Color {
        switch status {
        case .idle: return .secondary
        case .failed: return .primary
        default: return .primary
        }
    }

    private var bannerGlass: Glass {
        switch status {
        case .awaitingApproval:
            return .regular.tint(.orange.opacity(0.18))
        case .succeeded:
            return .regular.tint(.green.opacity(0.16))
        case .failed:
            return .regular.tint(.red.opacity(0.18))
        default:
            return .regular
        }
    }
}
