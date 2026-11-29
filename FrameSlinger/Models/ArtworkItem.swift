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
    /// 3840 × 2160 center-cropped sRGB JPEG for full-bleed & standard 16:9 mattes.
    let jpegData: Data
    /// 1920 × 1080 cropped preview matching `jpegData`.
    let previewImage: CGImage
    /// Aspect-preserving sRGB JPEG (fit inside 3840 × 2160) for `flexible` matte on non-16:9 artwork.
    let flexibleJPEGData: Data?
    /// Aspect-preserving preview CGImage for `flexible` matte on non-16:9 artwork.
    let flexiblePreviewImage: CGImage?
    let flexibleOutputWidth: Int
    let flexibleOutputHeight: Int
    let wasCropped: Bool

    /// True when the cropped source artwork has at least native 4K UHD resolution (3840 × 2160).
    var is4K: Bool {
        croppedSourceWidth >= ImageProcessor.targetWidth
            && croppedSourceHeight >= ImageProcessor.targetHeight
    }

    func isNative4K(for matte: MatteOption) -> Bool {
        if matte.style.preservesOriginalAspectRatio {
            return max(originalWidth, originalHeight) >= ImageProcessor.targetWidth
                || (originalWidth >= ImageProcessor.targetWidth && originalHeight >= ImageProcessor.targetHeight)
        }
        return is4K
    }

    func uploadJPEGData(for matte: MatteOption) -> Data {
        if matte.style.preservesOriginalAspectRatio, let flexibleJPEGData {
            return flexibleJPEGData
        }
        return jpegData
    }

    func previewCGImage(for matte: MatteOption) -> CGImage {
        if matte.style.preservesOriginalAspectRatio, let flexiblePreviewImage {
            return flexiblePreviewImage
        }
        return previewImage
    }

    var fileSizeDescription: String {
        fileSizeDescription(for: .none)
    }

    func fileSizeDescription(for matte: MatteOption) -> String {
        let data = uploadJPEGData(for: matte)
        return ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
    }

    var dimensionsSummary: String {
        dimensionsSummary(for: .none)
    }

    func dimensionsSummary(for matte: MatteOption) -> String {
        let sizeText = fileSizeDescription(for: matte)
        if matte.style.preservesOriginalAspectRatio && wasCropped {
            return "\(flexibleOutputWidth) × \(flexibleOutputHeight) · \(sizeText)"
        }
        if wasCropped {
            return "\(outputWidth) × \(outputHeight) · Cropped from \(originalWidth) × \(originalHeight)"
        }
        if !is4K {
            return "\(originalWidth) × \(originalHeight) · \(sizeText)"
        }
        return "\(outputWidth) × \(outputHeight) · \(sizeText)"
    }
}
