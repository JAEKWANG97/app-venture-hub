import StoreKit
import SwiftUI
import TrueAngleCore

/// Live camera protractor. Degrees (°) readout and freeze frame are always free.
struct LiveCameraView: View {
    @Environment(StoreManager.self) private var store
    @Environment(ReviewPromptPolicy.self) private var reviewPolicy
    @Environment(\.requestReview) private var requestReview
    @Environment(CalibrationStore.self) private var calibration
    @Environment(CameraPhotoHandoff.self) private var photoHandoff
    @Environment(\.scenePhase) private var scenePhase

    @State private var camera = CameraSessionManager()
    @State private var motion = MotionEngine()
    /// Deviation from level (°) at the moment the frame was frozen.
    @State private var frozenTiltDeviation: Double?
    @AppStorage(Preferences.hapticsKey) private var hapticsEnabled = true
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
                VStack(spacing: 0) {
                    levelLayer
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    controls(imageSize: size)
                }
            }
        }
        .ignoresSafeArea(edges: .horizontal)
        .navigationTitle("Camera")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if !ScreenshotMode.isCameraHUDDemo { await camera.start() }
        }
        .onAppear {
            motion.attach(calibration: calibration)
            motion.hapticsEnabled = false          // no detent ticks here; level tick is below
            motion.detentHapticsEnabled = false
            if let scene = ScreenshotMode.scene, let demo = ScreenshotMode.demoMotion(for: scene) {
                motion.enableDemo(roll: demo.roll, pitch: demo.pitch, flat: demo.flat)
            } else {
                motion.start()
            }
        }
        .onDisappear {
            camera.stop()
            motion.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            if ScreenshotMode.isCameraHUDDemo { return }
            if phase == .active {
                Task { await camera.start() }
                motion.start()
            } else if phase == .background {
                camera.stop()
                motion.stop()
            }
        }
        .sensoryFeedback(trigger: motion.isLevelLatched) { _, isLevel in
            // One light tick when the phone settles level (never while frozen or when haptics are off).
            (isLevel && hapticsEnabled && !camera.isFrozen) ? .impact(weight: .light) : nil
        }
    }

    /// Live HUD is centered in the viewfinder (the area above the control bar).
    /// Once frozen, a faint reticle stays put and the capture-time tilt badge sits at the top.
    @ViewBuilder
    private var levelLayer: some View {
        ZStack {
            if camera.isFrozen {
                CenterCrosshair(color: .white.opacity(0.35), armLength: 48, gap: 8, lineWidth: 1)
                VStack {
                    if let deviation = frozenTiltDeviation {
                        TiltBadge(deviation: deviation)
                            .padding(.top, 12)
                            .padding(.horizontal, 12)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else if showsLiveHUD {
                CaptureLevelHUD(tilt: motion.tilt, isLevel: motion.isLevelLatched)
            }
        }
        .allowsHitTesting(false)
    }

    private var showsLiveHUD: Bool {
        !camera.isFrozen && motion.isAvailable && (camera.state == .running || ScreenshotMode.isCameraHUDDemo)
    }

    @ViewBuilder
    private func background(size: CGSize) -> some View {
        if let frozen = camera.frozenImage {
            Image(uiImage: frozen)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
        } else if ScreenshotMode.isCameraHUDDemo {
            Image(uiImage: SamplePhotoGenerator.make())
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height)
                .clipped()
                .accessibilityLabel(Text("Sample photo"))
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
        VStack(spacing: 10) {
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
            if let frozen = camera.frozenImage {
                Button {
                    photoHandoff.deliverToPhoto(image: frozen, tiltDeviation: frozenTiltDeviation)
                } label: {
                    Label("Measure in Photo", systemImage: "photo.on.rectangle.angled")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(.white.opacity(0.35))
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
            frozenTiltDeviation = nil
        } else {
            // Record how level the phone was at the moment of capture.
            frozenTiltDeviation = motion.isAvailable ? motion.tilt.total : nil
            camera.freeze()
            // A frozen reading counts as a completed measurement for the review prompt.
            if reviewPolicy.recordMeasurementAndCheckEligibility() {
                requestReview()
            }
        }
    }
}
