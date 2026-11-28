import Foundation
import SwiftUI
import CounterCore

/// Deterministic demo scenes for App Store screenshots (Simulator, **Debug builds only**).
///
/// Launch with `-screenshotScene <name>`; see `scripts/capture_screenshots.sh`.
/// The built-in generated sample photos replace the camera. In Release builds `scene` is
/// always `nil`, so none of this can be triggered.
enum ScreenshotScene: String {
    case home      // session with three counted photos
    case area      // sample photo, counting area framed, waiting for the sample tap
    case rebar     // rebar bundle counted
    case pipe      // pipe stack counted with an area crop (edge items flagged)
    case paywall
}

enum ScreenshotMode {
    static var scene: ScreenshotScene? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "screenshotScene").flatMap(ScreenshotScene.init(rawValue:))
        #else
        nil
        #endif
    }

    /// Resets persisted state so every capture starts from the same state. Runs before stores exist.
    @MainActor
    static func prepare() {
        guard scene != nil else { return }
        let defaults = UserDefaults.standard
        [CountQuota.usedKey, SessionStore.sessionKey, "store.cachedIsPro"].forEach { defaults.removeObject(forKey: $0) }
        SessionStore.removeAllImages()
        // Show a partly used free allowance, like a real user a few days in.
        defaults.set(3, forKey: CountQuota.usedKey)
    }

    /// Fills the session with real counts of the generated sample photos.
    @MainActor
    static func seed(_ session: SessionStore) {
        guard let scene, scene == .home || scene == .paywall else { return }
        session.title = String(localized: "Delivery #1042")
        let base = Date(timeIntervalSince1970: 1_796_000_000) // fixed timestamps
        let memos = [String(localized: "D13 · bundle A"), String(localized: "50A steel pipe"), String(localized: "PVC conduit 28")]
        for (i, sample) in SamplePhoto.allCases.enumerated() {
            guard let made = sample.make(), let cg = made.image.cgImage, let pixels = PixelImage(cgImage: cg) else { continue }
            let tap = made.bundle.centers[made.bundle.centers.count / 2]
            guard let result = CircleDetector.detect(image: pixels, sampleTap: tap, kind: sample.kind) else { continue }
            let sheet = CountSheet(detections: result.detections, itemRadius: result.sample.radius)
            let date = base.addingTimeInterval(Double(i) * 780)
            let photo = PhotoCount(sheet: sheet, date: date, kind: sample.kind, memo: memos[i])
            let annotated = AnnotatedImageRenderer.render(image: made.image, detections: sheet.detections, roi: nil, memo: memos[i], date: date)
            session.add(photo, annotated: annotated)
        }
    }

    /// Opens the count screen / paywall for the scene once Home is on screen.
    @MainActor
    static func apply(home: HomeView) {
        guard let scene else { return }
        switch scene {
        case .home:
            break
        case .paywall:
            home.showPaywall()
        case .area:
            guard let made = SamplePhoto.rebar.make() else { return }
            let w = Double(made.bundle.image.width), h = Double(made.bundle.image.height)
            let roi = Rect(x: w * 0.04, y: h * 0.04, width: w * 0.92, height: h * 0.92)
            home.present(made.image, isSample: true, kind: .solid, demo: CountDemo(roi: roi))
        case .rebar:
            guard let made = SamplePhoto.rebar.make() else { return }
            let tap = made.bundle.centers[made.bundle.centers.count / 2]
            home.present(made.image, isSample: true, kind: .solid,
                         demo: CountDemo(tap: tap, memo: String(localized: "D13 · bundle A")))
        case .pipe:
            guard let made = SamplePhoto.pipe.make() else { return }
            let w = Double(made.bundle.image.width), h = Double(made.bundle.image.height)
            let roi = Rect(x: 0, y: h * 0.1, width: w * 0.93, height: h * 0.9)
            let tap = made.bundle.centers[made.bundle.centers.count / 2]
            home.present(made.image, isSample: true, kind: .hollow,
                         demo: CountDemo(roi: roi, tap: tap, memo: String(localized: "50A steel pipe")))
        }
    }
}
