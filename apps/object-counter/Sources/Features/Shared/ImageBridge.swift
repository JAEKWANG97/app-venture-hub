import CoreGraphics
import SwiftUI
import UIKit
import CounterCore

extension UIImage {
    /// Redraws upright (EXIF orientation applied) at scale 1, longest side ≤ `maxSide` pixels.
    /// Counting runs on this image so detections map 1:1 to its pixels.
    func normalizedForCounting(maxSide: CGFloat = 2400) -> UIImage {
        let px = CGSize(width: size.width * scale, height: size.height * scale)
        let f = min(1, maxSide / max(px.width, px.height, 1))
        let target = CGSize(width: max(1, (px.width * f).rounded()), height: max(1, (px.height * f).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

extension PixelImage {
    /// RGBA8 copy of a CGImage in sRGB.
    init?(cgImage: CGImage) {
        let w = cgImage.width, h = cgImage.height
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ok = data.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .none
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        for i in stride(from: 3, to: data.count, by: 4) { data[i] = 255 }
        self.init(width: w, height: h, rgba: data)
    }

    /// CGImage view of the pixels (used for the generated sample photos).
    func makeCGImage() -> CGImage? {
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(rgba) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Built-in sample photos generated on-device from the synthetic bundle generator.
/// They let people try the app without a real bundle nearby and never consume free counts.
enum SamplePhoto: String, CaseIterable, Identifiable {
    case rebar, pipe, conduit

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .rebar: return "Rebar bundle"
        case .pipe: return "Steel pipe stack"
        case .conduit: return "Conduit bundle"
        }
    }

    var spec: SyntheticBundleSpec {
        switch self {
        case .rebar: return .rebar
        case .pipe: return .pipe
        case .conduit: return .conduit
        }
    }

    var kind: CrossSectionKind { spec.kind }

    func make() -> (image: UIImage, bundle: SyntheticBundle)? {
        let bundle = SyntheticBundle.make(spec)
        guard let cg = bundle.image.makeCGImage() else { return nil }
        return (UIImage(cgImage: cg), bundle)
    }
}

extension Color {
    /// Brand green (same values as the AccentColor asset), defined in code so it never falls back to system blue.
    static let brand = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.20, green: 0.78, blue: 0.52, alpha: 1)
            : UIColor(red: 0.00, green: 0.60, blue: 0.40, alpha: 1)
    })
}
