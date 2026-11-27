import StoreKit
import SwiftUI
import TrueAngleCore

/// Live camera protractor. Degrees (°) readout and freeze frame are always free.
struct LiveCameraView: View {
    @Environment(StoreManager.self) private var store
    @Environment(ReviewPromptPolicy.self) private var reviewPolicy
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase

    @State private var camera = CameraSessionManager()
    @State private var measurement = AngleMeasurement.default
    @AppStorage(Preferences.unitKey) private var preferredUnit: AngleUnit = .degrees
    @AppStorage(Preferences.reflexKey) private var preferReflex = false

    private var unit: AngleUnit { PaywallPolicy.effectiveUnit(preferred: preferredUnit, isPro: store.isPro) }
    private var showReflex: Bool { preferReflex && store.isPro }

    var body: some View {
        GeometryReader { geo in
            let size = Size2D(width: geo.size.width, height: geo.size.height)
            let mapper = CoordinateMapper(imageSize: size, viewSize: size)
            ZStack {
                background(size: geo.size)
                ProtractorOverlayView(
                    measurement: $measurement,
                    mapper: mapper,
                    label: readout(imageSize: size),
                    showReflex: showReflex
                )
                VStack {
                    Spacer()
                    controls(imageSize: size)
                }
            }
        }
        .ignoresSafeArea(edges: .horizontal)
        .navigationTitle("Camera")
        .navigationBarTitleDisplayMode(.inline)
        .task { await camera.start() }
        .onDisappear { camera.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await camera.start() } } else if phase == .background { camera.stop() }
        }
    }

    @ViewBuilder
    private func background(size: CGSize) -> some View {
        if let frozen = camera.frozenImage {
            Image(uiImage: frozen)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
        } else {
            switch camera.state {
            case .denied, .unavailable:
                CameraUnavailableView(state: camera.state)
            case .idle, .requestingPermission, .running:
                CameraPreviewView(session: camera.session)
            }
        }
    }

    private func controls(imageSize: Size2D) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(showReflex ? "Reflex angle" : "Angle")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
                Text(readout(imageSize: imageSize))
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            Spacer()
            if camera.state == .running || camera.isFrozen {
                Button {
                    toggleFreeze()
                } label: {
                    Label(camera.isFrozen ? "Resume" : "Freeze",
                          systemImage: camera.isFrozen ? "play.fill" : "pause.fill")
                        .font(.headline)
                        .frame(minWidth: 110, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private func readout(imageSize: Size2D) -> String {
        guard let interior = measurement.interiorDegrees(imageSize: imageSize) else { return "—" }
        let degrees = showReflex ? AngleMath.reflexAngle(interior: interior) : interior
        return AngleMath.format(degrees: degrees, unit: unit)
    }

    private func toggleFreeze() {
        if camera.isFrozen {
            camera.unfreeze()
        } else {
            camera.freeze()
            // A frozen reading counts as a completed measurement for the review prompt.
            if reviewPolicy.recordMeasurementAndCheckEligibility() {
                requestReview()
            }
        }
    }
}
