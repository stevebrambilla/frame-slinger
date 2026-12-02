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

/// Decouples `URLSessionWebSocketTask.receive()` from Swift task cancellation so soft timeouts
/// (e.g. `ms.channel.ready`, `get_matte_list`, `image_selected`) never deadlock or hang.
private actor WebSocketEventQueue {
    private let wsTask: URLSessionWebSocketTask
    private let fallbackHost: String
    private var buffered: [Result<SamsungArtProtocol.IncomingEvent, Error>] = []
    private var waiter: CheckedContinuation<SamsungArtProtocol.IncomingEvent?, Error>?
    private var isClosed = false
    private var readerTask: Task<Void, Never>?

    init(wsTask: URLSessionWebSocketTask, fallbackHost: String) {
        self.wsTask = wsTask
        self.fallbackHost = fallbackHost
    }

    func start() {
        guard readerTask == nil else { return }
        let task = wsTask
        let host = fallbackHost
        readerTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    let event: SamsungArtProtocol.IncomingEvent
                    switch message {
                    case .string(let text):
                        event = SamsungArtProtocol.parseIncomingMessage(text, fallbackHost: host)
                    case .data(let data):
                        let text = String(decoding: data, as: UTF8.self)
                        event = SamsungArtProtocol.parseIncomingMessage(text, fallbackHost: host)
                    @unknown default:
                        event = .ignored
                    }
                    await self?.enqueue(.success(event))
                } catch {
                    await self?.enqueue(.failure(FrameArtError.connectionFailed(error.localizedDescription)))
                    return
                }
            }
        }
    }

    func close() {
        isClosed = true
        readerTask?.cancel()
        readerTask = nil
        wsTask.cancel(with: .normalClosure, reason: nil)
        if let pending = waiter {
            waiter = nil
            pending.resume(returning: nil)
        }
    }

    /// Returns the next incoming event, or `nil` if `timeoutSeconds` elapses without an event.
    func nextEvent(timeoutSeconds: Double) async throws -> SamsungArtProtocol.IncomingEvent? {
        if !buffered.isEmpty {
            let item = buffered.removeFirst()
            return try item.get()
        }
        if isClosed {
            return nil
        }

        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0.05, timeoutSeconds)))
            if !Task.isCancelled {
                await self?.expireWaiter()
            }
        }
        defer { timeoutTask.cancel() }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if !self.buffered.isEmpty {
                    let item = self.buffered.removeFirst()
                    continuation.resume(with: item.map { Optional($0) })
                } else if self.isClosed {
                    continuation.resume(returning: nil)
                } else {
                    self.waiter = continuation
                }
            }
        } onCancel: {
            Task { [weak self] in
                await self?.expireWaiter()
            }
        }
    }

    private func enqueue(_ result: Result<SamsungArtProtocol.IncomingEvent, Error>) {
        if let pending = waiter {
            waiter = nil
            pending.resume(with: result.map { Optional($0) })
        } else if !isClosed {
            buffered.append(result)
        }
    }

    private func expireWaiter() {
        if let pending = waiter {
            waiter = nil
            pending.resume(returning: nil)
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

        let events = WebSocketEventQueue(wsTask: wsTask, fallbackHost: tv.host)
        await events.start()

        defer {
            Task { await events.close() }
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
                events: events,
                timeoutSeconds: tv.isPaired ? 12 : 45
            )
            approvalHintTask?.cancel()
        } catch {
            approvalHintTask?.cancel()
            throw error
        }

        // Wait briefly for `ms.channel.ready` (2022+ Frame TVs emit this immediately after connect).
        await waitBrieflyForChannelReady(events: events, timeoutSeconds: 1.5)

        onStageChange(.uploading)

        // Query the TV's supported matte list once per TV so firmware color spelling quirks are handled automatically.
        var supportedColors = cachedMatteCatalogs[tv.id]?.matteColors
        if matte.isEnabled && supportedColors == nil {
            if let catalog = try? await fetchMatteCatalog(on: wsTask, events: events) {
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
            events: events,
            timeoutSeconds: 15
        )

        let frame = try SamsungArtProtocol.buildD2DUploadFrame(
            imageData: imageData,
            secKey: connInfo.secKey,
            fileType: "jpg"
        )
        try await sendOverD2DSocket(frame: frame, connInfo: connInfo, timeoutSeconds: 30)

        let contentID = try await waitForImageAdded(
            events: events,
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
            events: events,
            timeoutSeconds: 4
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

    private func waitForChannelConnect(
        events: WebSocketEventQueue,
        timeoutSeconds: Double
    ) async throws -> String? {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else {
                throw FrameArtError.timedOut("connecting to the TV")
            }

            guard let event = try await events.nextEvent(timeoutSeconds: remaining) else {
                throw FrameArtError.timedOut("connecting to the TV")
            }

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

    private func waitBrieflyForChannelReady(
        events: WebSocketEventQueue,
        timeoutSeconds: Double
    ) async {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while deadline.timeIntervalSinceNow > 0 {
            guard let event = try? await events.nextEvent(timeoutSeconds: deadline.timeIntervalSinceNow) else {
                return
            }
            if case .channelReady = event {
                return
            }
        }
    }

    private func fetchMatteCatalog(
        on wsTask: URLSessionWebSocketTask,
        events: WebSocketEventQueue
    ) async throws -> SamsungArtProtocol.MatteCatalog? {
        let payload = try SamsungArtProtocol.makeGetMatteListMessage()
        try await sendText(payload, on: wsTask)

        let deadline = Date().addingTimeInterval(2.5)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { return nil }
            guard let event = try await events.nextEvent(timeoutSeconds: remaining) else {
                return nil
            }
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
        events: WebSocketEventQueue,
        timeoutSeconds: Double
    ) async throws -> SamsungArtProtocol.D2DConnectionInfo {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else {
                throw FrameArtError.timedOut("preparing artwork upload")
            }

            guard let event = try await events.nextEvent(timeoutSeconds: remaining) else {
                throw FrameArtError.timedOut("preparing artwork upload")
            }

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
        events: WebSocketEventQueue,
        timeoutSeconds: Double
    ) async throws -> String {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else {
                throw FrameArtError.timedOut("confirming upload on TV")
            }

            guard let event = try await events.nextEvent(timeoutSeconds: remaining) else {
                throw FrameArtError.timedOut("confirming upload on TV")
            }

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
        events: WebSocketEventQueue,
        timeoutSeconds: Double
    ) async throws {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while true {
            let remaining = deadline.timeIntervalSinceNow
            guard remaining > 0 else { return }

            guard let event = try await events.nextEvent(timeoutSeconds: remaining) else {
                return
            }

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
        connInfo: SamsungArtProtocol.D2DConnectionInfo,
        timeoutSeconds: Double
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

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let resumed = OSAllocatedUnfairLock(initialState: false)
                let timer = DispatchSource.makeTimerSource(queue: queue)

                @Sendable func finish(_ result: Result<Void, Error>) {
                    let shouldResume = resumed.withLock { alreadyResumed -> Bool in
                        guard !alreadyResumed else { return false }
                        alreadyResumed = true
                        return true
                    }
                    guard shouldResume else { return }
                    timer.cancel()
                    connection.stateUpdateHandler = nil
                    connection.cancel()
                    continuation.resume(with: result)
                }

                timer.schedule(deadline: .now() + timeoutSeconds)
                timer.setEventHandler {
                    finish(.failure(FrameArtError.timedOut("transferring image bytes to the TV")))
                }
                timer.resume()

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
        } onCancel: {
            connection.cancel()
        }
    }
}
