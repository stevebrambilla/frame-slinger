import Foundation

/// Pure encoding/decoding helpers for Samsung Frame TV Art Mode (`com.samsung.art-app`) messages.
enum SamsungArtProtocol {
    struct D2DConnectionInfo: Equatable, Sendable {
        let ip: String
        let port: UInt16
        let secKey: String
        let secured: Bool
    }

    struct MatteCatalog: Equatable, Sendable {
        let matteTypes: [String]
        let matteColors: [String]
    }

    enum IncomingEvent: Equatable, Sendable {
        case channelConnected(token: String?)
        case channelReady
        case unauthorized
        case timeout
        case matteList(MatteCatalog)
        case readyToUse(D2DConnectionInfo)
        case imageAdded(contentID: String)
        case imageSelected(contentID: String?)
        case artError(code: String, message: String?)
        case ignored
    }

    static func makeWebSocketURL(for tv: FrameTV, appName: String = "Frame Slinger") -> URL? {
        let scheme = tv.tokenAuthSupported ? "wss" : "ws"
        let encodedName = Data(appName.utf8).base64EncodedString()
        var components = URLComponents()
        components.scheme = scheme
        components.host = tv.host
        components.port = tv.port
        components.path = "/api/v2/channels/com.samsung.art-app"
        var items = [URLQueryItem(name: "name", value: encodedName)]
        if let token = tv.authToken, !token.isEmpty {
            items.append(URLQueryItem(name: "token", value: token))
        }
        components.queryItems = items
        return components.url
    }

    static func makeGetMatteListMessage(
        requestID: String = UUID().uuidString
    ) throws -> String {
        let inner: [String: Any] = [
            "request": "get_matte_list",
            "request_id": requestID,
            "id": requestID,
        ]
        return try wrapArtAppRequest(inner)
    }

    static func makeSendImageMessage(
        fileSize: Int,
        fileType: String = "jpg",
        matte: MatteOption = .none,
        supportedColorIDs: [String]? = nil,
        requestID: String = UUID().uuidString,
        connectionID: UInt32 = UInt32.random(in: 1_000_000...UInt32(Int32.max)),
        date: Date = Date()
    ) throws -> String {
        let matteID = matte.samsungMatteID(supportedColorIDs: supportedColorIDs)
        let portraitMatteID = matte.samsungPortraitMatteID(supportedColorIDs: supportedColorIDs)
        let inner: [String: Any] = [
            "request": "send_image",
            "file_type": fileType,
            "request_id": requestID,
            "id": requestID,
            "conn_info": [
                "d2d_mode": "socket",
                "connection_id": Int(connectionID),
                "id": requestID,
            ],
            "image_date": formatExifDate(date),
            "matte_id": matteID,
            "portrait_matte_id": portraitMatteID,
            "file_size": fileSize,
        ]
        return try wrapArtAppRequest(inner)
    }

    static func makeChangeMatteMessage(
        contentID: String,
        matte: MatteOption,
        supportedColorIDs: [String]? = nil,
        requestID: String = UUID().uuidString
    ) throws -> String {
        let matteID = matte.samsungMatteID(supportedColorIDs: supportedColorIDs)
        let portraitMatteID = matte.samsungPortraitMatteID(supportedColorIDs: supportedColorIDs)
        let inner: [String: Any] = [
            "request": "change_matte",
            "content_id": contentID,
            "matte_id": matteID,
            "portrait_matte_id": portraitMatteID,
            "request_id": requestID,
            "id": requestID,
        ]
        return try wrapArtAppRequest(inner)
    }

    static func makeSelectImageMessage(
        contentID: String,
        show: Bool = true,
        requestID: String = UUID().uuidString
    ) throws -> String {
        let inner: [String: Any] = [
            "request": "select_image",
            "content_id": contentID,
            "show": show,
            "request_id": requestID,
            "id": requestID,
        ]
        return try wrapArtAppRequest(inner)
    }

    static func wrapArtAppRequest(_ innerPayload: [String: Any]) throws -> String {
        let innerData = try JSONSerialization.data(withJSONObject: innerPayload, options: [.sortedKeys])
        let innerString = String(decoding: innerData, as: UTF8.self)
        let outer: [String: Any] = [
            "method": "ms.channel.emit",
            "params": [
                "event": "art_app_request",
                "to": "host",
                "data": innerString,
            ],
        ]
        let outerData = try JSONSerialization.data(withJSONObject: outer, options: [.sortedKeys])
        return String(decoding: outerData, as: UTF8.self)
    }

