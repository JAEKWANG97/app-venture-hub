import CoreGraphics
import Vision
import CounterCore

/// Extra circle candidates from Apple Vision's contour detector.
///
/// The pure-Swift detector (colour mask + distance transform) does the heavy lifting; Vision
/// contributes round outlines it finds independently (useful when a gap is faint). Every
/// proposal is re-scored by `CircleDetector` against the tapped sample and de-duplicated by NMS,
/// so a bad proposal cannot add a dot on its own.
enum VisionContourProposer {
    static func proposals(cgImage: CGImage, roi: Rect, expectedRadius: Double, maxProposals: Int = 4000) -> [CircleCandidate] {
        let full = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        let crop = CGRect(x: roi.x, y: roi.y, width: roi.width, height: roi.height).integral.intersection(full)
        guard crop.width >= 16, crop.height >= 16, let cropped = cgImage.cropping(to: crop) else { return [] }

        let request = VNDetectContoursRequest()
        request.contrastAdjustment = 1.5
        request.detectsDarkOnLight = true
        request.maximumImageDimension = 1024
        let handler = VNImageRequestHandler(cgImage: cropped, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return []
        }
        guard let observation = request.results?.first else { return [] }

        let cw = Double(crop.width), ch = Double(crop.height)
        var out: [CircleCandidate] = []
        let count = min(observation.contourCount, 20_000)
        for i in 0..<count {
            guard let contour = try? observation.contour(at: i) else { continue }
            let normalized = contour.normalizedPoints
            guard normalized.count >= 8 else { continue }
            // Vision uses normalized, bottom-left-origin coordinates of the cropped image.
            let points = normalized.map { p in
                Point(x: Double(p.x) * cw + Double(crop.minX), y: (1 - Double(p.y)) * ch + Double(crop.minY))
            }
            guard let fit = CircleFit.fit(points), fit.roundness >= 0.85 else { continue }
            let ratio = fit.radius / max(1, expectedRadius)
            // Outer outlines (~1×) or bores of hollow items (~0.5–0.9×) are both fine: the centre is what matters.
            guard ratio >= 0.45, ratio <= 1.5 else { continue }
            out.append(CircleCandidate(center: fit.center, radius: expectedRadius, score: 0))
            if out.count >= maxProposals { break }
        }
        return out
    }
}
