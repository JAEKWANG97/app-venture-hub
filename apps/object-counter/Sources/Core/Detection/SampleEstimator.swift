import Foundation

/// What the cross-sections look like.
public enum CrossSectionKind: String, CaseIterable, Sendable, Codable, Identifiable {
    /// Solid ends: rebar, round bar, timber dowels.
    case solid
    /// Hollow ends with a visible bore: pipe, tube, electrical conduit.
    case hollow

    public var id: String { rawValue }
}

/// Size and colour of the item the user tapped.
public struct SampleProfile: Equatable, Sendable {
    public var center: Point
    /// Outer radius in pixels of the analysed image.
    public var radius: Double
    /// Bore radius for hollow items (nil for solid).
    public var boreRadius: Double?
    /// Representative colour of the item's material (centre for solid, wall for hollow).
    public var color: RGB
    /// Typical colour spread of that material (redmean units).
    public var colorSpread: Double
    public var kind: CrossSectionKind

    public init(center: Point, radius: Double, boreRadius: Double?, color: RGB, colorSpread: Double, kind: CrossSectionKind) {
        self.center = center
        self.radius = radius
        self.boreRadius = boreRadius
        self.color = color
        self.colorSpread = colorSpread
        self.kind = kind
    }

    /// Scales the geometry (used when the analysis runs on a downscaled copy).
    public func scaled(by s: Double) -> SampleProfile {
        var p = self
        p.center = Point(x: center.x * s, y: center.y * s)
        p.radius *= s
        p.boreRadius = boreRadius.map { $0 * s }
        return p
    }
}

/// Estimates the tapped item's radius and colour by casting rays outwards from the tap
/// and finding the first (solid) or second (hollow: bore → wall → outside) colour edge.
public enum SampleEstimator {
    public static let rayCount = 32
    /// Minimum redmean colour jump that counts as an edge.
    public static let edgeThreshold: Double = 70

    public static func estimate(in image: PixelImage, at tap: Point, kind: CrossSectionKind, maxRadius: Double? = nil) -> SampleProfile? {
        guard image.width > 4, image.height > 4,
              tap.x >= 0, tap.y >= 0, tap.x < Double(image.width), tap.y < Double(image.height) else { return nil }
        let limit = maxRadius ?? Double(min(image.width, image.height)) / 3
        // Work on a denoised window around the tap so sensor noise is not mistaken for an edge.
        let reach = Int(limit.rounded(.up)) + 4
        let window = PixelRect(x: Int(tap.x) - reach, y: Int(tap.y) - reach, width: 2 * reach + 1, height: 2 * reach + 1)
            .clamped(toWidth: image.width, height: image.height)
        let local = image.cropped(to: window).boxBlurred().boxBlurred()
        let offset = Point(x: Double(window.x), y: Double(window.y))
        guard var p = rawEstimate(in: local, at: Point(x: tap.x - offset.x, y: tap.y - offset.y), kind: kind, limit: limit) else { return nil }
        p.center = tap
        return p
    }

    static func rawEstimate(in image: PixelImage, at tap: Point, kind: CrossSectionKind, limit: Double) -> SampleProfile? {
        let center = image.color(atX: tap.x, y: tap.y)
        let centerPatch = patch(image, at: tap, radius: 1)
        let c0 = RGB.median(centerPatch.isEmpty ? [center] : centerPatch)

        var firstEdges: [Double] = []
        var secondEdges: [Double] = []
        for i in 0..<rayCount {
            let a = Double(i) / Double(rayCount) * 2 * .pi
            let dx = cos(a), dy = sin(a)
            guard let e1 = edge(image, from: tap, dx: dx, dy: dy, startAt: 1, reference: c0, limit: limit) else { continue }
            firstEdges.append(e1)
            if kind == .hollow {
                // Wall colour just past the bore edge, then the next edge leaving the wall.
                // The wall reference is the sample (within a few px past the bore edge) that differs
                // most from the bore; this skips the soft transition of a blurred edge.
                var wallStart = e1 + 1
                var wall = image.color(atX: tap.x + dx * wallStart, y: tap.y + dy * wallStart)
                var bestDist = wall.distance(to: c0)
                var t = e1 + 1.5
                while t <= min(limit, e1 + 6) {
                    let x = tap.x + dx * t, y = tap.y + dy * t
                    if x < 0 || y < 0 || x > Double(image.width - 1) || y > Double(image.height - 1) { break }
                    let c = image.color(atX: x, y: y)
                    let d = c.distance(to: c0)
                    if d > bestDist + 4 { bestDist = d; wall = c; wallStart = t }
                    t += 0.5
                }
                if let e2 = edge(image, from: tap, dx: dx, dy: dy, startAt: wallStart + 0.5, reference: wall, limit: limit) {
                    secondEdges.append(e2)
                }
            }
        }
        guard firstEdges.count >= rayCount / 2 else { return nil }
        let r1 = median(firstEdges)

        switch kind {
        case .solid:
            guard r1 >= 2 else { return nil }
            let pixels = disc(image, at: tap, radius: r1 * 0.7)
            let color = RGB.median(pixels)
            return SampleProfile(center: tap, radius: r1, boreRadius: nil, color: color,
                                 colorSpread: spread(pixels, around: color), kind: .solid)
        case .hollow:
            guard secondEdges.count >= rayCount / 3 else { return nil }
            let r2 = median(secondEdges)
            guard r2 > r1 + 1, r2 >= 3 else { return nil }
            let wallPixels = annulus(image, at: tap, inner: r1 + (r2 - r1) * 0.25, outer: r1 + (r2 - r1) * 0.75)
            let color = RGB.median(wallPixels)
            return SampleProfile(center: tap, radius: r2, boreRadius: r1, color: color,
                                 colorSpread: spread(wallPixels, around: color), kind: .hollow)
        }
    }

