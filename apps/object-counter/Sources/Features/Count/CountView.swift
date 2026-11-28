import SwiftUI
import CounterCore

/// Count one photo: choose the area → tap one item → review numbered dots → add to the session total.
struct CountView: View {
    let input: CountInput

    @Environment(\.dismiss) private var dismiss
    @Environment(StoreManager.self) private var store
    @Environment(QuotaModel.self) private var quota
    @Environment(SessionStore.self) private var session

    @State private var model: CountModel
    @State private var zoom: CGFloat = 1
    @State private var zoomAtGestureStart: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var panAtGestureStart: CGSize = .zero
    @State private var dragStart: Point?
    @State private var paywallFeature: ProFeature?
    @State private var shareItems: ShareItems?
    @FocusState private var memoFocused: Bool

    init(input: CountInput) {
        self.input = input
        _model = State(initialValue: CountModel(input: input))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                photoArea
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black)
                    .clipped()
                controlPanel
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if model.phase == .review {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            shareItems = ShareItems(items: [model.annotatedImage()])
                        } label: {
                            Label("Share Image", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .sheet(item: $paywallFeature) { feature in
                PaywallView(feature: feature)
            }
            .sheet(item: $shareItems) { items in
                ShareSheet(items: items.items)
            }
            .task { await runDemoIfNeeded() }
        }
    }

    private var title: LocalizedStringKey {
        switch model.phase {
        case .area: return "Counting Area"
        case .sample: return "Tap One Item"
        case .review: return "Review Count"
        }
    }

    // MARK: Photo + overlay

    private var photoArea: some View {
        GeometryReader { geo in
            let fit = min(geo.size.width / model.imageSize.width, geo.size.height / model.imageSize.height)
            let shown = CGSize(width: model.imageSize.width * fit, height: model.imageSize.height * fit)
            ZStack {
                Image(uiImage: model.image)
                    .resizable()
                    .interpolation(.medium)
                    .frame(width: shown.width, height: shown.height)
                CountOverlay(model: model, scale: fit, zoom: zoom)
                    .frame(width: shown.width, height: shown.height)
                    .allowsHitTesting(false)
                if model.isDetecting {
                    ProgressView("Counting…")
                        .padding(14)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .frame(width: shown.width, height: shown.height)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                handleTap(Point(x: location.x / fit, y: location.y / fit))
            }
            .gesture(areaDrag(fit: fit), including: model.phase == .area ? .all : .subviews)
            .scaleEffect(zoom)
            .offset(pan)
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .simultaneousGesture(magnify)
            .gesture(panDrag, including: model.phase == .area || zoom <= 1.01 ? .subviews : .all)
        }
    }

    private func areaDrag(fit: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .local)
            .onChanged { value in
                let start = dragStart ?? Point(x: value.startLocation.x / fit, y: value.startLocation.y / fit)
                dragStart = start
                model.setArea(from: start, to: Point(x: value.location.x / fit, y: value.location.y / fit))
            }
            .onEnded { _ in dragStart = nil }
    }

    private var magnify: some Gesture {
        MagnifyGesture()
            .onChanged { value in zoom = min(6, max(1, zoomAtGestureStart * value.magnification)) }
            .onEnded { _ in
                zoomAtGestureStart = zoom
                if zoom <= 1.01 { withAnimation { pan = .zero; panAtGestureStart = .zero } }
            }
    }

