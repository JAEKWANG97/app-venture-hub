import Foundation
import TrueAngleCore

/// Deterministic demo scenes for App Store screenshots (Simulator, **Debug builds only**).
///
/// Launch with `-screenshotScene <name>`; see `scripts/capture_screenshots.sh`.
/// Live camera and CoreMotion are replaced by the built-in sample photo and fixed tilt values.
/// In Release builds `scene` is always `nil`, so none of this can be triggered.
enum ScreenshotScene: String {
    case onboarding
    case camera    // live camera HUD (sample background + fixed tilt; Simulator-friendly)
    case photo
    case level     // upright side-tilt gauge
    case bubble    // flat bubble vial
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

    /// Fixed motion values shown instead of live CoreMotion data.
    static func demoMotion(for scene: ScreenshotScene) -> (roll: Double, pitch: Double, flat: Bool)? {
        switch scene {
        case .camera: return (roll: 6.0, pitch: 1.2, flat: false)
        case .level: return (roll: 12.4, pitch: 0, flat: false)
        case .bubble: return (roll: 2.1, pitch: -3.4, flat: true)
        default: return nil
        }
    }

    /// Fake "tilt at capture" (°) shown as the badge on the sample photo in the `photo` scene.
    static var demoPhotoTiltDeviation: Double? {
        scene == .photo ? 1.2 : nil
    }

    /// Camera-tab screenshot: sample photo as the "viewfinder" and a live centered level HUD.
    static var isCameraHUDDemo: Bool { scene == .camera }

    /// Resets persisted state so every capture starts from the same first-run state.
    /// Must run before the stores are created.
    static func prepare() {
        guard let scene else { return }
        let defaults = UserDefaults.standard
        [
            OnboardingStore.completedVersionKey,
            FreeQuotaStore.usedCountKey,
            ReviewPromptPolicy.Keys.completedMeasurements,
            ReviewPromptPolicy.Keys.lastPromptedVersion,
            "store.cachedIsPro",
            Preferences.unitKey,
            Preferences.reflexKey,
        ].forEach { defaults.removeObject(forKey: $0) }
        CalibrationStore(defaults: defaults).reset()
        if scene != .onboarding {
            defaults.set(OnboardingStore.currentVersion, forKey: OnboardingStore.completedVersionKey)
        }
    }

    static var initialTab: RootTabView.Tab {
        switch scene {
        case .camera: return .camera
        case .photo, .paywall: return .photo
        case .level, .bubble: return .level
        default: return .camera
        }
    }
}
