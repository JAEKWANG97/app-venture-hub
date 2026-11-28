import CoreGraphics
import Foundation
import CounterCore

/// Runs a counting pass off the main thread.
enum CountEngine {
    static func run(pixels: PixelImage, cgImage: CGImage?, roi: Rect, tap: Point, kind: CrossSectionKind,
                    settings: DetectionSettings, useVision: Bool = true) async -> DetectionResult? {
        await Task.detached(priority: .userInitiated) {
            var extras: [CircleCandidate] = []
            if useVision, let cgImage {
                let rect = roi.pixelRect.clamped(toWidth: pixels.width, height: pixels.height)
                let crop = pixels.cropped(to: rect)
                let local = Point(x: tap.x - Double(rect.x), y: tap.y - Double(rect.y))
                if let sample = SampleEstimator.estimate(in: crop, at: local, kind: kind) {
                    extras = VisionContourProposer.proposals(cgImage: cgImage, roi: roi, expectedRadius: sample.radius)
                }
            }
            return CircleDetector.detect(image: pixels, roi: roi, sampleTap: tap, kind: kind,
                                         settings: settings, extraCandidates: extras)
        }.value
    }
}
