import AVFoundation
import CoreImage
import Observation
import UIKit

/// Owns the `AVCaptureSession` for the live protractor.
///
/// - Session configuration/start/stop run on a private serial queue (never the main thread).
/// - Freeze frame grabs the next video frame as a `UIImage` (no photo-library access needed).
/// - Exposes an explicit `State` so the UI can show a graceful fallback when the camera is
///   denied, restricted, or unavailable (e.g. the iOS Simulator).
@Observable
final class CameraSessionManager: NSObject {
    enum State: Equatable {
        case idle
        case requestingPermission
        case running
        case denied        // user denied or restricted → show "Open Settings"
        case unavailable   // no camera (Simulator) or configuration failed
    }

    private(set) var state: State = .idle
    private(set) var frozenImage: UIImage?
    var isFrozen: Bool { frozenImage != nil }

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let sessionQueue = DispatchQueue(label: "com.jaekwang.anglefinder.camera.session")
    @ObservationIgnored private let videoQueue = DispatchQueue(label: "com.jaekwang.anglefinder.camera.video")
    @ObservationIgnored private let videoOutput = AVCaptureVideoDataOutput()
    @ObservationIgnored private let ciContext = CIContext(options: [.cacheIntermediates: false])
    @ObservationIgnored private var isConfigured = false
    /// Accessed only on `videoQueue`.
    @ObservationIgnored private var wantsFrame = false
    @ObservationIgnored private var freezeCompletion: ((UIImage?) -> Void)?

    static var isRunningInSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    // MARK: - Lifecycle

    @MainActor
    func start() async {
        guard !Self.isRunningInSimulator else {
            state = .unavailable
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            state = .requestingPermission
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            guard granted else {
                state = .denied
                return
            }
        case .denied, .restricted:
            state = .denied
            return
        @unknown default:
            state = .denied
            return
        }

        let ok = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            sessionQueue.async { [self] in
                let configured = self.configureIfNeeded()
                if configured, !self.session.isRunning { self.session.startRunning() }
                continuation.resume(returning: configured)
            }
        }
        state = ok ? .running : .unavailable
    }

    func stop() {
        sessionQueue.async { [session] in
            if session.isRunning { session.stopRunning() }
        }
        Task { @MainActor in
            if self.state == .running { self.state = .idle }
        }
    }

    // MARK: - Freeze frame

    /// Captures the next live frame and freezes the preview on it.
    @MainActor
    func freeze() {
        guard state == .running else { return }
        videoQueue.async { [self] in
            self.freezeCompletion = { image in
                Task { @MainActor in self.frozenImage = image }
            }
            self.wantsFrame = true
        }
    }

    @MainActor
    func unfreeze() {
        frozenImage = nil
    }

    /// Lets the simulator / denied fallback still exercise "freeze" with a generated image.
    @MainActor
    func freeze(with image: UIImage) {
        frozenImage = image
    }

    // MARK: - Configuration (sessionQueue)

    private func configureIfNeeded() -> Bool {
        if isConfigured { return true }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high

        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device),
            session.canAddInput(input)
        else { return false }
        session.addInput(input)

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(videoOutput) else { return false }
        session.addOutput(videoOutput)

        if let connection = videoOutput.connection(with: .video) {
            // Portrait-only app: rotate buffers so frozen frames match the preview.
            if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
        }
        isConfigured = true
        return true
    }
}

extension CameraSessionManager: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard wantsFrame, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        wantsFrame = false
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        let image = ciContext.createCGImage(ciImage, from: ciImage.extent).map { UIImage(cgImage: $0) }
        let completion = freezeCompletion
        freezeCompletion = nil
        completion?(image)
    }
}
