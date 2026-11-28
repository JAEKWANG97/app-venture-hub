import PhotosUI
import StoreKit
import SwiftUI
import TrueAngleCore

/// 3-point angle measurement on a gallery photo, a camera-captured still, or the built-in sample.
///
/// Free: 3 gallery photos (sample photo and in-app camera stills never count), degrees readout.
/// Pro: unlimited photos, rad / % slope units, reflex angle, high-res export.
/// Camera-captured stills (Camera-tab freeze or another in-app shutter) carry their
/// capture-time tilt onto this tab; library imports never show a tilt badge.
struct PhotoMeasureView: View {
    @Environment(StoreManager.self) private var store
    @Environment(FreeQuotaStore.self) private var quota
    @Environment(ReviewPromptPolicy.self) private var reviewPolicy
    @Environment(PaywallCoordinator.self) private var paywall
    @Environment(\.requestReview) private var requestReview
    @Environment(CameraPhotoHandoff.self) private var photoHandoff

    @State private var image: UIImage?
    @State private var origin: PhotoOrigin = .library
    @State private var measurement = AngleMeasurement.default
    @State private var mapper = CoordinateMapper(imageSize: .zero, viewSize: .zero)
    @State private var pickerItem: PhotosPickerItem?
    @State private var isLoading = false
    @State private var completedThisPhoto = false
    /// Deviation from level (°) recorded when the photo was captured; `nil` for library photos.
    @State private var captureTiltDeviation: Double?

    // Gestures
    @State private var zoomAtGestureStart: Double?
    @State private var lastPanTranslation: CGSize = .zero
    @State private var activeHandle: AngleHandle?
    @State private var fingerPoint: CGPoint = .zero

    // Feedback
    @State private var alertMessage: String?

    @AppStorage(Preferences.unitKey) private var preferredUnit: AngleUnit = .degrees
    @AppStorage(Preferences.reflexKey) private var preferReflex = false

    private var unit: AngleUnit { PaywallPolicy.effectiveUnit(preferred: preferredUnit, isPro: store.isPro) }
    private var showReflex: Bool { preferReflex && store.isPro }
    private var isSample: Bool { if case .sample = origin { return true }; return false }

    var body: some View {
        VStack(spacing: 0) {
            if let image {
                canvas(image)
                measurementBar(image)
            } else {
                emptyState
            }
        }
        .navigationTitle("Photo")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { consumeHandoffOrDemo() }
        .onChange(of: photoHandoff.sequence) { _, _ in consumeHandoffOrDemo() }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                if image != nil { pickButton(compact: true) }
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
        .alert(
            Text("TrueAngle"),
            isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    // MARK: - Empty state

    private var emptyState: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "angle")
                .font(.system(size: 56, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text("Measure any angle in a photo")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Pick a photo, then drag the three handles onto the corner you want to measure. A magnifier appears while you drag.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            pickButton(compact: false)
            Button {
                loadSample()
            } label: {
                Label("Try the Sample Photo", systemImage: "wand.and.stars")
                    .frame(maxWidth: 280, minHeight: 44)
            }
            .buttonStyle(.bordered)
            quotaBadge
            if isLoading { ProgressView() }
            Spacer()
        }
        .padding()
    }

    @ViewBuilder
    private func pickButton(compact: Bool) -> some View {
        let label = Label(compact ? "New Photo" : "Choose Photo", systemImage: "photo.badge.plus")
        if quota.canMeasurePhoto(isPro: store.isPro) {
            PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                if compact { label } else { label.frame(maxWidth: 280, minHeight: 44) }
            }
            .modifier(ProminentIf(enabled: !compact))
        } else {
            // 4th+ photo → contextual paywall (never on launch).
            Button {
                paywall.require(.unlimitedPhotoMeasurements, isPro: store.isPro)
            } label: {
                if compact { label } else { label.frame(maxWidth: 280, minHeight: 44) }
            }
            .modifier(ProminentIf(enabled: !compact))
        }
    }

