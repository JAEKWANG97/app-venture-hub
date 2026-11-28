import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Memory-safe image decoding for picked photos.
///
/// Uses ImageIO thumbnails so a 48 MP HEIC never gets fully decoded: the result is at most
/// `maxPixelSize` on the long edge and has EXIF orientation baked in (`.up`), which keeps
/// normalized coordinates, angle math and exports consistent.
enum ImageDownsampler {
    static let defaultMaxPixelSize: CGFloat = 2048

    static func downsample(data: Data, maxPixelSize: CGFloat = defaultMaxPixelSize) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // apply EXIF orientation
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
    }
}
