import Foundation
import Network
import os

struct ArtUploadResult: Sendable, Equatable {
    let contentID: String
    let updatedToken: String?
}

enum FrameArtError: LocalizedError, Sendable {
    case invalidTVEndpoint
    case connectionFailed(String)
    case unauthorized
    case timedOut(String)
    case socketTransferFailed(String)
    case tvRejected(code: String, detail: String?)

    var errorDescription: String? {
        switch self {
        case .invalidTVEndpoint:
            return "Could not build the Frame TV WebSocket URL."
        case .connectionFailed(let detail):
            return "Could not connect to the Frame TV: \(detail)"
        case .unauthorized:
            return "Connection was denied on the TV. Try again and select Allow on your Frame TV remote."
        case .timedOut(let stage):
            return "Timed out while \(stage). Make sure the Frame TV is awake or in Art Mode."
        case .socketTransferFailed(let detail):
            return "Image transfer failed: \(detail)"
        case .tvRejected(let code, let detail):
            if let detail, !detail.isEmpty {
                return "Frame TV returned error \(code): \(detail)"
            }
            return "Frame TV returned error \(code)."
        }
    }
}

/// Accepts the local Samsung TV's self-signed TLS certificate on port 8002.
private final class LocalTVTLSDelegate: NSObject, URLSessionDelegate, Sendable {
    let expectedHost: String

