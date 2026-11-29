import CoreGraphics
import Foundation

struct ArtworkItem: Identifiable, Sendable {
    let id: UUID
    let sourceURL: URL?
    let filename: String
    let originalWidth: Int
    let originalHeight: Int
    let croppedSourceWidth: Int
    let croppedSourceHeight: Int
    let outputWidth: Int
    let outputHeight: Int
    let jpegData: Data
    let previewImage: CGImage
    let wasCropped: Bool
    var matte: MatteOption

    /// True when the cropped source artwork has at least native 4K UHD resolution (3840 × 2160).
    var is4K: Bool {
        croppedSourceWidth >= ImageProcessor.targetWidth
            && croppedSourceHeight >= ImageProcessor.targetHeight
    }

    var fileSizeDescription: String {
        ByteCountFormatter.string(fromByteCount: Int64(jpegData.count), countStyle: .file)
    }

    var dimensionsSummary: String {
        if wasCropped {
            return "\(outputWidth) × \(outputHeight) · Cropped from \(originalWidth) × \(originalHeight)"
        }
        if !is4K {
            return "\(originalWidth) × \(originalHeight) · \(fileSizeDescription)"
        }
        return "\(outputWidth) × \(outputHeight) · \(fileSizeDescription)"
    }
}
