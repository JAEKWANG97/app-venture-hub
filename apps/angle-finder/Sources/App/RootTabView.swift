import SwiftUI
import TrueAngleCore

struct RootTabView: View {
    enum Tab: Hashable { case camera, photo, level }

    @Environment(PaywallCoordinator.self) private var paywall
    @Environment(OnboardingStore.self) private var onboarding
    @Environment(CameraPhotoHandoff.self) private var photoHandoff
    @State private var selection: Tab = ScreenshotMode.initialTab
    @State private var showSettings = false

    var body: some View {
        @Bindable var paywall = paywall
        TabView(selection: $selection) {
            tabRoot { LiveCameraView() }
                .tabItem { Label("Camera", systemImage: "camera.viewfinder") }
                .tag(Tab.camera)
            tabRoot { PhotoMeasureView() }
                .tabItem { Label("Photo", systemImage: "photo.on.rectangle.angled") }
                .tag(Tab.photo)
            tabRoot { InclinometerView() }
                .tabItem { Label("Level", systemImage: "level") }
                .tag(Tab.level)
        }
        .fullScreenCover(isPresented: showOnboarding) {
            OnboardingView { onboarding.complete() }
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }
        .sheet(item: $paywall.presentedFeature) { feature in
            ProPaywallSheet(trigger: feature)
        }
        .onChange(of: photoHandoff.shouldSelectPhotoTab) { _, go in
            if go {
                selection = .photo
                photoHandoff.shouldSelectPhotoTab = false
            }
        }
        .task {
            if ScreenshotMode.scene == .paywall {
                try? await Task.sleep(for: .milliseconds(800))
                paywall.presentedFeature = .unlimitedPhotoMeasurements
            }
        }
    }

    private var showOnboarding: Binding<Bool> {
        Binding(get: { !onboarding.hasCompleted }, set: { _ in })
    }

    private func tabRoot<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel(Text("Settings"))
                    }
                }
        }
    }
}
