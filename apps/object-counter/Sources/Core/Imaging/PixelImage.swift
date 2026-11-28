import Foundation

/// 8-bit sRGB colour.
public struct RGB: Equatable, Hashable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    public var luminance: Double { 0.299 * r + 0.587 * g + 0.114 * b }

    /// "Redmean" weighted Euclidean distance: cheap, roughly perceptual, 0...~765.
    public func distance(to o: RGB) -> Double {
        let rm = (r + o.r) / 2
        let dr = r - o.r, dg = g - o.g, db = b - o.b
        return ((2 + rm / 256) * dr * dr + 4 * dg * dg + (2 + (255 - rm) / 256) * db * db).squareRoot()
    }

    /// Colour distance that tolerates moderate shading (uneven light, bevels, shadows on one side):
    /// the pixel is brightness-matched to the reference within ×0.75…×1.33 before comparing, and
    /// any remaining brightness mismatch adds a small penalty. Dark gaps and bores stay far away.
    public func shadeTolerantDistance(to reference: RGB) -> Double {
        let lp = max(1, luminance), lr = max(1, reference.luminance)
        let k = lr / lp
        let kc = Swift.min(1.33, Swift.max(0.75, k))
        let matched = RGB(r * kc, g * kc, b * kc)
        return matched.distance(to: reference) + 20 * abs(log(kc))
    }

    public static func mean(_ colors: [RGB]) -> RGB {
        guard !colors.isEmpty else { return RGB(0, 0, 0) }
        var r = 0.0, g = 0.0, b = 0.0
        for c in colors { r += c.r; g += c.g; b += c.b }
        let n = Double(colors.count)
        return RGB(r / n, g / n, b / n)
    }

    /// Per-channel median (robust to specks and specular highlights).
    public static func median(_ colors: [RGB]) -> RGB {
        guard !colors.isEmpty else { return RGB(0, 0, 0) }
        func med(_ v: [Double]) -> Double {
            let s = v.sorted()
            return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
        }
        return RGB(med(colors.map(\.r)), med(colors.map(\.g)), med(colors.map(\.b)))
    }
}

/// Integer pixel rectangle (origin top-left).
public struct PixelRect: Equatable, Sendable {
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Int { x + width }
    public var maxY: Int { y + height }
    public var isEmpty: Bool { width <= 0 || height <= 0 }

    public func clamped(toWidth w: Int, height h: Int) -> PixelRect {
        let x0 = max(0, min(w, x)), y0 = max(0, min(h, y))
        let x1 = max(x0, min(w, maxX)), y1 = max(y0, min(h, maxY))
        return PixelRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}

/// Tightly packed RGBA8 bitmap (row-major, top-left origin). Alpha is ignored by detection.
public struct PixelImage: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public var rgba: [UInt8]

    public init(width: Int, height: Int, rgba: [UInt8]) {
        precondition(width >= 0 && height >= 0 && rgba.count == width * height * 4, "bad bitmap size")
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    public init(width: Int, height: Int, fill: RGB) {
        self.width = width
        self.height = height
        var data = [UInt8](repeating: 255, count: width * height * 4)
        let r = UInt8(clamping: Int(fill.r.rounded())), g = UInt8(clamping: Int(fill.g.rounded())), b = UInt8(clamping: Int(fill.b.rounded()))
        for i in 0..<(width * height) {
            data[i * 4] = r
            data[i * 4 + 1] = g
            data[i * 4 + 2] = b
        }
        self.rgba = data
    }

    @inline(__always)
    public func color(x: Int, y: Int) -> RGB {
        let i = (y * width + x) * 4
        return RGB(Double(rgba[i]), Double(rgba[i + 1]), Double(rgba[i + 2]))
    }

    /// Nearest-pixel sample with edge clamping (for ray casting at sub-pixel positions).
    public func color(atX x: Double, y: Double) -> RGB {
        let xi = max(0, min(width - 1, Int(x.rounded())))
        let yi = max(0, min(height - 1, Int(y.rounded())))
        return color(x: xi, y: yi)
    }

    public mutating func setColor(x: Int, y: Int, _ c: RGB) {
        let i = (y * width + x) * 4
        rgba[i] = UInt8(clamping: Int(c.r.rounded()))
        rgba[i + 1] = UInt8(clamping: Int(c.g.rounded()))
        rgba[i + 2] = UInt8(clamping: Int(c.b.rounded()))
        rgba[i + 3] = 255
    }

    public func cropped(to rect: PixelRect) -> PixelImage {
        let r = rect.clamped(toWidth: width, height: height)
        guard !r.isEmpty else { return PixelImage(width: 0, height: 0, rgba: []) }
        var out = [UInt8](repeating: 0, count: r.width * r.height * 4)
        for row in 0..<r.height {
            let src = ((r.y + row) * width + r.x) * 4
            let dst = row * r.width * 4
            out[dst..<(dst + r.width * 4)] = rgba[src..<(src + r.width * 4)]
        }
        return PixelImage(width: r.width, height: r.height, rgba: out)
    }

    /// 3×3 box blur (edge pixels average their in-bounds neighbours). Suppresses sensor noise
    /// and rust speckle before colour masking.
    public func boxBlurred() -> PixelImage {
        guard width >= 3, height >= 3 else { return self }
        var out = rgba
        for y in 0..<height {
            let y0 = max(0, y - 1), y1 = min(height - 1, y + 1)
            for x in 0..<width {
                let x0 = max(0, x - 1), x1 = min(width - 1, x + 1)
                var r = 0, g = 0, b = 0, n = 0
                for yy in y0...y1 {
                    var i = (yy * width + x0) * 4
                    for _ in x0...x1 {
                        r += Int(rgba[i]); g += Int(rgba[i + 1]); b += Int(rgba[i + 2]); n += 1
                        i += 4
                    }
                }
                let o = (y * width + x) * 4
                out[o] = UInt8(r / n); out[o + 1] = UInt8(g / n); out[o + 2] = UInt8(b / n)
            }
        }
        return PixelImage(width: width, height: height, rgba: out)
    }

    /// Area-average downscale by `factor` (> 0, ≤ 1). Returns `self` for factor ≥ 1.
    public func scaled(by factor: Double) -> PixelImage {
        guard factor < 0.999, width > 0, height > 0 else { return self }
        let nw = max(1, Int((Double(width) * factor).rounded()))
        let nh = max(1, Int((Double(height) * factor).rounded()))
        var out = [UInt8](repeating: 255, count: nw * nh * 4)
        let sx = Double(width) / Double(nw), sy = Double(height) / Double(nh)
        for y in 0..<nh {
            let y0 = Int(Double(y) * sy), y1 = max(y0 + 1, min(height, Int(Double(y + 1) * sy)))
            for x in 0..<nw {
                let x0 = Int(Double(x) * sx), x1 = max(x0 + 1, min(width, Int(Double(x + 1) * sx)))
                var r = 0, g = 0, b = 0, n = 0
                for yy in y0..<y1 {
                    var i = (yy * width + x0) * 4
                    for _ in x0..<x1 {
                        r += Int(rgba[i]); g += Int(rgba[i + 1]); b += Int(rgba[i + 2]); n += 1
                        i += 4
                    }
                }
                let o = (y * nw + x) * 4
                out[o] = UInt8(r / n); out[o + 1] = UInt8(g / n); out[o + 2] = UInt8(b / n)
            }
        }
        return PixelImage(width: nw, height: nh, rgba: out)
    }
}