    init(expectedHost: String) {
        self.expectedHost = expectedHost
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           challenge.protectionSpace.host == expectedHost,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

actor FrameArtClient {
    enum ProgressStage: Sendable {
        case connecting
        case awaitingApproval
        case uploading
        case displaying
    }

    private var cachedMatteCatalogs: [String: SamsungArtProtocol.MatteCatalog] = [:]

    func uploadAndDisplay(
        imageData: Data,
        to tv: FrameTV,
        matte: MatteOption = .none,
        onStageChange: @escaping @Sendable (ProgressStage) -> Void
    ) async throws -> ArtUploadResult {
        guard let url = SamsungArtProtocol.makeWebSocketURL(for: tv) else {
            throw FrameArtError.invalidTVEndpoint
        }

        onStageChange(.connecting)

        let config = URLSessionConfiguration.ephemeral
        config.waitsForConnectivity = false
        config.timeoutIntervalForRequest = 35
        let delegate = LocalTVTLSDelegate(expectedHost: tv.host)
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        let wsTask = session.webSocketTask(with: url)
        wsTask.resume()

        defer {
            wsTask.cancel(with: .normalClosure, reason: nil)
            session.invalidateAndCancel()
        }

        // If unpaired, nudge the UI after a brief delay to let the user know the TV prompt is waiting.
        let approvalHintTask: Task<Void, Never>? = tv.isPaired ? nil : Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled {
                onStageChange(.awaitingApproval)
            }
        }

        let updatedToken: String?
        do {
            updatedToken = try await waitForChannelConnect(
                on: wsTask,
                fallbackHost: tv.host,
                timeoutSeconds: tv.isPaired ? 12 : 45
            )
            approvalHintTask?.cancel()
        } catch {
            approvalHintTask?.cancel()
            throw error
        }

        onStageChange(.uploading)

        // Query the TV's supported matte list once per TV so firmware color spelling quirks are handled automatically.
        var supportedColors = cachedMatteCatalogs[tv.id]?.matteColors
        if matte.isEnabled && supportedColors == nil {
            if let catalog = try? await fetchMatteCatalog(on: wsTask, fallbackHost: tv.host) {
                cachedMatteCatalogs[tv.id] = catalog
                supportedColors = catalog.matteColors
            }
        }

        let sendImagePayload = try SamsungArtProtocol.makeSendImageMessage(
            fileSize: imageData.count,
            fileType: "jpg",
            matte: matte,
            supportedColorIDs: supportedColors
        )
        try await sendText(sendImagePayload, on: wsTask)

        let connInfo = try await waitForReadyToUse(
            on: wsTask,
            fallbackHost: tv.host,
            timeoutSeconds: 15
        )

        let frame = try SamsungArtProtocol.buildD2DUploadFrame(
            imageData: imageData,
            secKey: connInfo.secKey,
            fileType: "jpg"
        )
        try await sendOverD2DSocket(frame: frame, connInfo: connInfo)

        let contentID = try await waitForImageAdded(
            on: wsTask,
            fallbackHost: tv.host,
            timeoutSeconds: 30
        )

        onStageChange(.displaying)

        let selectPayload = try SamsungArtProtocol.makeSelectImageMessage(
            contentID: contentID,
            show: true
        )
        try await sendText(selectPayload, on: wsTask)

        // Wait briefly for confirmation; some firmwares display immediately without sending `image_selected`.
        _ = try? await waitForImageSelected(
            on: wsTask,
            fallbackHost: tv.host,
            timeoutSeconds: 5
        )

        return ArtUploadResult(contentID: contentID, updatedToken: updatedToken)
    }

    // MARK: - WebSocket Helpers

    private func sendText(_ text: String, on wsTask: URLSessionWebSocketTask) async throws {
        do {
            try await wsTask.send(.string(text))
        } catch {
            throw FrameArtError.connectionFailed(error.localizedDescription)
        }
    }

    private func receiveEvent(
        on wsTask: URLSessionWebSocketTask,
        fallbackHost: String,
        timeoutSeconds: Double
    ) async throws -> SamsungArtProtocol.IncomingEvent {
        try await withTimeout(seconds: timeoutSeconds, stage: "waiting for TV response") {
            let message = try await wsTask.receive()
            switch message {
            case .string(let text):
                return SamsungArtProtocol.parseIncomingMessage(text, fallbackHost: fallbackHost)
            case .data(let data):
                let text = String(decoding: data, as: UTF8.self)
                return SamsungArtProtocol.parseIncomingMessage(text, fallbackHost: fallbackHost)
            @unknown default:
                return .ignored
            }
        }
    }

    private func waitForChannelConnect(
        on wsTask: URLSessionWebSocketTask,
        fallbackHost: String,
        timeoutSeconds: Double
    ) async throws -> String? {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else {
                throw FrameArtError.timedOut("connecting to the TV")
            }

            let event = try await receiveEvent(
                on: wsTask,
                fallbackHost: fallbackHost,
                timeoutSeconds: remaining
            )

            switch event {
            case .channelConnected(let token):
                return token
            case .unauthorized:
                throw FrameArtError.unauthorized
            case .timeout:
                throw FrameArtError.timedOut("waiting for TV approval")
            case .artError(let code, let detail):
                throw FrameArtError.tvRejected(code: code, detail: detail)
            default:
                continue
            }
        }
    }

