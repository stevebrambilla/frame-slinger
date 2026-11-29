import Foundation

enum SlingStatus: Equatable, Sendable {
    case idle
    case processingImage
    case connecting(tvName: String)
    case awaitingApproval(tvName: String)
    case uploading(tvName: String)
    case displaying(tvName: String)
    case succeeded(tvName: String, contentID: String)
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .processingImage, .connecting, .awaitingApproval, .uploading, .displaying:
            return true
        case .idle, .succeeded, .failed:
            return false
        }
    }

    var message: String? {
        switch self {
        case .idle:
            return nil
        case .processingImage:
            return "Preparing 4K 16:9 artwork…"
        case .connecting(let tvName):
            return "Connecting to \(tvName)…"
        case .awaitingApproval(let tvName):
            return "Select Allow on \(tvName) with your TV remote…"
        case .uploading(let tvName):
            return "Sending artwork to \(tvName)…"
        case .displaying(let tvName):
            return "Displaying on \(tvName)…"
        case .succeeded(let tvName, _):
            return "Displayed on \(tvName)"
        case .failed(let errorMessage):
            return errorMessage
        }
    }
}
