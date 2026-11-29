import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Bindable var appState: AppState

    @State private var showTVPicker = false
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 6)

            ArtworkDropCanvas(
                artwork: appState.artwork,
                matte: appState.selectedMatte,
                isDropTargeted: isDropTargeted,
                onChooseImage: { appState.presentOpenPanel() }
            )

            if appState.showMatteTray {
                MattePickerTray(selection: $appState.selectedMatte)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            bottomDock
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .padding(.bottom, 20)
        }
        .frame(minWidth: 680, maxWidth: .infinity, minHeight: 500, maxHeight: .infinity)
        .animation(.smooth(duration: 0.25), value: appState.showMatteTray)
        .background {
            ambientBackdrop
                .ignoresSafeArea()
        }
        .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .task {
            appState.startDiscovery()
        }
    }

    private var ambientBackdrop: some View {
        GeometryReader { proxy in
            ZStack {
                Color(nsColor: .windowBackgroundColor)

                if let artwork = appState.artwork {
                    Image(decorative: artwork.previewImage, scale: 1.0)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .blur(radius: 90)
                        .opacity(0.22)
                        .clipped()
                } else {
                    RadialGradient(
                        colors: [
                            Color.accentColor.opacity(0.10),
                            Color.clear,
                        ],
                        center: .top,
                        startRadius: 40,
                        endRadius: 520
                    )
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .animation(.smooth(duration: 0.4), value: appState.artwork?.id)
    }

    private var topBar: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                tvSelectorButton

                Spacer()

                if appState.artwork != nil {
                    Button {
                        appState.presentOpenPanel()
                    } label: {
                        Label("Replace", systemImage: "photo")
                    }
                    .buttonStyle(.glass)
                    .controlSize(.regular)

                    Button {
                        appState.clearArtwork()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(.glass)
                    .controlSize(.regular)
                    .help("Clear Artwork")
                }
            }
        }
    }

    private var tvSelectorButton: some View {
        Button {
            showTVPicker.toggle()
        } label: {
            HStack(spacing: 8) {
                if appState.isDiscovering && appState.selectedTV == nil {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Circle()
                        .fill(tvStatusDotColor)
                        .frame(width: 8, height: 8)
                }

                Text(tvButtonTitle)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(.glass)
        .controlSize(.regular)
        .popover(isPresented: $showTVPicker, arrowEdge: .bottom) {
            TVPickerPopover(appState: appState, isPresented: $showTVPicker)
        }
    }

    private var bottomDock: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                StatusBannerView(
                    status: appState.status,
                    selectedTV: appState.selectedTV,
                    onDismiss: { appState.dismissStatus() }
                )

                Spacer(minLength: 12)

                matteToggleButton

                Button {
                    appState.sendArtwork()
                } label: {
                    HStack(spacing: 8) {
                        if appState.status.isBusy && appState.status != .processingImage {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "paperplane.fill")
                        }
                        Text("Send to Frame")
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 8)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(!appState.canSend)
                .keyboardShortcut(.return, modifiers: .command)
            }
        }
    }

    private var matteToggleButton: some View {
        Button {
            withAnimation(.smooth(duration: 0.25)) {
                appState.showMatteTray.toggle()
            }
        } label: {
            HStack(spacing: 7) {
                if appState.selectedMatte.isEnabled {
                    Circle()
                        .fill(appState.selectedMatte.resolvedColor.swiftUIColor)
                        .frame(width: 11, height: 11)
                        .overlay {
                            Circle()
                                .strokeBorder(Color.primary.opacity(0.3), lineWidth: 0.75)
                        }
                } else {
                    Image(systemName: "rectangle.inset.filled")
                        .font(.subheadline)
                }

                Text(appState.selectedMatte.buttonSummary)
                    .fontWeight(.medium)
                    .lineLimit(1)

                Image(systemName: appState.showMatteTray ? "chevron.down" : "chevron.up")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .help(appState.showMatteTray ? "Hide Matte Options" : "Customize Matte")
    }

    private var tvButtonTitle: String {
        if let tv = appState.selectedTV {
            return tv.name
        }
        return appState.isDiscovering ? "Finding Frame TV…" : "Select Frame TV"
    }

    private var tvStatusDotColor: Color {
        guard let tv = appState.selectedTV else { return .secondary.opacity(0.5) }
        return appState.isTVOnline(tv) ? .green : .orange
    }

    // MARK: - Drag & Drop

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }

        if provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in
                    appState.loadArtwork(from: url)
                }
            }
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            let suggestedName = provider.suggestedName ?? "Dropped Artwork"
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let data else { return }
                Task { @MainActor in
                    appState.loadArtwork(from: data, filename: suggestedName)
                }
            }
            return true
        }

        return false
    }
}
