import AVFoundation
import CoreVideo
import LightMeterCore
import SwiftUI

struct CameraView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = CameraModel()

    var body: some View {
        Form {
            Section("Relative comparison only") {
                Text("Cover the rear wide camera with one layer of plain white paper. Hold the phone level at leaf height. Keep the same lamp, camera, paper, and angle for both readings.")
                Text("Camera frames are processed on this device and are not saved or uploaded. This mode does not show lux, PPFD, or DLI.")
                    .foregroundStyle(.secondary)
            }
            Section("Camera") {
                switch model.state {
                case .idle:
                    Button("Continue to camera") { model.start() }
                case .requesting:
                    ProgressView("Starting camera")
                case .fallback(let reason):
                    Text(reason)
                    Button("Back to manual entry") { dismiss() }
                    Button("Try camera again") { model.start() }
                case .running(let estimate):
                    switch estimate {
                    case .waiting:
                        ProgressView("Waiting for stable light")
                    case .rejected:
                        Text("No reading. Check the paper, hold the phone steady, and avoid flickering or very bright or dark light.")
                    case .relative(let q), .calibrated(let q, _, _):
                        if let baseline = model.baseline,
                           let ratio = CameraMath.relativeRatio(q: q, baseline: baseline) {
                            LabeledContent("Relative to baseline") {
                                Text("\(ratio.formatted(.number.precision(.fractionLength(0...2))))×")
                            }
                            Text("This compares the camera response under the same setup. It is not an absolute light measurement.")
                                .foregroundStyle(.secondary)
                            Button("Clear baseline") { model.baseline = nil }
                        } else {
                            Button("Set baseline") { model.baseline = q }
                        }
                    }
                    Button("Stop camera") { model.stop() }
                }
            }
        }
        .navigationTitle("SproutGauge · Camera comparison")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.stop() }
        }
    }
}

@MainActor
private final class CameraModel: ObservableObject {
    enum State {
        case idle, requesting, fallback(String), running(CameraEstimate)
    }

    @Published private(set) var state = State.idle
    @Published var baseline: Double?
    private var worker: CameraWorker?
    private var generation = UUID()
    private var permissionTask: Task<Void, Never>?

    func start() {
        stop()
        let id = generation
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        let permission: CameraPermission = status == .authorized ? .authorized
            : status == .notDetermined ? .notDetermined : .denied
        switch CameraRoute.resolve(available: device != nil, permission: permission) {
        case .unavailable:
            state = .fallback("No supported rear camera is available. You can still enter lux manually.")
        case .manualOnly:
            state = .fallback("Camera access is off. Use manual entry, or allow camera access in Settings.")
        case .capture:
            if let device { begin(device: device, id: id) }
        case .explainAndRequest:
            guard let device else { return }
            state = .requesting
            permissionTask = Task { [weak self] in
                let allowed = await AVCaptureDevice.requestAccess(for: .video)
                guard !Task.isCancelled, let self, self.generation == id else { return }
                if allowed { self.begin(device: device, id: id) }
                else { self.state = .fallback("Camera access was not granted. Use manual entry instead.") }
            }
        }
    }

    func stop() {
        generation = UUID()
        permissionTask?.cancel()
        permissionTask = nil
        worker?.stop()
        worker = nil
        baseline = nil
        state = .idle
    }

    private func begin(device: AVCaptureDevice, id: UUID) {
        state = .requesting
        let capture = CameraWorker(device: device) { [weak self] update in
            Task { @MainActor in
                guard let self, self.generation == id else { return }
                switch update {
                case .estimate(let estimate): self.state = .running(estimate)
                case .unavailable:
                    self.stop()
                    self.state = .fallback("The camera could not continue. Use manual entry instead.")
                }
            }
        }
        worker = capture
        capture.start()
    }
}

