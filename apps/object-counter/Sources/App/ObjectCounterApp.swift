import SwiftUI
import CounterCore

@main
struct ObjectCounterApp: App {
    @State private var store: StoreManager
    @State private var quota: QuotaModel
    @State private var session: SessionStore

    init() {
        // Debug-only: reset persisted state for deterministic screenshot scenes (no-op otherwise).
        ScreenshotMode.prepare()
        let session = SessionStore()
        ScreenshotMode.seed(session)
        _store = State(initialValue: StoreManager())
        _quota = State(initialValue: QuotaModel())
        _session = State(initialValue: session)
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(store)
                .environment(quota)
                .environment(session)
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
    static let supportEmail = "zerome.dev@gmail.com"
    static let privacyURL = URL(string: "https://jaekwang97.github.io/app-venture-hub/bundlecounter/privacy/")!
    static let supportURL = URL(string: "https://jaekwang97.github.io/app-venture-hub/bundlecounter/support/")!
}

/// Observable wrapper around the Linux-testable `CountQuota`.
@MainActor
@Observable
final class QuotaModel {
    @ObservationIgnored private let quota: CountQuota
    private(set) var remaining: Int

    var limit: Int { quota.limit }

    init(defaults: UserDefaults = .standard) {
        let q = CountQuota(defaults: defaults)
        quota = q
        remaining = q.remaining
    }

    func canSave(isPro: Bool, isSample: Bool) -> Bool {
        quota.canSaveCount(isPro: isPro, isSample: isSample)
    }

    @discardableResult
    func record(isPro: Bool, isSample: Bool) -> Bool {
        let ok = quota.recordSavedCount(isPro: isPro, isSample: isSample)
        remaining = quota.remaining
        return ok
    }
}
