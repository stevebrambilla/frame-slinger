import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppState {
    private(set) var rememberedTVs: [FrameTV]
    private(set) var onlineTVIDs: Set<String> = []
    var selectedTVID: String?
    private(set) var isDiscovering = false

    private(set) var artwork: ArtworkItem?
    var selectedMatte: MatteOption = .none
    var showMatteTray = false
    private(set) var status: SlingStatus = .idle

    var manualIPError: String?
    private(set) var isProbingManualIP = false

    private let storage: TVStorage
    private let discoveryService: TVDiscoveryService
    private let artClient: FrameArtClient
    private let imageProcessor: ImageProcessor

    private var discoveryTask: Task<Void, Never>?
    private var imageTask: Task<Void, Never>?
    private var uploadTask: Task<Void, Never>?

    init(
        storage: TVStorage = TVStorage(),
        discoveryService: TVDiscoveryService = TVDiscoveryService(),
        artClient: FrameArtClient = FrameArtClient(),
        imageProcessor: ImageProcessor = ImageProcessor()
    ) {
        self.storage = storage
        self.discoveryService = discoveryService
        self.artClient = artClient
        self.imageProcessor = imageProcessor
        self.rememberedTVs = storage.loadTVs()
        self.selectedTVID = storage.loadSelectedTVID() ?? self.rememberedTVs.first?.id
    }

    var selectedTV: FrameTV? {
        guard let selectedTVID else { return nil }
        return rememberedTVs.first { $0.id == selectedTVID }
    }

    var canSend: Bool {
        artwork != nil && selectedTV != nil && !status.isBusy
    }

    func isTVOnline(_ tv: FrameTV) -> Bool {
        onlineTVIDs.contains(tv.id)
    }

    // MARK: - TV Discovery & Management

    func startDiscovery() {
        discoveryTask?.cancel()
        isDiscovering = true

        let knownHosts = rememberedTVs.map(\.host)
        let service = discoveryService
        let store = storage

        discoveryTask = Task {
            let discovered = await service.discoverFrameTVs(additionalCandidateHosts: knownHosts)
            guard !Task.isCancelled else { return }

            self.onlineTVIDs = Set(discovered.map(\.id))
            let merged = store.mergeDiscovered(discovered)
            self.rememberedTVs = merged.tvs
            self.selectedTVID = merged.selectedID
            self.isDiscovering = false
        }
    }

    func selectTV(_ tv: FrameTV) {
        selectedTVID = tv.id
        storage.saveSelectedTVID(tv.id)
        if case .failed = status {
            status = .idle
        }
    }

    func forgetTV(_ tv: FrameTV) {
        let updated = storage.removeTV(id: tv.id)
        rememberedTVs = updated.tvs
        selectedTVID = updated.selectedID
        onlineTVIDs.remove(tv.id)
    }

    func addManualTV(host: String) async -> Bool {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            manualIPError = "Enter an IP address, e.g. 192.168.1.50."
            return false
        }

        manualIPError = nil
        isProbingManualIP = true
        defer { isProbingManualIP = false }

        do {
            let tv = try await discoveryService.probeManualHost(trimmed)
            rememberedTVs = storage.upsert(tv, select: true)
            selectedTVID = tv.id
            onlineTVIDs.insert(tv.id)
            return true
        } catch {
            manualIPError = error.localizedDescription
            return false
        }
    }

    // MARK: - Artwork Loading

    func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = "Choose Artwork for Frame TV"
        panel.allowedContentTypes = ImageProcessor.supportedContentTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            loadArtwork(from: url)
        }
    }

    func loadArtwork(from url: URL) {
        imageTask?.cancel()
        status = .processingImage

        let processor = imageProcessor
        imageTask = Task {
            do {
                let processed = try await Task.detached(priority: .userInitiated) {
                    try processor.process(url: url)
                }.value
                guard !Task.isCancelled else { return }
                self.artwork = processed
                self.status = .idle
            } catch {
                guard !Task.isCancelled else { return }
                self.status = .failed(error.localizedDescription)
            }
        }
    }

    func loadArtwork(from data: Data, filename: String = "Dropped Artwork.jpg") {
        imageTask?.cancel()
        status = .processingImage

        let processor = imageProcessor
        imageTask = Task {
            do {
                let processed = try await Task.detached(priority: .userInitiated) {
                    try processor.process(data: data, filename: filename)
                }.value
                guard !Task.isCancelled else { return }
                self.artwork = processed
                self.status = .idle
            } catch {
                guard !Task.isCancelled else { return }
                self.status = .failed(error.localizedDescription)
            }
        }
    }

    func clearArtwork() {
        imageTask?.cancel()
        artwork = nil
        if !status.isBusy {
            status = .idle
        }
    }

    func dismissStatus() {
        if !status.isBusy {
            status = .idle
        }
    }

    // MARK: - Sending to Frame TV

    func sendArtwork() {
        guard let artwork, let tv = selectedTV, !status.isBusy else { return }

        uploadTask?.cancel()
        let tvName = tv.name
        let matte = selectedMatte
        let uploadData = artwork.uploadJPEGData(for: matte)
        let client = artClient
        let store = storage

        status = .connecting(tvName: tvName)

        uploadTask = Task {
            do {
                let result = try await client.uploadAndDisplay(
                    imageData: uploadData,
                    to: tv,
                    matte: matte
                ) { stage in
                    Task { @MainActor in
                        switch stage {
                        case .connecting:
                            self.status = .connecting(tvName: tvName)
                        case .awaitingApproval:
                            self.status = .awaitingApproval(tvName: tvName)
                        case .uploading:
                            self.status = .uploading(tvName: tvName)
                        case .displaying:
                            self.status = .displaying(tvName: tvName)
                        }
                    }
                }

                guard !Task.isCancelled else { return }

                if let token = result.updatedToken, !token.isEmpty {
                    self.rememberedTVs = store.updateAuthToken(token, forTVID: tv.id)
                }
                self.onlineTVIDs.insert(tv.id)
                self.status = .succeeded(tvName: tvName, contentID: result.contentID)
            } catch {
                guard !Task.isCancelled else { return }
                self.status = .failed(error.localizedDescription)
            }
        }
    }
}
