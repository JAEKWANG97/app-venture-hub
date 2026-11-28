import PhotosUI
import SwiftUI
import CounterCore

/// Session screen: running total across photos, photo list, and the entry points to count.
struct HomeView: View {
    @Environment(StoreManager.self) private var store
    @Environment(QuotaModel.self) private var quota
    @Environment(SessionStore.self) private var session

    @State private var countInput: CountInput?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showSettings = false
    @State private var paywallFeature: ProFeature?
    @State private var shareItems: ShareItems?
    @State private var confirmNewSession = false
    @State private var loadError = false
    @State private var editingMemo: PhotoCount?

    var body: some View {
        @Bindable var session = session
        NavigationStack {
            List {
                Section {
                    totalCard
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section {
                    captureButtons
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if session.photos.isEmpty {
                    Section {
                        emptyState
                    }
                } else {
                    Section("Photos") {
                        ForEach(Array(session.photos.enumerated()), id: \.element.id) { index, photo in
                            PhotoRow(index: index + 1, photo: photo, image: session.image(for: photo.id))
                                .contentShape(Rectangle())
                                .onTapGesture { editingMemo = photo }
                        }
                        .onDelete { offsets in
                            let ids = offsets.map { session.photos[$0].id }
                            for id in ids { session.remove(id: id) }
                        }
                    }
                }
                if !store.isPro {
                    Section {
                        Button {
                            paywallFeature = .unlimitedCounts
                        } label: {
                            Label("\(quota.remaining) of \(quota.limit) free counts left", systemImage: "gift")
                        }
                    } footer: {
                        Text("Sample photos are always free. Pro unlocks unlimited counts and CSV export.")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Bundle Counter")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Share Report (CSV + Images)", systemImage: "tablecells") { shareReport() }
                        Button("Share Images", systemImage: "photo.on.rectangle") { shareImages() }
                        Divider()
                        Button("New Session", systemImage: "arrow.counterclockwise", role: .destructive) {
                            confirmNewSession = true
                        }
                    } label: {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    .disabled(session.photos.isEmpty)
                }
            }
            .confirmationDialog("Start a new session?", isPresented: $confirmNewSession, titleVisibility: .visible) {
                Button("Clear Session", role: .destructive) { session.reset() }
            } message: {
                Text("All photos and the running total in this session will be removed from this iPhone.")
            }
            .alert("This photo could not be opened.", isPresented: $loadError) {
                Button("OK", role: .cancel) {}
            }
            .fullScreenCover(item: $countInput) { input in
                CountView(input: input)
                    .environment(store)
                    .environment(quota)
                    .environment(session)
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    showCamera = false
                    if let image { present(image, isSample: false) }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environment(store)
                    .environment(quota)
            }
            .sheet(item: $paywallFeature) { feature in
                PaywallView(feature: feature)
                    .environment(store)
            }
            .sheet(item: $shareItems) { items in
                ShareSheet(items: items.items)
            }
            .sheet(item: $editingMemo) { photo in
                MemoEditor(photo: photo) { memo in session.updateMemo(id: photo.id, memo: memo) }
                    .presentationDetents([.height(220)])
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task { await load(item) }
            }
            .task { ScreenshotMode.apply(home: self) }
        }
    }

    // MARK: Sections

    private var totalCard: some View {
        @Bindable var session = session
        return VStack(alignment: .leading, spacing: 6) {
            Text("Session total")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(session.total)")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("pcs")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
            }
            .foregroundStyle(.white)
            Text("\(session.photos.count) photos · started \(session.session.startedAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.85))
            TextField("Session name (e.g. Delivery #1042)", text: $session.title)
                .textFieldStyle(.plain)
                .padding(10)
                .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                .foregroundStyle(.white)
                .padding(.top, 6)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22)
        )
    }

    private var captureButtons: some View {
        HStack(spacing: 12) {
            Button {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    showCamera = true
                } else {
                    loadError = true
                }
            } label: {
                Label("Take Photo", systemImage: "camera.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Import", systemImage: "photo.on.rectangle")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Photograph the cut ends of a bundle straight on", systemImage: "1.circle")
            Label("Frame the bundle and tap one typical end", systemImage: "2.circle")
            Label("Check the numbered dots, fix any misses, add to total", systemImage: "3.circle")
            Menu {
                ForEach(SamplePhoto.allCases) { sample in
                    Button {
                        openSample(sample)
                    } label: {
                        Text(sample.title)
                    }
                }
            } label: {
                Label("Try a Sample Photo", systemImage: "sparkles")
                    .font(.headline)
            }
            .padding(.top, 4)
        }
        .font(.subheadline)
        .padding(.vertical, 6)
    }

    // MARK: Actions

    func present(_ image: UIImage, isSample: Bool, kind: CrossSectionKind? = nil, demo: CountDemo? = nil) {
        countInput = CountInput(image: image, isSample: isSample, suggestedKind: kind, demo: demo)
    }

    func openSample(_ sample: SamplePhoto) {
        guard let made = sample.make() else { return }
        present(made.image, isSample: true, kind: sample.kind)
    }

    func showPaywall() { paywallFeature = .unlimitedCounts }

    private func load(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            loadError = true
            return
        }
        present(image, isSample: false)
    }

    private func shareReport() {
        guard store.isPro else {
            paywallFeature = .csvExport
            return
        }
        var items: [Any] = []
        if let csv = try? session.writeCSV() { items.append(csv) }
        items.append(contentsOf: session.annotatedImageURLs)
        shareItems = ShareItems(items: items)
    }

    private func shareImages() {
        shareItems = ShareItems(items: session.annotatedImageURLs)
    }
}

private struct PhotoRow: View {
    let index: Int
    let photo: PhotoCount
    let image: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color.secondary.opacity(0.2)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text("Photo \(index)")
                    .font(.subheadline.weight(.semibold))
                Text(photo.date.formatted(date: .omitted, time: .shortened) + (photo.memo.isEmpty ? "" : " · " + photo.memo))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if photo.added > 0 || photo.removed > 0 {
                    Text("auto \(photo.autoDetected) · +\(photo.added) · −\(photo.removed)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text("\(photo.count)")
                .font(.title2.weight(.bold))
                .monospacedDigit()
        }
    }
}

private struct MemoEditor: View {
    let photo: PhotoCount
    let onSave: (String) -> Void
    @State private var memo: String
    @Environment(\.dismiss) private var dismiss

    init(photo: PhotoCount, onSave: @escaping (String) -> Void) {
        self.photo = photo
        self.onSave = onSave
        _memo = State(initialValue: photo.memo)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Memo (e.g. D13, Lot 4)", text: $memo)
            }
            .navigationTitle("Edit Memo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(memo.trimmingCharacters(in: .whitespacesAndNewlines))
                        dismiss()
                    }
                }
            }
        }
    }
}

/// System camera (UIImagePickerController); the photo stays in memory, nothing is saved automatically.
struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onFinish: (UIImage?) -> Void
        init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onFinish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onFinish(nil)
        }
    }
}
