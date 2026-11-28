import SwiftUI
import TrueAngleCore

@main
struct AngleFinderApp: App {
    // Shared app-lifetime state, injected into the environment.
    @State private var store: StoreManager
    @State private var calibration: CalibrationStore
    @State private var quota: FreeQuotaStore
    @State private var reviewPolicy: ReviewPromptPolicy
    @State private var paywall = PaywallCoordinator()
    @State private var onboarding: OnboardingStore
    @State private var photoHandoff = CameraPhotoHandoff()

    init() {
        // Debug-only: reset persisted state for deterministic screenshot scenes (no-op otherwise).
        ScreenshotMode.prepare()
        _store = State(initialValue: StoreManager())
        _calibration = State(initialValue: CalibrationStore())
        _quota = State(initialValue: FreeQuotaStore())
        _reviewPolicy = State(initialValue: ReviewPromptPolicy(appVersion: AppInfo.version))
        _onboarding = State(initialValue: OnboardingStore())
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(store)
                .environment(calibration)
                .environment(quota)
                .environment(reviewPolicy)
                .environment(paywall)
                .environment(onboarding)
                .environment(photoHandoff)
                .tint(Color.accentColor)
        }
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
    static let feedbackEmail = "zerome.dev@gmail.com"
}

/// Presents the paywall **only** in context (never on launch).
@Observable
final class PaywallCoordinator {
    var presentedFeature: ProFeature?

    /// Returns `true` when the action may proceed; otherwise presents the paywall.
    @discardableResult
    func require(_ feature: ProFeature, isPro: Bool) -> Bool {
        guard let blocked = PaywallPolicy.gate(feature, isPro: isPro) else { return true }
        presentedFeature = blocked
        return false
    }
}

/// User display preferences (unit + reflex). Pro-only values fall back to degrees for free users.
enum Preferences {
    static let unitKey = "prefs.angleUnit"
    static let reflexKey = "prefs.showReflex"
    static let hapticsKey = "prefs.haptics"
}