    /// Builds the binary payload sent over the D2D TCP/TLS socket:
    /// `[4-byte big-endian JSON header length][UTF-8 JSON header][raw image bytes]`.
    static func buildD2DUploadFrame(
        imageData: Data,
        secKey: String,
        fileType: String = "jpg",
        fileName: String = "dummy"
    ) throws -> Data {
        let header: [String: Any] = [
            "num": 0,
            "total": 1,
            "fileLength": imageData.count,
            "fileName": fileName,
            "fileType": fileType,
            "secKey": secKey,
            "version": "0.0.1",
        ]
        let headerData = try JSONSerialization.data(withJSONObject: header, options: [.sortedKeys])
        var headerLenBE = UInt32(headerData.count).bigEndian

        var frame = Data(capacity: 4 + headerData.count + imageData.count)
        withUnsafeBytes(of: &headerLenBE) { frame.append(contentsOf: $0) }
        frame.append(headerData)
        frame.append(imageData)
        return frame
    }

    static func parseIncomingMessage(_ text: String, fallbackHost: String) -> IncomingEvent {
        guard let data = text.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = root["event"] as? String else {
            return .ignored
        }

        switch event {
        case "ms.channel.connect":
            let payload = root["data"] as? [String: Any]
            let token = payload?["token"] as? String
            return .channelConnected(token: token)

        case "ms.channel.ready":
            return .channelReady

        case "ms.channel.unauthorized":
            return .unauthorized

        case "ms.channel.timeOut":
            return .timeout

        case "d2d_service_message":
            return parseD2DMessage(root["data"], fallbackHost: fallbackHost)

        default:
            return .ignored
        }
    }

    private static func parseD2DMessage(_ rawData: Any?, fallbackHost: String) -> IncomingEvent {
        let inner: [String: Any]?
        if let str = rawData as? String, let bytes = str.data(using: .utf8) {
            inner = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        } else {
            inner = rawData as? [String: Any]
        }

        guard let inner, let subEvent = inner["event"] as? String else {
            return .ignored
        }

        switch subEvent {
        case "get_matte_list":
            let types = parseMatteListArray(inner["matte_type_list"], key: "matte_type")
            let colors = parseMatteListArray(inner["matte_color_list"], key: "color")
            return .matteList(MatteCatalog(matteTypes: types, matteColors: colors))

        case "ready_to_use":
            guard let connInfo = parseConnInfo(inner["conn_info"], fallbackHost: fallbackHost) else {
                return .artError(code: "bad_conn_info", message: "TV sent incomplete upload connection info.")
            }
            return .readyToUse(connInfo)

        case "image_added":
            guard let contentID = inner["content_id"] as? String, !contentID.isEmpty else {
                return .artError(code: "missing_content_id", message: "TV confirmed upload without a content ID.")
            }
            return .imageAdded(contentID: contentID)

        case "image_selected":
            return .imageSelected(contentID: inner["content_id"] as? String)

        case "error":
            let code = (inner["error_code"] as? String)
                ?? (inner["error_code"].map { "\($0)" })
                ?? "unknown"
            let details = inner["error_detail"] as? String ?? inner["message"] as? String
            return .artError(code: code, message: details)

        default:
            return .ignored
        }
    }

    private static func parseMatteListArray(_ raw: Any?, key: String) -> [String] {
        let items: [[String: Any]]?
        if let str = raw as? String, let data = str.data(using: .utf8) {
            items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        } else {
            items = raw as? [[String: Any]]
        }
        guard let items else { return [] }
        return items.compactMap { $0[key] as? String }
    }

    static func parseConnInfo(_ raw: Any?, fallbackHost: String) -> D2DConnectionInfo? {
        let dict: [String: Any]?
        if let str = raw as? String, let data = str.data(using: .utf8) {
            dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        } else {
            dict = raw as? [String: Any]
        }

        guard let dict else { return nil }

        let ip = (dict["ip"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackHost

        let portInt: Int?
        if let p = dict["port"] as? Int {
            portInt = p
        } else if let pStr = dict["port"] as? String {
            portInt = Int(pStr)
        } else {
            portInt = nil
        }

        guard let portInt, portInt > 0, portInt <= Int(UInt16.max) else {
            return nil
        }

        let secKey = (dict["key"] as? String) ?? (dict["secKey"] as? String) ?? ""

        let secured: Bool
        if let b = dict["secured"] as? Bool {
            secured = b
        } else if let b = dict["sec"] as? Bool {
            secured = b
        } else if let s = dict["secured"] as? String {
            secured = s.lowercased() == "true" || s == "1"
        } else if let i = dict["secured"] as? Int {
            secured = i != 0
        } else {
            secured = false
        }

        return D2DConnectionInfo(
            ip: ip,
            port: UInt16(portInt),
            secKey: secKey,
            secured: secured
        )
    }

    static func formatExifDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.string(from: date)
    }
}
