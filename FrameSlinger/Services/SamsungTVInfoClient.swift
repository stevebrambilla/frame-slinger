import Foundation

struct SamsungTVProbeResult: Sendable, Equatable {
    let tv: FrameTV
    let isFrameTV: Bool
}

enum SamsungTVInfoError: LocalizedError, Sendable {
    case invalidHost(String)
    case unreachable(String)
    case invalidResponse(String)
    case notAFrameTV(name: String, model: String)

    var errorDescription: String? {
        switch self {
        case .invalidHost(let host):
            return "“\(host)” is not a valid IP address or hostname."
        case .unreachable(let host):
            return "Could not reach a Samsung TV at \(host). Make sure the TV is powered on or in Art Mode."
        case .invalidResponse(let host):
            return "Device at \(host) did not return valid Samsung TV info."
        case .notAFrameTV(let name, let model):
            return "“\(name)” (\(model)) does not report Frame TV Art Mode support."
        }
    }
}

struct SamsungTVInfoClient: Sendable {
    private let timeout: TimeInterval

    init(timeout: TimeInterval = 2.5) {
        self.timeout = timeout
    }

    func probe(host: String) async throws -> SamsungTVProbeResult {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty,
              let url = URL(string: "http://\(trimmedHost):8001/api/v2/") else {
            throw SamsungTVInfoError.invalidHost(host)
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.waitsForConnectivity = false
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw SamsungTVInfoError.unreachable(trimmedHost)
        }

        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw SamsungTVInfoError.invalidResponse(trimmedHost)
        }

        return try Self.parseInfoResponse(data, host: trimmedHost)
    }

    static func parseInfoResponse(
        _ data: Data,
        host: String,
        now: Date = Date()
    ) throws -> SamsungTVProbeResult {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SamsungTVInfoError.invalidResponse(host)
        }

        let device = root["device"] as? [String: Any] ?? [:]

        // Some Tizen models include capabilities inside a JSON-encoded `isSupport` string.
        var supportMap: [String: Any] = [:]
        if let supportString = root["isSupport"] as? String,
           let supportData = supportString.data(using: .utf8),
           let parsedSupport = try? JSONSerialization.jsonObject(with: supportData) as? [String: Any] {
            supportMap = parsedSupport
        } else if let supportDict = root["isSupport"] as? [String: Any] {
            supportMap = supportDict
        }

        let rawName = (device["name"] as? String)
            ?? (root["name"] as? String)
            ?? "Samsung Frame TV"
        let cleanName = decodeBasicHTMLEntities(rawName).trimmingCharacters(in: .whitespacesAndNewlines)
        let modelName = (device["modelName"] as? String) ?? ""
        let duid = (device["duid"] as? String)
            ?? (root["id"] as? String)
            ?? "ip:\(host)"
        let wifiMac = device["wifiMac"] as? String

        let frameTVFlag = boolValue(device["FrameTVSupport"])
            ?? boolValue(supportMap["FrameTVSupport"])
            ?? modelName.uppercased().contains("LS03")

        let tokenAuthFlag = boolValue(device["TokenAuthSupport"])
            ?? boolValue(supportMap["TokenAuthSupport"])
            ?? true

        let tv = FrameTV(
            id: duid,
            name: cleanName.isEmpty ? "Samsung Frame TV" : cleanName,
            modelName: modelName,
            host: host,
            port: tokenAuthFlag ? 8002 : 8001,
            tokenAuthSupported: tokenAuthFlag,
            macAddress: wifiMac,
            authToken: nil,
            lastSeenAt: now
        )

        return SamsungTVProbeResult(tv: tv, isFrameTV: frameTVFlag)
    }

    private static func boolValue(_ raw: Any?) -> Bool? {
        if let bool = raw as? Bool {
            return bool
        }
        if let string = raw as? String {
            switch string.lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no": return false
            default: return nil
            }
        }
        if let int = raw as? Int {
            return int != 0
        }
        return nil
    }

    private static func decodeBasicHTMLEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }
}
