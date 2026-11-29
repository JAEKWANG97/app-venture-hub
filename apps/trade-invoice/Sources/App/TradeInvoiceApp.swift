import SwiftUI
import InvoiceCore

@main
struct TradeInvoiceApp: App {
    @State private var store: StoreManager
    @State private var library: LibraryStore

    init() {
        // Debug-only: deterministic demo data for screenshot scenes (no-op otherwise).
        ScreenshotMode.prepare()
        let library = LibraryStore()
        ScreenshotMode.seed(library)
        _store = State(initialValue: StoreManager())
        _library = State(initialValue: library)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(library)
                .tint(Color.brand)
        }
    }
}

struct RootView: View {
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            DocumentListView()
                .tabItem { Label("Documents", systemImage: "doc.text") }
                .tag(0)
            ClientsView()
                .tabItem { Label("Clients", systemImage: "person.2") }
                .tag(1)
            SettingsView(autoOpenBackup: ScreenshotMode.scene == .backup)
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(2)
        }
        .onAppear {
            if ScreenshotMode.scene == .backup { tab = 2 }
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
    static let privacyURL = URL(string: "https://jaekwang97.github.io/app-venture-hub/quoteright/privacy/")!
    static let supportURL = URL(string: "https://jaekwang97.github.io/app-venture-hub/quoteright/support/")!
}

extension Color {
    /// Safety-orange brand colour (works on light and dark backgrounds).
    static let brand = Color(red: 0.93, green: 0.42, blue: 0.10)
    static let brandDark = Color(red: 0.13, green: 0.17, blue: 0.24)
}