    private var panDrag: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                pan = CGSize(width: panAtGestureStart.width + value.translation.width,
                             height: panAtGestureStart.height + value.translation.height)
            }
            .onEnded { _ in panAtGestureStart = pan }
    }

    private func handleTap(_ p: Point) {
        switch model.phase {
        case .area:
            break
        case .sample:
            Task { await model.detect(at: p) }
        case .review:
            model.tapInReview(at: p)
        }
    }

    // MARK: Controls

    @ViewBuilder
    private var controlPanel: some View {
        VStack(spacing: 12) {
            if let message = model.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            switch model.phase {
            case .area: areaControls
            case .sample: sampleControls
            case .review: reviewControls
            }
        }
        .padding(16)
        .background(.bar)
    }

    private var kindPicker: some View {
        Picker("Item type", selection: $model.kind) {
            Text("Solid (rebar, bar)").tag(CrossSectionKind.solid)
            Text("Hollow (pipe, conduit)").tag(CrossSectionKind.hollow)
        }
        .pickerStyle(.segmented)
    }

    private var areaControls: some View {
        VStack(spacing: 12) {
            Label("Drag over the photo to frame only the bundle you want to count.", systemImage: "crop")
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Button("Use Whole Photo") { model.resetArea() }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Done") { model.phase = .sample }
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private var sampleControls: some View {
        VStack(spacing: 12) {
            kindPicker
            Label("Tap the centre of one typical item. Similar items are found automatically.", systemImage: "hand.tap")
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Button {
                    model.phase = .area
                } label: {
                    Label(model.isAreaCropped ? LocalizedStringKey("Change Area") : LocalizedStringKey("Set Area"), systemImage: "crop")
                }
                .buttonStyle(.bordered)
                Spacer()
                Text("Pinch to zoom")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var reviewControls: some View {
        let sheet = model.sheet
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(sheet?.count ?? 0)")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("pcs")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let uncertain = sheet?.uncertainCount, uncertain > 0 {
                    Menu {
                        Button("Keep All", systemImage: "checkmark.circle") { model.keepAllUncertain() }
                        Button("Remove All", systemImage: "minus.circle", role: .destructive) { model.removeUncertain() }
                    } label: {
                        Label("\(uncertain) to check", systemImage: "exclamationmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }
            Text("Tap a dot to remove it · tap a missed item to add it")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                Text("Stricter").font(.caption).foregroundStyle(.secondary)
                Slider(value: $model.sensitivity, in: 0...1, onEditingChanged: { editing in
                    if !editing { Task { await model.rerun() } }
                })
                Text("Looser").font(.caption).foregroundStyle(.secondary)
            }
            TextField("Memo (e.g. D13, Lot 4)", text: $model.memo)
                .textFieldStyle(.roundedBorder)
                .focused($memoFocused)
                .submitLabel(.done)
            HStack {
                Button("Start Over") { model.startOver() }
                    .buttonStyle(.bordered)
                Spacer()
                Button {
                    addToTotal()
                } label: {
                    Label("Add to Total", systemImage: "plus.circle.fill")
                        .font(.headline)
                }
                .buttonStyle(.borderedProminent)
                .disabled((sheet?.count ?? 0) == 0)
            }
            if !store.isPro && !model.isSample {
                Text("\(quota.remaining) of \(quota.limit) free counts left")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func addToTotal() {
        memoFocused = false
        guard quota.canSave(isPro: store.isPro, isSample: model.isSample) else {
            paywallFeature = .unlimitedCounts
            return
        }
        let date = Date()
        guard let photo = model.photoCount(date: date) else { return }
        quota.record(isPro: store.isPro, isSample: model.isSample)
        session.add(photo, annotated: model.annotatedImage(date: date))
        dismiss()
    }

    // MARK: Demo (screenshots)

    private func runDemoIfNeeded() async {
        guard let demo = input.demo, let tap = demo.tap, model.sheet == nil else { return }
        await model.detect(at: tap)
    }
}

/// Dots, numbers, sample ring and the dimmed area outside the counting rectangle.
struct CountOverlay: View {
    let model: CountModel
    let scale: CGFloat
    let zoom: CGFloat

    var body: some View {
        // Read observable state here (not inside the Canvas closure) so SwiftUI tracks changes.
        let s = scale
        let roi = model.roi
        let showArea = model.isAreaCropped || model.phase == .area
        let isReview = model.phase == .review
        let sample = isReview ? model.result?.sample : nil
        let detections = isReview ? (model.sheet?.detections ?? []) : []
        let z = self.zoom
        return Canvas { ctx, size in
            if showArea {
                let r = CGRect(x: roi.x * s, y: roi.y * s, width: roi.width * s, height: roi.height * s)
                var outside = Path(CGRect(origin: .zero, size: size))
                outside.addRect(r)
                ctx.fill(outside, with: .color(.black.opacity(0.5)), style: FillStyle(eoFill: true))
                ctx.stroke(Path(r), with: .color(.white), style: StrokeStyle(lineWidth: 2 / z, dash: [8 / z, 5 / z]))
            }
            if let sample {
                let rr = sample.radius * s
                let rect = CGRect(x: sample.center.x * s - rr, y: sample.center.y * s - rr, width: rr * 2, height: rr * 2)
                ctx.stroke(Path(ellipseIn: rect), with: .color(.yellow), style: StrokeStyle(lineWidth: 2 / z, dash: [4 / z, 3 / z]))
            }
            for (i, d) in detections.enumerated() {
                let dot = max(4 / z, min(d.radius * s * 0.55, 18))
                let rect = CGRect(x: d.center.x * s - dot, y: d.center.y * s - dot, width: dot * 2, height: dot * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(Color(uiColor: DotStyle.color(for: d))))
                ctx.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: max(0.5, dot * 0.12))
                if d.isUncertain {
                    let ring = rect.insetBy(dx: -dot * 0.45, dy: -dot * 0.45)
                    ctx.stroke(Path(ellipseIn: ring), with: .color(.orange), lineWidth: max(1, dot * 0.2))
                }
                if dot * z >= 6 {
                    let n = i + 1
                    let fontSize = dot * (n >= 100 ? 0.8 : 1.0)
                    let label = Text(verbatim: "\(n)")
                        .font(.system(size: fontSize, weight: .bold).monospacedDigit())
                        .foregroundColor(.white)
                    ctx.draw(label, at: CGPoint(x: d.center.x * s, y: d.center.y * s))
                }
            }
        }
    }
}

struct ShareItems: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
