import SwiftUI
import TrueAngleCore

/// Real-time inclinometer: side-tilt gauge when upright, bubble level when flat.
/// Degrees, haptics and Reset are free; saving a Zero Calibration is Pro.
struct InclinometerView: View {
    @Environment(StoreManager.self) private var store
    @Environment(CalibrationStore.self) private var calibration
    @Environment(PaywallCoordinator.self) private var paywall
    @Environment(\.scenePhase) private var scenePhase

    @State private var engine = MotionEngine()
    @AppStorage(Preferences.unitKey) private var preferredUnit: AngleUnit = .degrees
    @AppStorage(Preferences.hapticsKey) private var hapticsEnabled = true

    private var unit: AngleUnit { PaywallPolicy.effectiveUnit(preferred: preferredUnit, isPro: store.isPro) }

    var body: some View {
        VStack(spacing: 20) {
            if !engine.isAvailable {
                ContentUnavailableView(
                    "Motion sensors unavailable",
                    systemImage: "gyroscope",
                    description: Text("Run TrueAngle on an iPhone to use the level. The Simulator has no motion sensors.")
                )
            } else {
                header
                Group {
                    if engine.isFlat {
                        BubbleLevelView(roll: engine.roll, pitch: engine.pitch)
                    } else {
                        SideTiltView(angle: engine.roll)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.25), value: engine.isFlat)
                readout
                calibrationButtons
            }
        }
        .padding()
        .navigationTitle("Level")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            engine.attach(calibration: calibration)
            engine.hapticsEnabled = hapticsEnabled
            if let scene = ScreenshotMode.scene, let demo = ScreenshotMode.demoMotion(for: scene) {
                engine.enableDemo(roll: demo.roll, pitch: demo.pitch, flat: demo.flat)
            } else {
                engine.start()
            }
        }
        .onDisappear { engine.stop() }
        .onChange(of: hapticsEnabled) { _, value in engine.hapticsEnabled = value }
        .onChange(of: scenePhase) { _, phase in
            phase == .active ? engine.start() : engine.stop()
        }
    }

    private var header: some View {
        HStack {
            Label(engine.isFlat ? "Bubble level" : "Side tilt",
                  systemImage: engine.isFlat ? "circle.circle" : "iphone.gen3.radiowaves.left.and.right")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if calibration.isCalibrated {
                Label("Calibrated", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.18), in: Capsule())
                    .foregroundStyle(.green)
            }
        }
    }

    private var readout: some View {
        VStack(spacing: 4) {
            Text(AngleMath.format(degrees: engine.primaryAngle, unit: unit))
                .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
                .foregroundStyle(abs(engine.primaryAngle) < 0.25 ? Color.green : Color.primary)
            if engine.isFlat {
                Text("X \(AngleMath.format(degrees: engine.roll, unit: unit))   Y \(AngleMath.format(degrees: engine.pitch, unit: unit))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var calibrationButtons: some View {
        HStack(spacing: 12) {
            Button {
                guard paywall.require(.zeroCalibration, isPro: store.isPro) else { return }
                engine.calibrateToCurrent()
            } label: {
                Label(store.isPro ? "Zero Calibration" : "Zero Calibration (Pro)", systemImage: "scope")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)

            Button(role: .destructive) {
                engine.resetCalibration()
            } label: {
                Label("Reset", systemImage: "arrow.counterclockwise")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(!calibration.isCalibrated)
        }
    }
}

/// Upright mode: a horizon bar that stays level while the phone tilts.
private struct SideTiltView: View {
    let angle: Double

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                Circle()
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 2)
                ForEach([0.0, 45, 90, 135, 180, 225, 270, 315], id: \.self) { tick in
                    Capsule()
                        .fill(Color.secondary.opacity(0.6))
                        .frame(width: 3, height: tick.truncatingRemainder(dividingBy: 90) == 0 ? 18 : 10)
                        .offset(y: -side / 2 + 12)
                        .rotationEffect(.degrees(tick))
                }
                Capsule()
                    .fill(abs(angle) < 0.25 ? Color.green : Color.accentColor)
                    .frame(width: side * 0.9, height: 6)
                    .rotationEffect(.degrees(-angle))
                Circle()
                    .fill(Color.primary)
                    .frame(width: 10, height: 10)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// Flat mode: a classic bubble vial.
private struct BubbleLevelView: View {
    let roll: Double
    let pitch: Double

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let offset = TiltMath.bubbleOffset(roll: roll, pitch: pitch)
            let level = abs(roll) < 0.25 && abs(pitch) < 0.25
            ZStack {
                Circle().fill(Color.secondary.opacity(0.08))
                Circle().stroke(Color.secondary.opacity(0.35), lineWidth: 2)
                Circle().stroke(Color.secondary.opacity(0.35), lineWidth: 1).frame(width: side * 0.22)
                Path { p in
                    p.move(to: CGPoint(x: side / 2, y: 0)); p.addLine(to: CGPoint(x: side / 2, y: side))
                    p.move(to: CGPoint(x: 0, y: side / 2)); p.addLine(to: CGPoint(x: side, y: side / 2))
                }
                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                Circle()
                    .fill(level ? Color.green : Color.accentColor)
                    .frame(width: side * 0.18)
                    .offset(x: offset.x * side * 0.4, y: offset.y * side * 0.4)
                    .shadow(radius: 3)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
