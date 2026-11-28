import Foundation

/// Tunables for one counting pass.
public struct DetectionSettings: Equatable, Sendable {
    /// 0 = strict colour match, 1 = loose. 0.5 is the default.
    public var sensitivity: Double
    /// Candidates below this combined score are dropped.
    public var minScore: Double
    /// Kept detections below this score are flagged "uncertain" for review.
    public var uncertainBelow: Double
    /// The analysis image is downscaled so the sample radius is about this many pixels…
    public var targetRadius: Double
    /// …and its longest side is at most this many pixels.
    public var maxWorkingSide: Double

    public init(sensitivity: Double = 0.5, minScore: Double = 0.5, uncertainBelow: Double = 0.72,
                targetRadius: Double = 16, maxWorkingSide: Double = 1600) {
        self.sensitivity = sensitivity
        self.minScore = minScore
        self.uncertainBelow = uncertainBelow
        self.targetRadius = targetRadius
        self.maxWorkingSide = maxWorkingSide
    }

    public static let `default` = DetectionSettings()
}

public struct DetectionResult: Equatable, Sendable {
    /// Detections in source-photo pixel coordinates, in reading order.
    public var detections: [Detection]
    /// Sample profile in source-photo pixel coordinates.
    public var sample: SampleProfile
    public var workingScale: Double
    public var colorTolerance: Double

    public var count: Int { detections.count }
    public var uncertainCount: Int { detections.filter(\.isUncertain).count }
}

/// Counts round cross-sections similar to one tapped sample.
///
/// Pipeline (all on-device, pure Swift):
/// 1. Crop to the ROI, measure the tapped sample (radius + material colour).
/// 2. Downscale so the sample is ~16 px in radius (speed + noise robustness).
/// 3. Colour-similarity mask → morphological opening → bore filling for hollow items.
/// 4. Exact Euclidean distance transform; local maxima ≈ item centres (this separates
///    touching items in a tight bundle as long as a thin gap or shadow line is visible).
/// 5. Score each peak (size vs sample, mask fill, colour match), merge optional external
///    candidates (Apple Vision contours on iOS), non-max suppression, flag uncertain ones.
public enum CircleDetector {
    public static func detect(
        image: PixelImage,
        roi: Rect? = nil,
        sampleTap: Point,
        kind: CrossSectionKind,
        settings: DetectionSettings = .default,
        radiusOverride: Double? = nil,
        extraCandidates: [CircleCandidate] = []
    ) -> DetectionResult? {
        let full = Rect(x: 0, y: 0, width: Double(image.width), height: Double(image.height))
        let roiRect = (roi ?? full).pixelRect.clamped(toWidth: image.width, height: image.height)
        guard roiRect.width >= 8, roiRect.height >= 8 else { return nil }
        let origin = Point(x: Double(roiRect.x), y: Double(roiRect.y))
        let tap = Point(x: sampleTap.x - origin.x, y: sampleTap.y - origin.y)
        guard tap.x >= 0, tap.y >= 0, tap.x < Double(roiRect.width), tap.y < Double(roiRect.height) else { return nil }

        let crop = image.cropped(to: roiRect)
        let measured: SampleProfile?
        if let r = radiusOverride {
            measured = SampleEstimator.profile(in: crop, center: tap, radius: r, boreFraction: nil, kind: kind)
        } else {
            measured = SampleEstimator.estimate(in: crop, at: tap, kind: kind)
        }
        guard let sampleFull = measured, sampleFull.radius >= 2 else { return nil }

        // Working scale.
        let maxSide = Double(max(crop.width, crop.height))
        // Hollow items need the wall to stay ≥ ~5 px thick after downscaling.
        var target = settings.targetRadius
        if kind == .hollow, let bore = sampleFull.boreRadius {
            let wallFraction = max(0.08, (sampleFull.radius - bore) / sampleFull.radius)
            target = max(target, 5 / wallFraction)
        }
        var s = min(1, target / sampleFull.radius, settings.maxWorkingSide / maxSide)
        s = max(s, min(1, 6 / sampleFull.radius))
        let work = crop.scaled(by: s).boxBlurred()
        let sx = Double(work.width) / Double(crop.width)
        let sample = sampleFull.scaled(by: sx)
        let r = sample.radius

        let factor = 0.6 + 0.8 * max(0, min(1, settings.sensitivity))
        let tolerance = max(35, min(140, sample.colorSpread * 1.6 + 30)) * factor

        var mask = BinaryMask.colorSimilarity(work, to: sample.color, tolerance: tolerance)
        if kind == .solid {
            if r >= 6 { mask = mask.opened() }
        } else {
            // Seal small breaks in thin walls before filling bores.
            mask = mask.closed()
        }
        if kind == .hollow {
            let bore = sample.boreRadius ?? r * 0.6
            let boreArea = Double.pi * bore * bore
            mask = mask.fillingHoles { hole in
                let a = Double(hole.area)
                let aspect = Double(hole.boxWidth) / Double(hole.boxHeight)
                return a >= 0.25 * boreArea && a <= 2.2 * boreArea && hole.extent >= 0.55 && aspect > 0.5 && aspect < 2
            }
        }
        let dt = mask.distanceTransform()

        // Local maxima of the distance transform.
        let w = work.width, h = work.height
        let win = max(1, Int((0.4 * r).rounded()))
        let rowMax = slidingMax(dt, width: w, height: h, radius: win, horizontal: true)
        let localMax = slidingMax(rowMax, width: w, height: h, radius: win, horizontal: false)
        var candidates: [CircleCandidate] = []
        let minPeak = 0.55 * r
        for y in 0..<h {
            for x in 0..<w {
                let v = dt[y * w + x]
                guard v >= minPeak, v >= localMax[y * w + x] - 1e-9 else { continue }
                let c = Point(x: Double(x) + 0.5, y: Double(y) + 0.5)
                let score = Self.score(center: c, estimatedRadius: v, sample: sample, mask: mask, image: work, tolerance: tolerance)
                candidates.append(CircleCandidate(center: c, radius: v, score: score))
            }
        }
        for e in extraCandidates {
            let c = Point(x: (e.center.x - origin.x) * sx, y: (e.center.y - origin.y) * sx)
            guard c.x >= 0, c.y >= 0, c.x < Double(w), c.y < Double(h) else { continue }
            let er = e.radius * sx
            let score = Self.score(center: c, estimatedRadius: er, sample: sample, mask: mask, image: work, tolerance: tolerance)
            candidates.append(CircleCandidate(center: c, radius: er, score: score))
        }

        let kept = NonMaxSuppression.suppress(candidates.filter { $0.score >= settings.minScore }, minCenterDistance: 1.15 * r)

        var detections: [Detection] = kept.map { c in
            let sizeRatio = c.radius / r
            let nearEdge = c.center.x < 0.6 * r || c.center.y < 0.6 * r
                || c.center.x > Double(w) - 0.6 * r || c.center.y > Double(h) - 0.6 * r
            let uncertain = c.score < settings.uncertainBelow || sizeRatio < 0.72 || sizeRatio > 1.3 || nearEdge
            let displayRadius = (0.5 * c.radius + 0.5 * r) / sx
            return Detection(
                center: Point(x: c.center.x / sx + origin.x, y: c.center.y / sx + origin.y),
                radius: displayRadius, score: c.score, isUncertain: uncertain, source: .automatic)
        }
        let sampleOut = sampleFull.scaled(by: 1).withCenter(Point(x: sampleFull.center.x + origin.x, y: sampleFull.center.y + origin.y))
        detections = ReadingOrder.sorted(detections, rowTolerance: sampleFull.radius)
        return DetectionResult(detections: detections, sample: sampleOut, workingScale: sx, colorTolerance: tolerance)
    }

