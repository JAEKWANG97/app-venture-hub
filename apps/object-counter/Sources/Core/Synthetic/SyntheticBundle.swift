import Foundation

/// Deterministic SplitMix64 RNG (same output on every platform).
public struct SeededRandom: Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    public mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    public mutating func uniform(_ lo: Double, _ hi: Double) -> Double { lo + (hi - lo) * unit() }

    /// Standard normal (Box–Muller).
    public mutating func gaussian() -> Double {
        let u1 = max(1e-12, unit()), u2 = unit()
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }
}

/// Generates photo-like bundles of round cross-sections with known ground truth.
/// Used by unit tests (accuracy targets) and by the app's sample photos / screenshots.
public struct SyntheticBundleSpec: Equatable, Sendable {
    public enum Packing: String, Sendable { case hexagonal, square }
    public enum Outline: Equatable, Sendable {
        case rectangle(columns: Int, rows: Int)
        /// Items whose centre falls inside a circle of this many item radii.
        case round(radiusInItems: Double)
    }

    public var kind: CrossSectionKind
    public var outline: Outline
    public var packing: Packing
    public var radius: Double
    /// Visible shadow gap between neighbouring items (px).
    public var gap: Double
    public var positionJitter: Double
    /// Relative radius variation (0.05 = ±5 %).
    public var radiusJitter: Double
    public var background: RGB
    public var shadow: RGB
    public var material: RGB
    public var bore: RGB
    public var boreFraction: Double
    public var noise: Double
    /// Left-to-right illumination fall-off (0 = flat, 0.3 = right side 30 % darker).
    public var lightingFalloff: Double
    public var margin: Double
    public var seed: UInt64

    public init(kind: CrossSectionKind = .solid, outline: Outline = .rectangle(columns: 8, rows: 6),
                packing: Packing = .hexagonal, radius: Double = 18, gap: Double = 3,
                positionJitter: Double = 0.8, radiusJitter: Double = 0.04,
                background: RGB = RGB(70, 72, 76), shadow: RGB = RGB(28, 24, 22),
                material: RGB = RGB(158, 92, 52), bore: RGB = RGB(24, 24, 26), boreFraction: Double = 0.62,
                noise: Double = 6, lightingFalloff: Double = 0.15, margin: Double = 30, seed: UInt64 = 1) {
        self.kind = kind
        self.outline = outline
        self.packing = packing
        self.radius = radius
        self.gap = gap
        self.positionJitter = positionJitter
        self.radiusJitter = radiusJitter
        self.background = background
        self.shadow = shadow
        self.material = material
        self.bore = bore
        self.boreFraction = boreFraction
        self.noise = noise
        self.lightingFalloff = lightingFalloff
        self.margin = margin
        self.seed = seed
    }

    // Presets used by the app's sample photos.
    public static let rebar = SyntheticBundleSpec(kind: .solid, outline: .round(radiusInItems: 13), radius: 26, gap: 3.5,
                                                  material: RGB(150, 86, 48), noise: 7, margin: 40, seed: 7)
    public static let pipe = SyntheticBundleSpec(kind: .hollow, outline: .rectangle(columns: 7, rows: 8), radius: 34, gap: 4,
                                                 background: RGB(92, 96, 100), material: RGB(176, 178, 182),
                                                 bore: RGB(30, 30, 34), boreFraction: 0.72, noise: 6, margin: 40, seed: 11)
    public static let conduit = SyntheticBundleSpec(kind: .hollow, outline: .round(radiusInItems: 11), radius: 28, gap: 3,
                                                    background: RGB(48, 52, 58), shadow: RGB(18, 18, 20),
                                                    material: RGB(214, 214, 206), bore: RGB(36, 36, 40),
                                                    boreFraction: 0.68, noise: 5, margin: 40, seed: 23)
}

public struct SyntheticBundle: Sendable {
    public var image: PixelImage
    public var centers: [Point]
    public var radii: [Double]
    public var spec: SyntheticBundleSpec