    /// Builds a profile from an explicit radius (user-adjusted sample circle).
    public static func profile(in image: PixelImage, center: Point, radius: Double, boreFraction: Double?, kind: CrossSectionKind) -> SampleProfile {
        let r = max(2, radius)
        let pixels: [RGB]
        var bore: Double? = nil
        if kind == .hollow {
            let b = r * min(0.9, max(0.2, boreFraction ?? 0.6))
            bore = b
            pixels = annulus(image, at: center, inner: b + (r - b) * 0.25, outer: b + (r - b) * 0.75)
        } else {
            pixels = disc(image, at: center, radius: r * 0.7)
        }
        let color = RGB.median(pixels.isEmpty ? [image.color(atX: center.x, y: center.y)] : pixels)
        return SampleProfile(center: center, radius: r, boreRadius: bore, color: color,
                             colorSpread: spread(pixels, around: color), kind: kind)
    }

    // MARK: Helpers

    static func edge(_ image: PixelImage, from p: Point, dx: Double, dy: Double, startAt: Double, reference: RGB, limit: Double) -> Double? {
        var t = startAt
        var run = 0
        while t <= limit {
            let x = p.x + dx * t, y = p.y + dy * t
            if x < 0 || y < 0 || x > Double(image.width - 1) || y > Double(image.height - 1) { return nil }
            if image.color(atX: x, y: y).distance(to: reference) > edgeThreshold {
                run += 1
                // Two consecutive samples beyond the threshold → edge sits half a step back.
                if run == 2 { return t - 0.75 }
            } else {
                run = 0
            }
            t += 0.5
        }
        return nil
    }

    static func patch(_ image: PixelImage, at p: Point, radius: Int) -> [RGB] {
        var out: [RGB] = []
        let cx = Int(p.x.rounded()), cy = Int(p.y.rounded())
        for y in (cy - radius)...(cy + radius) where y >= 0 && y < image.height {
            for x in (cx - radius)...(cx + radius) where x >= 0 && x < image.width {
                out.append(image.color(x: x, y: y))
            }
        }
        return out
    }

    static func disc(_ image: PixelImage, at p: Point, radius: Double) -> [RGB] {
        annulus(image, at: p, inner: -1, outer: max(1, radius))
    }

    static func annulus(_ image: PixelImage, at p: Point, inner: Double, outer: Double) -> [RGB] {
        var out: [RGB] = []
        let r = Int(outer.rounded(.up))
        let cx = Int(p.x.rounded()), cy = Int(p.y.rounded())
        let i2 = inner < 0 ? -1 : inner * inner, o2 = outer * outer
        for y in (cy - r)...(cy + r) where y >= 0 && y < image.height {
            for x in (cx - r)...(cx + r) where x >= 0 && x < image.width {
                let dx = Double(x) - p.x, dy = Double(y) - p.y
                let d2 = dx * dx + dy * dy
                if d2 <= o2 && d2 >= i2 { out.append(image.color(x: x, y: y)) }
            }
        }
        return out
    }

    static func spread(_ pixels: [RGB], around c: RGB) -> Double {
        guard !pixels.isEmpty else { return 0 }
        let d = pixels.map { $0.distance(to: c) }.sorted()
        // 80th percentile: robust to highlights / rust specks.
        return d[min(d.count - 1, Int(Double(d.count) * 0.8))]
    }

    static func median(_ v: [Double]) -> Double {
        let s = v.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}