    /// Combined 0…1 score: size agreement (45 %), mask fill (35 %), colour match (20 %).
    static func score(center c: Point, estimatedRadius rr: Double, sample: SampleProfile, mask: BinaryMask, image: PixelImage, tolerance: Double) -> Double {
        let r = sample.radius
        let sizeScore = max(0, 1 - abs(rr / r - 1) / 0.45)
        let step = max(1, r / 6)
        var inside = 0, total = 0
        var colorSum = 0.0, colorN = 0
        let reach = 0.8 * r
        let innerColor = sample.kind == .hollow ? (sample.boreRadius ?? 0.6 * r) * 1.1 : -1
        var dy = -reach
        while dy <= reach {
            var dx = -reach
            while dx <= reach {
                let d = (dx * dx + dy * dy).squareRoot()
                if d <= reach {
                    let x = Int((c.x + dx).rounded(.down)), y = Int((c.y + dy).rounded(.down))
                    if x >= 0, y >= 0, x < mask.width, y < mask.height {
                        total += 1
                        if mask[x, y] { inside += 1 }
                        if d >= innerColor {
                            let dist = image.color(x: x, y: y).shadeTolerantDistance(to: sample.color)
                            colorSum += max(0, 1 - dist / (tolerance * 1.5))
                            colorN += 1
                        }
                    }
                }
                dx += step
            }
            dy += step
        }
        let fill = total > 0 ? Double(inside) / Double(total) : 0
        let color = colorN > 0 ? colorSum / Double(colorN) : 0
        return 0.45 * sizeScore + 0.35 * fill + 0.2 * color
    }

    /// 1-D sliding-window maximum (radius `k`) along rows or columns.
    static func slidingMax(_ v: [Double], width w: Int, height h: Int, radius k: Int, horizontal: Bool) -> [Double] {
        var out = [Double](repeating: 0, count: v.count)
        let lines = horizontal ? h : w
        let len = horizontal ? w : h
        var deque = [Int](repeating: 0, count: len)
        for line in 0..<lines {
            @inline(__always) func idx(_ i: Int) -> Int { horizontal ? line * w + i : i * w + line }
            var head = 0, tail = 0
            var next = 0
            for i in 0..<len {
                // Window [i-k, i+k]: push indices up to i+k.
                while next <= min(len - 1, i + k) {
                    let val = v[idx(next)]
                    while tail > head && v[idx(deque[tail - 1])] <= val { tail -= 1 }
                    deque[tail] = next
                    tail += 1
                    next += 1
                }
                while deque[head] < i - k { head += 1 }
                out[idx(i)] = v[idx(deque[head])]
            }
        }
        return out
    }
}

extension SampleProfile {
    func withCenter(_ c: Point) -> SampleProfile {
        var p = self
        p.center = c
        return p
    }
}