private final class CameraWorker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Update: Sendable { case estimate(CameraEstimate), unavailable }

    private let queue = DispatchQueue(label: "com.jaekwang.plantlightmeter.camera")
    private let device: AVCaptureDevice
    private let session = AVCaptureSession()
    private let send: @Sendable (Update) -> Void
    private var observers: [NSObjectProtocol] = []
    private var output: AVCaptureVideoDataOutput?
    private var window: [ExposureSample] = []
    private var lastTime = -Double.infinity

    init(device: AVCaptureDevice, send: @escaping @Sendable (Update) -> Void) {
        self.device = device
        self.send = send
    }

    func start() {
        queue.async {
            guard self.configure() else { self.send(.unavailable); return }
            self.observers = [AVCaptureSession.runtimeErrorNotification, AVCaptureSession.wasInterruptedNotification].map { name in
                NotificationCenter.default.addObserver(forName: name, object: self.session, queue: nil) { [weak self] _ in
                    self?.send(.unavailable)
                }
            }
            self.session.startRunning()
            self.send(self.session.isRunning ? .estimate(.waiting) : .unavailable)
        }
    }

    func stop() {
        queue.async {
            self.output?.setSampleBufferDelegate(nil, queue: nil)
            if self.session.isRunning { self.session.stopRunning() }
            self.observers.forEach { NotificationCenter.default.removeObserver($0) }
            self.observers.removeAll()
            self.window.removeAll()
        }
    }

    private func configure() -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input),
              device.isExposureModeSupported(.continuousAutoExposure) else { return false }
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        session.addInput(input)

        let stream = AVCaptureVideoDataOutput()
        guard session.canAddOutput(stream) else { return false }
        session.addOutput(stream)
        let full = kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        let limited = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        guard let format = [full, limited].first(where: { stream.availableVideoPixelFormatTypes.contains($0) }) else {
            return false
        }
        stream.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: format]
        stream.alwaysDiscardsLateVideoFrames = true
        stream.setSampleBufferDelegate(self, queue: queue)
        output = stream
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if device.isFocusModeSupported(.locked) { device.focusMode = .locked }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = CGPoint(x: 0.5, y: 0.5)
            }
            device.exposureMode = .continuousAutoExposure
            return true
        } catch {
            return false
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let time = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
        guard time.isFinite else { return }
        if time < lastTime {
            window.removeAll()
            lastTime = -Double.infinity
        }
        guard time - lastTime >= 0.09 else { return }
        lastTime = time
        guard let frame = CMSampleBufferGetImageBuffer(buffer), let quality = Self.luma(frame) else {
            window.removeAll()
            send(.estimate(.rejected))
            return
        }
        let format = device.activeFormat
        let iso = Double(device.iso)
        let duration = device.exposureDuration.seconds
        let minISO = Double(format.minISO)
        let maxISO = Double(format.maxISO)
        let minTime = format.minExposureDuration.seconds
        let maxTime = format.maxExposureDuration.seconds
        // Reaching either joint boundary suggests autoexposure cannot follow the signal.
        let darkLimit = iso >= 0.98 * maxISO && duration >= 0.98 * maxTime
        let brightLimit = iso <= 1.02 * minISO && duration <= 1.02 * minTime
        let inRange = (iso >= minISO && iso <= maxISO && duration >= minTime && duration <= maxTime)
            && !darkLimit && !brightLimit
        window.removeAll { time - $0.time > 1.25 }
        window.append(ExposureSample(
            time: time, iso: iso, duration: duration, aperture: Double(device.lensAperture),
            exposureOffset: Double(device.exposureTargetOffset), meanLuma: quality.mean,
            darkFraction: quality.dark, clippedFraction: quality.clipped, withinHardwareRange: inRange
        ))
        // No hardware profile is shipped. Nothing from the camera feeds absolute outputs.
        send(.estimate(CameraMath.estimate(samples: window, setupID: device.uniqueID)))
    }

    // Subsample only the luminance plane; the frame does not leave this callback.
    private static func luma(_ frame: CVPixelBuffer) -> (mean: Double, dark: Double, clipped: Double)? {
        guard CVPixelBufferGetPlaneCount(frame) > 0,
              CVPixelBufferLockBaseAddress(frame, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(frame, 0) else { return nil }
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidthOfPlane(frame, 0)
        let height = CVPixelBufferGetHeightOfPlane(frame, 0)
        let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(frame, 0)
        guard width > 0, height > 0, rowBytes >= width else { return nil }
        let full = CVPixelBufferGetPixelFormatType(frame) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        let offset = full ? 0.0 : 16.0
        let range = full ? 255.0 : 219.0
        var sum = 0.0, count = 0.0, dark = 0.0, clipped = 0.0
        for y in stride(from: height / 4, to: 3 * height / 4 + 1, by: max(1, height / 32)) {
            for x in stride(from: width / 4, to: 3 * width / 4 + 1, by: max(1, width / 32)) {
                let value = min(1, max(0, (Double(bytes[y * rowBytes + x]) - offset) / range))
                count += 1
                sum += value
                if value <= 0.02 { dark += 1 }
                if value >= 0.98 { clipped += 1 }
            }
        }
        return count > 0 ? (sum / count, dark / count, clipped / count) : nil
    }
}
