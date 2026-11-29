import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageProcessorError: LocalizedError, Sendable {
    case unreadableFile
    case unsupportedImage
    case renderingFailed
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Could not read the selected image file."
        case .unsupportedImage:
            return "Unsupported image format. Drop a JPEG, PNG, HEIC, WebP, or TIFF image."
        case .renderingFailed:
            return "Could not render the cropped 4K image."
        case .encodingFailed:
            return "Could not encode the image as JPEG for the Frame TV."
        }
    }
}

struct ImageProcessor: Sendable {
    static let targetWidth = 3840
    static let targetHeight = 2160
    static let targetAspectRatio = Double(targetWidth) / Double(targetHeight)

    static let supportedContentTypes: [UTType] = [
        .jpeg,
        .png,
        .heic,
        .heif,
        .webP,
        .tiff,
    ]

    let jpegQuality: CGFloat

    init(jpegQuality: CGFloat = 0.92) {
        self.jpegQuality = jpegQuality
    }

    func process(url: URL) throws -> ArtworkItem {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ImageProcessorError.unreadableFile
        }

        return try process(
            data: data,
            filename: url.lastPathComponent,
            sourceURL: url
        )
    }

    func process(
        data: Data,
        filename: String = "Artwork.jpg",
        sourceURL: URL? = nil
    ) throws -> ArtworkItem {
        // Apply EXIF orientation automatically using Core Image so portrait HEIC/JPEG photos crop upright.
        guard let ciImage = CIImage(data: data, options: [.applyOrientationProperty: true]),
              ciImage.extent.width > 0,
              ciImage.extent.height > 0 else {
            throw ImageProcessorError.unsupportedImage
        }

        let orientedWidth = Int(ciImage.extent.width.rounded())
        let orientedHeight = Int(ciImage.extent.height.rounded())

        let cropRect = Self.centerCropRect(
            sourceWidth: ciImage.extent.width,
            sourceHeight: ciImage.extent.height,
            origin: ciImage.extent.origin,
            targetAspectRatio: Self.targetAspectRatio
        )

        let wasCropped = abs((Double(orientedWidth) / Double(orientedHeight)) - Self.targetAspectRatio) > 0.002

        let croppedCI = ciImage
            .cropped(to: cropRect)
            .transformed(by: CGAffineTransform(translationX: -cropRect.origin.x, y: -cropRect.origin.y))

        let ciContext = CIContext(options: [
            .workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
            .outputColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any,
        ])

        guard let croppedCG = ciContext.createCGImage(croppedCI, from: CGRect(origin: .zero, size: cropRect.size)) else {
            throw ImageProcessorError.renderingFailed
        }

        let output4K = try renderToSRGB(
            image: croppedCG,
            width: Self.targetWidth,
            height: Self.targetHeight
        )

        let jpegData = try encodeJPEG(image: output4K, quality: jpegQuality)

        // Create a crisp 1080p preview CGImage for smooth SwiftUI rendering while matching the exact 4K crop.
        let preview = (try? renderToSRGB(image: output4K, width: 1920, height: 1080)) ?? output4K

        // For non-16:9 images, also prepare an uncropped aspect-preserving version for `flexible` matte.
        var flexibleJPEGData: Data?
        var flexiblePreviewImage: CGImage?
        var flexibleOutputWidth = Self.targetWidth
        var flexibleOutputHeight = Self.targetHeight

        if wasCropped {
            let normalizedOrigin = ciImage.transformed(
                by: CGAffineTransform(translationX: -ciImage.extent.origin.x, y: -ciImage.extent.origin.y)
            )
            if let uncroppedCG = ciContext.createCGImage(
                normalizedOrigin,
                from: CGRect(origin: .zero, size: ciImage.extent.size)
            ) {
                let fitSize = Self.aspectFitSize(
                    sourceWidth: orientedWidth,
                    sourceHeight: orientedHeight,
                    maxWidth: Self.targetWidth,
                    maxHeight: Self.targetHeight
                )
                flexibleOutputWidth = fitSize.width
                flexibleOutputHeight = fitSize.height

                if let renderedFlex = try? renderToSRGB(
                    image: uncroppedCG,
                    width: fitSize.width,
                    height: fitSize.height
                ), let flexJPEG = try? encodeJPEG(image: renderedFlex, quality: jpegQuality) {
                    flexibleJPEGData = flexJPEG
                    let previewFit = Self.aspectFitSize(
                        sourceWidth: orientedWidth,
                        sourceHeight: orientedHeight,
                        maxWidth: 1920,
                        maxHeight: 1080
                    )
                    flexiblePreviewImage = (try? renderToSRGB(
                        image: renderedFlex,
                        width: previewFit.width,
                        height: previewFit.height
                    )) ?? renderedFlex
                }
            }
        }

        return ArtworkItem(
            id: UUID(),
            sourceURL: sourceURL,
            filename: filename,
            originalWidth: orientedWidth,
            originalHeight: orientedHeight,
            croppedSourceWidth: Int(cropRect.width.rounded()),
            croppedSourceHeight: Int(cropRect.height.rounded()),
            outputWidth: Self.targetWidth,
            outputHeight: Self.targetHeight,
            jpegData: jpegData,
            previewImage: preview,
            flexibleJPEGData: flexibleJPEGData,
            flexiblePreviewImage: flexiblePreviewImage,
            flexibleOutputWidth: flexibleOutputWidth,
            flexibleOutputHeight: flexibleOutputHeight,
            wasCropped: wasCropped
        )
    }

    /// Computes the largest integer size fitting inside `(maxWidth, maxHeight)` while preserving aspect ratio.
    static func aspectFitSize(
        sourceWidth: Int,
        sourceHeight: Int,
        maxWidth: Int,
        maxHeight: Int
    ) -> (width: Int, height: Int) {
        guard sourceWidth > 0, sourceHeight > 0 else {
            return (maxWidth, maxHeight)
        }
        let scale = min(Double(maxWidth) / Double(sourceWidth), Double(maxHeight) / Double(sourceHeight))
        let w = max(1, Int((Double(sourceWidth) * scale).rounded()))
        let h = max(1, Int((Double(sourceHeight) * scale).rounded()))
        return (w, h)
    }

    /// Computes the largest centered rectangle inside `source` matching `targetAspectRatio`.
    static func centerCropRect(
        sourceWidth: CGFloat,
        sourceHeight: CGFloat,
        origin: CGPoint = .zero,
        targetAspectRatio: Double = targetAspectRatio
    ) -> CGRect {
        let sourceAspect = Double(sourceWidth) / Double(sourceHeight)
        if sourceAspect > targetAspectRatio {
            // Source is wider than 16:9 -> trim left & right.
            let targetW = sourceHeight * CGFloat(targetAspectRatio)
            let xOffset = (sourceWidth - targetW) / 2.0
            return CGRect(
                x: origin.x + xOffset,
                y: origin.y,
                width: targetW,
                height: sourceHeight
            )
        } else if sourceAspect < targetAspectRatio {
            // Source is taller than 16:9 -> trim top & bottom.
            let targetH = sourceWidth / CGFloat(targetAspectRatio)
            let yOffset = (sourceHeight - targetH) / 2.0
            return CGRect(
                x: origin.x,
                y: origin.y + yOffset,
                width: sourceWidth,
                height: targetH
            )
        } else {
            return CGRect(x: origin.x, y: origin.y, width: sourceWidth, height: sourceHeight)
        }
    }

    private func renderToSRGB(image: CGImage, width: Int, height: Int) throws -> CGImage {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else {
            throw ImageProcessorError.renderingFailed
        }

        context.interpolationQuality = .high
        // Fill black first so transparent PNGs/WebPs don't produce undefined alpha artifacts.
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        guard let rendered = context.makeImage() else {
            throw ImageProcessorError.renderingFailed
        }
        return rendered
    }

    private func encodeJPEG(image: CGImage, quality: CGFloat) throws -> Data {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw ImageProcessorError.encodingFailed
        }

        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
        ]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ImageProcessorError.encodingFailed
        }
        return output as Data
    }
}
