import SwiftUI

struct TVPickerPopover: View {
    @Bindable var appState: AppState
    @Binding var isPresented: Bool

    @State private var showManualEntry = false
    @State private var manualHost = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            Divider()

            tvListSection

            Divider()

            // Manual IP entry is intentionally tucked away below auto-discovery.
            DisclosureGroup(isExpanded: $showManualEntry) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("192.168.1.50", text: $manualHost)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                submitManualHost()
                            }

                        Button {
                            submitManualHost()
                        } label: {
                            if appState.isProbingManualIP {
                                ProgressView()
                                    .controlSize(.small)
                                    .frame(width: 28)
                            } else {
                                Text("Add")
                            }
                        }
                        .buttonStyle(.glass)
                        .disabled(appState.isProbingManualIP || manualHost.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if let error = appState.manualIPError {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 8)
            } label: {
                Label("Enter IP Manually", systemImage: "network")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 310)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Frame TVs")
                    .font(.headline)
                Text(appState.isDiscovering ? "Scanning local network…" : "Auto-discovered on Wi-Fi")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                appState.startDiscovery()
            } label: {
                if appState.isDiscovering {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .disabled(appState.isDiscovering)
            .help("Scan for Frame TVs")
        }
    }

    @ViewBuilder
    private var tvListSection: some View {
        if appState.rememberedTVs.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: appState.isDiscovering ? "dot.radiowaves.left.and.right" : "tv.slash")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .symbolEffect(.variableColor, isActive: appState.isDiscovering)

                Text(appState.isDiscovering ? "Looking for Samsung Frame TVs…" : "No Frame TVs Found")
                    .font(.subheadline.weight(.medium))

                Text("Make sure your Frame TV is on or in Art Mode and connected to the same network.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        } else {
            VStack(spacing: 4) {
                ForEach(appState.rememberedTVs) { tv in
                    tvRow(tv)
                }
            }
        }
    }

    private func tvRow(_ tv: FrameTV) -> some View {
        let isSelected = appState.selectedTVID == tv.id
        let isOnline = appState.isTVOnline(tv)

        return HStack(spacing: 10) {
            Circle()
                .fill(isOnline ? Color.green : Color.secondary.opacity(0.45))
                .frame(width: 8, height: 8)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(tv.name)
                        .font(.subheadline.weight(isSelected ? .semibold : .regular))
                        .lineLimit(1)

                    if tv.isPaired {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .help("Paired with this Mac")
                    }
                }

                Text(tv.displaySubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if isSelected {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            appState.selectTV(tv)
            isPresented = false
        }
        .contextMenu {
            Button("Forget TV", role: .destructive) {
                appState.forgetTV(tv)
            }
        }
    }

    private func submitManualHost() {
        let hostToProbe = manualHost
        Task {
            let added = await appState.addManualTV(host: hostToProbe)
            if added {
                manualHost = ""
                showManualEntry = false
                isPresented = false
            }
        }
    }
}
