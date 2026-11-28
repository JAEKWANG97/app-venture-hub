import SwiftUI
import UIKit
import CounterCore

/// What the count screen was opened with.
struct CountInput: Identifiable {
    let id = UUID()
    let image: UIImage
    /// Built-in sample photos never consume free counts.
    let isSample: Bool
    var suggestedKind: CrossSectionKind?
    /// Screenshot demo only: pre-set area / sample tap / memo.
    var demo: CountDemo?
}

struct CountDemo {
    var roi: Rect?
    var tap: Point?
    var memo: String = ""
}

@MainActor
@Observable
final class CountModel {
    enum Phase: Equatable {
        case area      // drag to choose the counting area
        case sample    // tap one item
        case review    // dots shown; tap to add/remove
    }

    let image: UIImage
    let pixels: PixelImage?
    let cgImage: CGImage?
    let isSample: Bool

    var phase: Phase = .sample
    var kind: CrossSectionKind
    var roi: Rect
    var sampleTap: Point? = nil
    var sensitivity: Double = 0.5
    var memo: String = ""
    private(set) var sheet: CountSheet? = nil
    private(set) var result: DetectionResult? = nil
    private(set) var isDetecting = false
    var message: LocalizedStringKey? = nil

    var imageSize: CGSize { CGSize(width: pixels?.width ?? 1, height: pixels?.height ?? 1) }
    var fullRect: Rect { Rect(x: 0, y: 0, width: Double(imageSize.width), height: Double(imageSize.height)) }

    init(input: CountInput) {
        let normalized = input.image.normalizedForCounting()
        let cg = normalized.cgImage
        let px = cg.flatMap(PixelImage.init(cgImage:))
        image = normalized
        cgImage = cg
        pixels = px
        isSample = input.isSample
        kind = input.suggestedKind ?? .solid
        let w = Double(px?.width ?? 1), h = Double(px?.height ?? 1)
        roi = input.demo?.roi ?? Rect(x: 0, y: 0, width: w, height: h)
        memo = input.demo?.memo ?? ""
        if px == nil { message = "This photo could not be read. Please try another one." }
    }

    // MARK: Area

    func setArea(from a: Point, to b: Point) {
        let r = Rect.normalized(from: a, to: b, boundsWidth: Double(imageSize.width), boundsHeight: Double(imageSize.height))
        guard r.width >= 24, r.height >= 24 else { return }
        roi = r
    }

    func resetArea() { roi = fullRect }

    var isAreaCropped: Bool {
        roi.width < Double(imageSize.width) - 1 || roi.height < Double(imageSize.height) - 1
    }

    // MARK: Detection

    func detect(at tap: Point) async {
        guard let pixels, roi.contains(tap), !isDetecting else {
            if !roi.contains(tap) { message = "Tap an item inside the counting area." }
            return
        }
        sampleTap = tap
        isDetecting = true
        message = nil
        let settings = DetectionSettings(sensitivity: sensitivity)
        let result = await CountEngine.run(pixels: pixels, cgImage: cgImage, roi: roi, tap: tap, kind: kind, settings: settings)
        isDetecting = false
        guard let result, result.count > 0 else {
            message = kind == .hollow
                ? "Couldn't read that item. Tap the centre of one pipe end, or switch to Solid."
                : "Couldn't read that item. Tap the centre of one bar end, or switch to Hollow."
            phase = .sample
            return
        }
        self.result = result
        sheet = CountSheet(detections: result.detections, itemRadius: result.sample.radius)
        phase = .review
    }

    func rerun() async {
        guard let tap = sampleTap else { return }
        await detect(at: tap)
    }

    func startOver() {
        sheet = nil
        result = nil
        sampleTap = nil
        phase = .sample
    }

    // MARK: Review

    func tapInReview(at p: Point) {
        guard sheet != nil else { return }
        sheet?.tap(at: p)
    }

    func removeUncertain() { sheet?.removeAllUncertain() }

    func keepAllUncertain() {
        guard let sheet else { return }
        for d in sheet.detections where d.isUncertain { self.sheet?.confirm(id: d.id) }
    }

    func annotatedImage(date: Date = Date()) -> UIImage {
        AnnotatedImageRenderer.render(image: image, detections: sheet?.detections ?? [], roi: isAreaCropped ? roi : nil,
                                      memo: memo, date: date)
    }

    func photoCount(date: Date = Date()) -> PhotoCount? {
        guard let sheet else { return nil }
        return PhotoCount(sheet: sheet, date: date, kind: kind, memo: memo.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
