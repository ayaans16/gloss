import CoreGraphics
import Foundation
import ImageIO
import PDFKit

enum PageRenderer {
    /// Keeps poster-sized pages and large photos from using too much memory.
    private static let maxPixelLength: CGFloat = 4096

    static func image(of page: PDFPage, scale: CGFloat = 2) -> CGImage? {
        let bounds = page.bounds(for: .cropBox)
        let isSideways = page.rotation % 180 != 0
        let size = isSideways
            ? CGSize(width: bounds.height, height: bounds.width)
            : bounds.size
        guard size.width > 0, size.height > 0 else { return nil }

        let scale = min(scale, maxPixelLength / max(size.width, size.height))
        let width = max(1, Int(size.width * scale))
        let height = max(1, Int(size.height * scale))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .cropBox, to: context)
        return context.makeImage()
    }

    /// Loads an image file upright, applying any orientation in its metadata.
    static func image(at url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelLength,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
