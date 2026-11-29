import Foundation

struct FrameTV: Identifiable, Codable, Hashable, Sendable {
    /// Stable device identifier (`duid` from Samsung `/api/v2/`), or `"ip:<host>"` fallback.
    let id: String
    var name: String
    var modelName: String
    var host: String
    var port: Int
    var tokenAuthSupported: Bool
    var macAddress: String?
    var authToken: String?
    var lastSeenAt: Date

    var isPaired: Bool {
        guard tokenAuthSupported else { return true }
        return authToken != nil && !(authToken?.isEmpty ?? true)
    }

    var displaySubtitle: String {
        if modelName.isEmpty {
            return host
        }
        return "\(modelName) · \(host)"
    }
}
