import CoreMotion
import Observation
import TrueAngleCore
import UIKit

/// CoreMotion-driven inclinometer engine.
///
/// - 60 Hz device-motion updates using the `.xArbitraryZVertical` reference frame
///   (no magnetometer / location needed → no extra permissions, fully offline).
/// - EMA low-pass filter (`alpha = 0.18`) on gravity-derived roll & pitch.
/// - Applies the user's zero-calibration offsets from `CalibrationStore`.
/// - Light haptic tick when the reading enters the 0° / 45° / 90° detents.
@MainActor
@Observable
final class MotionEngine {
    static let updateInterval: TimeInterval = 1.0 / 60.0
    static let filterAlpha: Double = LowPassFilter.defaultAlpha // 0.18

    /// Filtered, *uncalibrated* readings (degrees) — used when saving a new calibration.
    private(set) var rawRoll: Double = 0
    private(set) var rawPitch: Double = 0
    /// Filtered, calibrated readings (degrees) shown in the UI.
    private(set) var roll: Double = 0
    private(set) var pitch: Double = 0
    /// `true` when the device lies (mostly) flat → bubble-level UI.
    private(set) var isFlat = false
    private(set) var isRunning = false
    /// Latched "phone is level" state (enter ≤ 0.5°, leave > 0.8°) for the capture-time level HUD.
    private(set) var isLevelLatched = false

    /// Screenshot/demo mode: fixed values, no CoreMotion (Debug scenes only).
    private(set) var isDemo = false

    var isAvailable: Bool { isDemo || manager.isDeviceMotionAvailable }
    var hapticsEnabled = true
    /// When `false` the 0°/45°/90° detent ticks are skipped (the camera uses a level-only haptic).
    var detentHapticsEnabled = true

    /// Deviation from level (roll folded to the nearest 90° when upright, raw tilt when flat).
    var tilt: DeviceTilt { CaptureLevel.tilt(roll: roll, pitch: pitch, isFlat: isFlat) }

    /// The headline angle: side tilt when upright, largest axis tilt when flat.
    var primaryAngle: Double {
        isFlat ? (abs(roll) >= abs(pitch) ? roll : pitch) : roll
    }

    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private var rollFilter = LowPassFilter(alpha: MotionEngine.filterAlpha)
    @ObservationIgnored private var pitchFilter = LowPassFilter(alpha: MotionEngine.filterAlpha)
    @ObservationIgnored private var detents = DetentTracker()
    @ObservationIgnored private let haptic = UIImpactFeedbackGenerator(style: .light)
    @ObservationIgnored private weak var calibration: CalibrationStore?
    @ObservationIgnored private var lastFlatState: Bool?
    @ObservationIgnored private var levelLatch = LevelLatch()

    init(calibration: CalibrationStore? = nil) {
        self.calibration = calibration
    }

    func attach(calibration: CalibrationStore) {
        self.calibration = calibration
        recomputeCalibrated()
    }

    func start() {
        guard !isDemo, !isRunning, manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = Self.updateInterval
        haptic.prepare()
        isRunning = true
        manager.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            // Delivered on the main queue.
            MainActor.assumeIsolated {
                self.ingest(GravityVector(x: motion.gravity.x, y: motion.gravity.y, z: motion.gravity.z))
            }
        }
    }

    /// Replaces live sensor data with fixed values (used by `-screenshotScene`).
    func enableDemo(roll: Double, pitch: Double, flat: Bool) {
        isDemo = true
        rawRoll = roll
        rawPitch = pitch
        isFlat = flat
        recomputeCalibrated()
    }

    func stop() {
        guard isRunning else { return }
        manager.stopDeviceMotionUpdates()
        isRunning = false
    }

    /// Saves the current raw reading as zero (caller enforces the Pro gate).
    func calibrateToCurrent() {
        calibration?.calibrate(currentRoll: rawRoll, currentPitch: rawPitch)
        recomputeCalibrated()
        if hapticsEnabled { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    func resetCalibration() {
        calibration?.reset()
        recomputeCalibrated()
    }

    // MARK: - Processing

    private func ingest(_ gravity: GravityVector) {
        let flat = TiltMath.isFlat(gravity)
        if flat != lastFlatState {
            // Switching between upright/flat changes the meaning of roll/pitch: restart filters.
            rollFilter.reset()
            pitchFilter.reset()
            lastFlatState = flat
        }
        let measured = TiltMath.rollPitch(from: gravity)
        rawRoll = rollFilter.updateAngle(measured.roll)
        rawPitch = pitchFilter.updateAngle(measured.pitch)
        isFlat = flat
        recomputeCalibrated()

        if hapticsEnabled, detentHapticsEnabled, detents.update(primaryAngle) != nil {
            haptic.impactOccurred()
            haptic.prepare()
        }
    }

    private func recomputeCalibrated() {
        if let calibration {
            let applied = calibration.apply(roll: rawRoll, pitch: rawPitch)
            roll = applied.roll
            pitch = applied.pitch
        } else {
            roll = rawRoll
            pitch = rawPitch
        }
        levelLatch.update(deviation: tilt.total)
        isLevelLatched = levelLatch.isLevel
    }
}
