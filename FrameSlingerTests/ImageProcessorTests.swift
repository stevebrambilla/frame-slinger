import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import FrameSlinger

struct ImageProcessorTests {
    @Test func centerCropRectTrimsWidthForUltrawide() {
        let rect = ImageProcessor.centerCropRect(sourceWidth: 3200, sourceHeight: 900)
        #expect(abs(rect.width - 1600) < 0.01)
        #expect(abs(rect.height - 900) < 0.01)
        #expect(abs(rect.origin.x - 800) < 0.01)
        #expect(abs(rect.origin.y - 0) < 0.01)
    }

    @Test func centerCropRectTrimsHeightForPortrait() {
        let rect = ImageProcessor.centerCropRect(sourceWidth: 1600, sourceHeight: 2000)
        #expect(abs(rect.width - 1600) < 0.01)
        #expect(abs(rect.height - 900) < 0.01)
        #expect(abs(rect.origin.x - 0) < 0.01)
        #expect(abs(rect.origin.y - 550) < 0.01)
    }

    @Test func processesPortraitImageInto4K16x9SRGBJPEG() throws {
        let pngData = try makeSolidPNG(width: 600, height: 800)
        let processor = ImageProcessor()
        let item = try processor.process(data: pngData, filename: "portrait.png")

        #expect(item.originalWidth == 600)
        #expect(item.originalHeight == 800)
        #expect(item.outputWidth == 3840)
        #expect(item.outputHeight == 2160)
        #expect(item.wasCropped == true)
        #expect(item.flexibleJPEGData != nil)
        #expect(item.flexibleOutputWidth == 1620)
        #expect(item.flexibleOutputHeight == 2160)

        let flexData = item.uploadJPEGData(for: MatteOption(style: .flexible, color: .warm))
        let flexSource = try #require(CGImageSourceCreateWithData(flexData as CFData, nil))
        let flexProps = try #require(CGImageSourceCopyPropertiesAtIndex(flexSource, 0, nil) as? [CFString: Any])
        #expect(flexProps[kCGImagePropertyPixelWidth] as? Int == 1620)
        #expect(flexProps[kCGImagePropertyPixelHeight] as? Int == 2160)

        let source = try #require(CGImageSourceCreateWithData(item.jpegData as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(props[kCGImagePropertyPixelWidth] as? Int == 3840)
        #expect(props[kCGImagePropertyPixelHeight] as? Int == 2160)
        #expect(CGImageSourceGetType(source) as String? == UTType.jpeg.identifier)
    }

    @Test func exact16x9ImageMarksWasCroppedFalseAndNon4K() throws {
        let pngData = try makeSolidPNG(width: 1920, height: 1080)
        let processor = ImageProcessor()
        let item = try processor.process(data: pngData, filename: "hd.png")

        #expect(item.wasCropped == false)
        #expect(item.is4K == false)
        #expect(item.outputWidth == 3840)
        #expect(item.outputHeight == 2160)
    }

    @Test func native4KImageSetsIs4KTrue() throws {
        let pngData = try makeSolidPNG(width: 3840, height: 2160)
        let processor = ImageProcessor()
        let item = try processor.process(data: pngData, filename: "uhd.png")

        #expect(item.wasCropped == false)
        #expect(item.is4K == true)
        #expect(item.croppedSourceWidth == 3840)
        #expect(item.croppedSourceHeight == 2160)
    }

    private func makeSolidPNG(width: Int, height: Int) throws -> Data {
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let ctx = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        ctx.setFillColor(CGColor(srgbRed: 0.2, green: 0.45, blue: 0.75, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let cgImage = try #require(ctx.makeImage())

        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImage, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }
}