    @ViewBuilder
    private var quotaBadge: some View {
        if store.isPro {
            Label("Pro · Unlimited photos", systemImage: "infinity")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.green)
        } else {
            Label("\(quota.remainingFreeCount) of \(quota.limit) free photo measurements left",
                  systemImage: "photo.stack")
                .font(.caption.weight(.semibold))
                .foregroundStyle(quota.remainingFreeCount > 0 ? Color.secondary : Color.orange)
        }
    }

    // MARK: - Canvas

    private func canvas(_ image: UIImage) -> some View {
        GeometryReader { geo in
            let rect = mapper.displayedRect
            ZStack {
                Color.black
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: rect.size.width, height: rect.size.height)
                    .position(x: rect.midX, y: rect.midY)
                    .accessibilityLabel(Text(isSample ? "Sample photo" : "Selected photo"))

                CenterCrosshair(color: .white.opacity(0.32), armLength: 44, gap: 8, lineWidth: 1)
                    .position(x: rect.midX, y: rect.midY)
                    .allowsHitTesting(false)

                ProtractorOverlayView(
                    measurement: $measurement,
                    mapper: mapper,
                    label: readout,
                    showReflex: showReflex,
                    onDragChanged: { handle, point in
                        activeHandle = handle
                        fingerPoint = point
                    },
                    onDragEnded: { _ in
                        activeHandle = nil
                        markCompleted()
                    }
                )

                if let handle = activeHandle {
                    MagnifierLoupeView(
                        image: image,
                        normalizedPoint: point(for: handle),
                        displayedSize: CGSize(width: rect.size.width, height: rect.size.height)
                    )
                    .position(MagnifierLoupeView.center(for: fingerPoint, in: geo.size))
                    .transition(.opacity)
                }

                if let deviation = captureTiltDeviation {
                    TiltBadge(deviation: deviation)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(10)
                        .allowsHitTesting(false)
                }

                if mapper.zoom > 1.01 {
                    Text(verbatim: String(format: "%.1fx", mapper.zoom))
                        .font(.caption.monospacedDigit().weight(.bold))
                        .padding(6)
                        .background(.ultraThinMaterial, in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .clipped()
            .gesture(zoomGesture.simultaneously(with: panGesture))
            .onTapGesture(count: 2) { withAnimation(.snappy) { mapper.reset() } }
            .onAppear { mapper.viewSize = Size2D(width: geo.size.width, height: geo.size.height) }
            .onChange(of: geo.size) { _, size in mapper.viewSize = Size2D(width: size.width, height: size.height) }
        }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomAtGestureStart ?? mapper.zoom
                if zoomAtGestureStart == nil { zoomAtGestureStart = start }
                mapper.setZoom(start * value.magnification, anchor: Point2D(x: value.startLocation.x, y: value.startLocation.y))
            }
            .onEnded { _ in zoomAtGestureStart = nil }
    }

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard activeHandle == nil, mapper.zoom > 1.0 else { return }
                let delta = Vector2D(dx: value.translation.width - lastPanTranslation.width,
                                     dy: value.translation.height - lastPanTranslation.height)
                lastPanTranslation = value.translation
                mapper.pan(by: delta)
            }
            .onEnded { _ in lastPanTranslation = .zero }
    }

    // MARK: - Measurement bar

    private func measurementBar(_ image: UIImage) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(showReflex ? "Reflex angle" : "Angle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(readout)
                        .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                }
                Spacer()
                unitMenu
                Button {
                    toggleReflex()
                } label: {
                    Image(systemName: showReflex ? "circle.lefthalf.filled" : "circle.lefthalf.striped.horizontal")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("Reflex angle (360° − θ)"))
            }
            HStack(spacing: 12) {
                quotaBadge
                Spacer()
                exportButtons(image)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private var unitMenu: some View {
        Menu {
            ForEach(AngleUnit.allCases) { option in
                Button {
                    selectUnit(option)
                } label: {
                    if option == unit {
                        Label(unitName(option), systemImage: "checkmark")
                    } else if option.requiresPro && !store.isPro {
                        Label(unitName(option), systemImage: "lock.fill")
                    } else {
                        Text(unitName(option))
                    }
                }
            }
        } label: {
            Text(unit.symbol)
                .font(.headline)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(Text("Angle unit"))
    }

    @ViewBuilder
    private func exportButtons(_ image: UIImage) -> some View {
        if store.isPro {
            ShareLink(
                item: AnnotatedAngleImage(image: image, measurement: measurement, label: readout, showReflex: showReflex),
                preview: SharePreview(Text("TrueAngle measurement"), image: Image(uiImage: image))
            ) {
                Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Share"))
            Button {
                Task { await saveToPhotos(image) }
            } label: {
                Image(systemName: "square.and.arrow.down").frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Save to Photos"))
        } else {
            Button {
                paywall.require(.export, isPro: store.isPro)
            } label: {
                Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Share"))
            Button {
                paywall.require(.export, isPro: store.isPro)
            } label: {
                Image(systemName: "square.and.arrow.down").frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text("Save to Photos"))
        }
    }

    // MARK: - Actions

    private var readout: String {
        guard let image else { return "—" }
        let size = Size2D(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard let interior = measurement.interiorDegrees(imageSize: size) else { return "—" }
        let degrees = showReflex ? AngleMath.reflexAngle(interior: interior) : interior
        return AngleMath.format(degrees: degrees, unit: unit)
    }

    private func point(for handle: AngleHandle) -> Point2D {
        switch handle {
        case .vertex: return measurement.vertex
        case .armA: return measurement.armA
        case .armB: return measurement.armB
        }
    }

    private func unitName(_ unit: AngleUnit) -> LocalizedStringKey {
        switch unit {
        case .degrees: return "Degrees (°)"
        case .radians: return "Radians (rad)"
        case .slopePercent: return "Slope (%)"
        }
    }

    private func selectUnit(_ option: AngleUnit) {
        if let feature = ProFeature.required(for: option), !paywall.require(feature, isPro: store.isPro) { return }
        preferredUnit = option
    }

    private func toggleReflex() {
        guard paywall.require(.reflexAngle, isPro: store.isPro) else { return }
        preferReflex.toggle()
    }

    private func load(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        guard quota.canMeasurePhoto(isPro: store.isPro) else {
            paywall.require(.unlimitedPhotoMeasurements, isPro: store.isPro)
            return
        }
        isLoading = true
        defer { isLoading = false }
        do {
            guard
                let data = try await item.loadTransferable(type: Data.self),
                let decoded = await Task.detached(priority: .userInitiated, operation: { ImageDownsampler.downsample(data: data) }).value
            else {
                alertMessage = String(localized: "This photo couldn't be opened. Please try another one.")
                return
            }
            quota.recordPhotoMeasurement(isPro: store.isPro)
            show(decoded, origin: .library, measurement: .default)
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func consumeHandoffOrDemo() {
        if let payload = photoHandoff.consume() {
            // In-app camera stills never consume the gallery-photo quota.
            show(payload.image, origin: .camera(tiltDeviation: payload.tiltDeviation), measurement: .default)
            return
        }
        if ScreenshotMode.scene == .photo, image == nil { loadSample() }
    }

    private func loadSample() {
        // The sample photo never consumes free quota (lets App Review test without Photos access).
        show(SamplePhotoGenerator.make(), origin: .sample, measurement: SamplePhotoGenerator.suggestedMeasurement)
    }

    private func show(_ newImage: UIImage, origin newOrigin: PhotoOrigin, measurement newMeasurement: AngleMeasurement) {
        image = newImage
        origin = newOrigin
        captureTiltDeviation = newOrigin.badgeDeviation(sampleDemoOverride: ScreenshotMode.demoPhotoTiltDeviation)
        measurement = newMeasurement
        completedThisPhoto = false
        mapper = CoordinateMapper(
            imageSize: Size2D(width: newImage.size.width * newImage.scale, height: newImage.size.height * newImage.scale),
            viewSize: mapper.viewSize
        )
    }

    private func markCompleted() {
        guard !completedThisPhoto else { return }
        completedThisPhoto = true
        if reviewPolicy.recordMeasurementAndCheckEligibility() {
            requestReview()
        }
    }

    private func saveToPhotos(_ image: UIImage) async {
        guard paywall.require(.export, isPro: store.isPro) else { return }
        let rendered = AngleImageRenderer.render(image: image, measurement: measurement, label: readout, showReflex: showReflex)
        do {
            try await PhotoLibrarySaver.save(rendered)
            alertMessage = String(localized: "Saved to Photos.")
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

private struct ProminentIf: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content.buttonStyle(.borderedProminent)
        } else {
            content
        }
    }
}