    private func fetchMatteCatalog(
        on wsTask: URLSessionWebSocketTask,
        fallbackHost: String
    ) async throws -> SamsungArtProtocol.MatteCatalog? {
        let payload = try SamsungArtProtocol.makeGetMatteListMessage()
        try await sendText(payload, on: wsTask)

        let deadline = Date().addingTimeInterval(2.5)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { return nil }
            let event = try await receiveEvent(
                on: wsTask,
                fallbackHost: fallbackHost,
                timeoutSeconds: remaining
            )
            switch event {
            case .matteList(let catalog):
                return catalog
            case .artError:
                return nil
            default:
                continue
            }
        }
    }

    private func waitForReadyToUse(
        on wsTask: URLSessionWebSocketTask,
        fallbackHost: String,
        timeoutSeconds: Double
    ) async throws -> SamsungArtProtocol.D2DConnectionInfo {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else {
                throw FrameArtError.timedOut("preparing artwork upload")
            }

            let event = try await receiveEvent(
                on: wsTask,
                fallbackHost: fallbackHost,
                timeoutSeconds: remaining
            )

            switch event {
            case .readyToUse(let connInfo):
                return connInfo
            case .unauthorized:
                throw FrameArtError.unauthorized
            case .artError(let code, let detail):
                throw FrameArtError.tvRejected(code: code, detail: detail)
            default:
                continue
            }
        }
    }

    private func waitForImageAdded(
        on wsTask: URLSessionWebSocketTask,
        fallbackHost: String,
        timeoutSeconds: Double
    ) async throws -> String {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else {
                throw FrameArtError.timedOut("confirming upload on TV")
            }

            let event = try await receiveEvent(
                on: wsTask,
                fallbackHost: fallbackHost,
                timeoutSeconds: remaining
            )

            switch event {
            case .imageAdded(let contentID):
                return contentID
            case .artError(let code, let detail):
                throw FrameArtError.tvRejected(code: code, detail: detail)
            default:
                continue
            }
        }
    }

    private func waitForImageSelected(
        on wsTask: URLSessionWebSocketTask,
        fallbackHost: String,
        timeoutSeconds: Double
    ) async throws {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { return }

            let event = try await receiveEvent(
                on: wsTask,
                fallbackHost: fallbackHost,
                timeoutSeconds: remaining
            )

            switch event {
            case .imageSelected:
                return
            case .artError(let code, let detail):
                throw FrameArtError.tvRejected(code: code, detail: detail)
            default:
                continue
            }
        }
    }

    // MARK: - D2D Socket Transfer (TCP or TLS-over-TCP)

    private func sendOverD2DSocket(
        frame: Data,
        connInfo: SamsungArtProtocol.D2DConnectionInfo
    ) async throws {
        guard let port = NWEndpoint.Port(rawValue: connInfo.port) else {
            throw FrameArtError.socketTransferFailed("Invalid upload port \(connInfo.port).")
        }

        let queue = DispatchQueue(label: "ca.brambilla.FrameSlinger.d2d", qos: .userInitiated)
        let parameters: NWParameters
        if connInfo.secured {
            let tlsOptions = NWProtocolTLS.Options()
            sec_protocol_options_set_verify_block(
                tlsOptions.securityProtocolOptions,
                { _, _, verifyComplete in
                    verifyComplete(true)
                },
                queue
            )
            parameters = NWParameters(tls: tlsOptions)
        } else {
            parameters = .tcp
        }

        let connection = NWConnection(
            host: NWEndpoint.Host(connInfo.ip),
            port: port,
            using: parameters
        )

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let resumed = OSAllocatedUnfairLock(initialState: false)

            @Sendable func finish(_ result: Result<Void, Error>) {
                let shouldResume = resumed.withLock { alreadyResumed -> Bool in
                    guard !alreadyResumed else { return false }
                    alreadyResumed = true
                    return true
                }
                guard shouldResume else { return }
                connection.stateUpdateHandler = nil
                connection.cancel()
                continuation.resume(with: result)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    connection.send(
                        content: frame,
                        contentContext: .finalMessage,
                        isComplete: true,
                        completion: .contentProcessed { sendError in
                            if let sendError {
                                finish(.failure(FrameArtError.socketTransferFailed(sendError.localizedDescription)))
                            } else {
                                finish(.success(()))
                            }
                        }
                    )
                case .failed(let error):
                    finish(.failure(FrameArtError.socketTransferFailed(error.localizedDescription)))
                case .waiting(let error):
                    finish(.failure(FrameArtError.socketTransferFailed(error.localizedDescription)))
                case .cancelled:
                    finish(.failure(FrameArtError.socketTransferFailed("Upload socket cancelled.")))
                default:
                    break
                }
            }

            connection.start(queue: queue)
        }
    }

    private func withTimeout<T: Sendable>(
        seconds: Double,
        stage: String,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw FrameArtError.timedOut(stage)
            }

            defer { group.cancelAll() }
            guard let first = try await group.next() else {
                throw FrameArtError.timedOut(stage)
            }
            return first
        }
    }
}