    public static func make(_ spec: SyntheticBundleSpec) -> SyntheticBundle {
        var rng = SeededRandom(seed: spec.seed)
        let pitch = 2 * spec.radius + spec.gap
        let rowStep = spec.packing == .hexagonal ? pitch * 0.8660254 : pitch
        var raw: [Point] = []
        switch spec.outline {
        case let .rectangle(columns, rows):
            for row in 0..<rows {
                let offset = spec.packing == .hexagonal && row % 2 == 1 ? pitch / 2 : 0
                for col in 0..<columns {
                    raw.append(Point(x: Double(col) * pitch + offset, y: Double(row) * rowStep))
                }
            }
        case let .round(radiusInItems):
            let limit = radiusInItems * spec.radius
            let n = Int((limit / rowStep).rounded(.up)) + 1
            for row in -n...n {
                let offset = spec.packing == .hexagonal && abs(row) % 2 == 1 ? pitch / 2 : 0
                for col in -n...n {
                    let p = Point(x: Double(col) * pitch + offset, y: Double(row) * rowStep)
                    if (p.x * p.x + p.y * p.y).squareRoot() <= limit - spec.radius { raw.append(p) }
                }
            }
        }
        let minX = raw.map(\.x).min() ?? 0, minY = raw.map(\.y).min() ?? 0
        let maxX = raw.map(\.x).max() ?? 0, maxY = raw.map(\.y).max() ?? 0
        let pad = spec.margin + spec.radius + spec.gap
        let width = Int((maxX - minX + 2 * pad).rounded(.up))
        let height = Int((maxY - minY + 2 * pad).rounded(.up))
        var centers: [Point] = []
        var radii: [Double] = []
        for p in raw {
            centers.append(Point(x: p.x - minX + pad + rng.uniform(-1, 1) * spec.positionJitter,
                                 y: p.y - minY + pad + rng.uniform(-1, 1) * spec.positionJitter))
            radii.append(spec.radius * (1 + rng.uniform(-1, 1) * spec.radiusJitter))
        }

        // Render: background → shadow halo around every item → items (4×4 supersampled edges).
        var pixels = [RGB](repeating: spec.background, count: width * height)
        let shadowReach = spec.gap / 2 + 1.5
        func paint(_ c: Point, _ r: Double, _ shade: (Double) -> RGB?) {
            let x0 = max(0, Int(c.x - r - 1)), x1 = min(width - 1, Int(c.x + r + 1))
            let y0 = max(0, Int(c.y - r - 1)), y1 = min(height - 1, Int(c.y + r + 1))
            guard x0 <= x1, y0 <= y1 else { return }
            for y in y0...y1 {
                for x in x0...x1 {
                    var cov = 0.0
                    var rs = 0.0, gs = 0.0, bs = 0.0
                    for sy in 0..<4 {
                        for sx in 0..<4 {
                            let px = Double(x) + (Double(sx) + 0.5) / 4, py = Double(y) + (Double(sy) + 0.5) / 4
                            let d = ((px - c.x) * (px - c.x) + (py - c.y) * (py - c.y)).squareRoot()
                            if d <= r, let col = shade(d / r) {
                                cov += 1 / 16
                                rs += col.r / 16; gs += col.g / 16; bs += col.b / 16
                            }
                        }
                    }
                    if cov > 0 {
                        let i = y * width + x
                        let base = pixels[i]
                        pixels[i] = RGB(base.r * (1 - cov) + rs, base.g * (1 - cov) + gs, base.b * (1 - cov) + bs)
                    }
                }
            }
        }
        for (c, r) in zip(centers, radii) {
            paint(c, r + shadowReach) { _ in spec.shadow }
        }
        for (c, r) in zip(centers, radii) {
            let tint = rng.uniform(-10, 10)
            paint(c, r) { t in
                if spec.kind == .hollow, t <= spec.boreFraction {
                    // Bore: dark, slightly lighter at the very centre (light falling inside).
                    let lift = (1 - t / spec.boreFraction) * 12
                    return RGB(spec.bore.r + lift, spec.bore.g + lift, spec.bore.b + lift)
                }
                // Material: mild rim darkening (bevel) + per-item tint.
                let rim = t > 0.85 ? (t - 0.85) / 0.15 * 0.25 : 0
                let k = 1 - rim
                return RGB((spec.material.r + tint) * k, (spec.material.g + tint * 0.6) * k, (spec.material.b + tint * 0.4) * k)
            }
        }
        var image = PixelImage(width: width, height: height, fill: spec.background)
        for y in 0..<height {
            let lightRow = 1.0
            for x in 0..<width {
                let light = lightRow * (1 - spec.lightingFalloff * Double(x) / Double(max(1, width - 1)))
                let p = pixels[y * width + x]
                let n = spec.noise
                image.setColor(x: x, y: y, RGB(p.r * light + rng.gaussian() * n,
                                               p.g * light + rng.gaussian() * n,
                                               p.b * light + rng.gaussian() * n))
            }
        }
        return SyntheticBundle(image: image, centers: centers, radii: radii, spec: spec)
    }
}

/// Matches detections to ground truth (greedy nearest within `tolerance`) for accuracy tests.
public enum CountAccuracy {
    public struct Report: Equatable, Sendable {
        public var truePositives: Int
        public var falsePositives: Int
        public var falseNegatives: Int
        public var precision: Double { truePositives + falsePositives == 0 ? 1 : Double(truePositives) / Double(truePositives + falsePositives) }
        public var recall: Double { truePositives + falseNegatives == 0 ? 1 : Double(truePositives) / Double(truePositives + falseNegatives) }
    }

    public static func evaluate(_ detected: [Point], truth: [Point], tolerance: Double) -> Report {
        var unmatched = truth
        var tp = 0, fp = 0
        for d in detected {
            if let i = unmatched.indices.min(by: { unmatched[$0].distance(to: d) < unmatched[$1].distance(to: d) }),
               unmatched[i].distance(to: d) <= tolerance {
                unmatched.remove(at: i)
                tp += 1
            } else {
                fp += 1
            }
        }
        return Report(truePositives: tp, falsePositives: fp, falseNegatives: unmatched.count)
    }
}
