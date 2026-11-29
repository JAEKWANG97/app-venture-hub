import SwiftUI
import Speech
import AVFoundation
import InvoiceCore

/// On-device speech capture. Never falls back to Apple's network recognizer.
@MainActor
@Observable
final class VoiceCapture: NSObject {
    enum Status: Equatable {
        case idle
        case requesting
        case recording
        case denied
        case unavailable(String)
    }

    var status: Status = .idle
    var transcript: String = ""
    var partial: String = ""

    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var engine: AVAudioEngine?

    var localeIdentifier: String {
        Locale.current.language.languageCode?.identifier == "ko" ? "ko-KR" : "en-US"
    }

    var displayText: String { partial.isEmpty ? transcript : partial }

    func start() {
        status = .requesting
        transcript = ""
        partial = ""
        SFSpeechRecognizer.requestAuthorization { [weak self] speech in
            Task { @MainActor in
                guard let self else { return }
                AVAudioSession.sharedInstance().requestRecordPermission { mic in
                    Task { @MainActor in
                        guard speech == .authorized, mic else {
                            self.status = .denied
                            return
                        }
                        self.beginSession()
                    }
                }
            }
        }
    }

    func stop() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        request?.endAudio()
        task?.finish()
        request = nil
        task = nil
        engine = nil
        if status == .recording { status = .idle }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func beginSession() {
        let locale = Locale(identifier: localeIdentifier)
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            status = .unavailable(String(localized: "Speech recognition isn't available for this language on this iPhone."))
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            status = .unavailable(String(localized: "On-device speech recognition isn't installed for this language. Download it in Settings → General → Keyboard → Dictation, or type the items instead."))
            return
        }
        self.recognizer = recognizer
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let engine = AVAudioEngine()
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.requiresOnDeviceRecognition = true
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            engine.prepare()
            try engine.start()
            self.engine = engine
            self.request = request
            self.task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        if result.isFinal {
                            self.transcript = text
                            self.partial = ""
                        } else {
                            self.partial = text
                        }
                    }
                    if error != nil || result?.isFinal == true {
                        if self.transcript.isEmpty, !self.partial.isEmpty { self.transcript = self.partial }
                        self.partial = ""
                        if self.status == .recording { self.status = .idle }
                    }
                }
            }
            status = .recording
        } catch {
            status = .unavailable(error.localizedDescription)
        }
    }
}

struct VoiceEntryView: View {
    @Environment(\.dismiss) private var dismiss
    let currencyCode: String
    let onAdd: ([LineItem]) -> Void

    @State private var capture = VoiceCapture()
    @State private var reviewItems: [ParsedLineItem]?
    @State private var typed: String = ""
    @State private var didAutoReview = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Spacer(minLength: 8)
                micButton
                Text(prompt)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                Text(capture.displayText.isEmpty ? String(localized: "For example: “water heater install fourteen fifty, labor three hours at one ten.”") : capture.displayText)
                    .font(.body)
                    .foregroundStyle(capture.displayText.isEmpty ? .secondary : .primary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 80)
                if case .unavailable(let message) = capture.status {
                    Text(message).font(.footnote).foregroundStyle(.red).padding(.horizontal)
                }
                if capture.status == .denied {
                    Text("Microphone or speech recognition permission is off. You can type the items below instead.")
                        .font(.footnote).foregroundStyle(.red).padding(.horizontal)
                }
                Divider().padding(.horizontal)
                Text("Or type it").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                TextField("water heater install fourteen fifty, labor…", text: $typed, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)
                    .padding(.horizontal)
                Spacer()
                Button("Review Items") { review() }
                    .buttonStyle(.borderedProminent)
                    .disabled(sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .padding(.bottom, 8)
            }
            .navigationTitle("Add by Voice")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { capture.stop(); dismiss() } } }
            .onDisappear { capture.stop() }
            .sheet(item: Binding(
                get: { reviewItems.map { ReviewPayload(items: $0, transcript: sourceText) } },
                set: { reviewItems = $0?.items }
            )) { payload in
                VoiceReviewSheet(items: payload.items, transcript: payload.transcript, currencyCode: currencyCode) { lines in
                    onAdd(lines)
                    dismiss()
                }
            }
        }
    }

    private var sourceText: String {
        let spoken = capture.transcript.isEmpty ? capture.displayText : capture.transcript
        return typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? spoken : typed
    }

    private var prompt: String {
        switch capture.status {
        case .recording: return String(localized: "Listening… tap the mic when you're done.")
        case .requesting: return String(localized: "Getting the microphone ready…")
        default: return String(localized: "Speak the items. Recognition stays on this iPhone.")
        }
    }

    private var micButton: some View {
        Button {
            if capture.status == .recording {
                capture.stop()
            } else {
                capture.start()
            }
        } label: {
            Image(systemName: capture.status == .recording ? "stop.fill" : "mic.fill")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 92, height: 92)
                .background(capture.status == .recording ? Color.red : Color.brand, in: Circle())
        }
        .accessibilityLabel(Text(capture.status == .recording ? String(localized: "Stop listening") : String(localized: "Start listening")))
        .disabled(capture.status == .requesting)
    }

    private func review() {
        capture.stop()
        let text = sourceText
        reviewItems = VoiceLineParser.parse(text, currencyCode: currencyCode)
        if reviewItems?.isEmpty == true {
            // Still open the sheet so the user can see the transcript and add a line by hand.
            reviewItems = []
        }
    }
}

private struct ReviewPayload: Identifiable {
    let id = UUID()
    var items: [ParsedLineItem]
    var transcript: String
}

struct VoiceReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var items: [ParsedLineItem]
    let transcript: String
    let currencyCode: String
    let onAdd: ([LineItem]) -> Void
    @State private var selected: Set<Int> = []

    init(items: [ParsedLineItem], transcript: String, currencyCode: String, onAdd: @escaping ([LineItem]) -> Void) {
        _items = State(initialValue: items)
        self.transcript = transcript
        self.currencyCode = currencyCode
        self.onAdd = onAdd
        _selected = State(initialValue: Set(items.indices))
    }

    var body: some View {
        NavigationStack {
            List {
                if !transcript.isEmpty {
                    Section("Heard") {
                        Text(transcript).font(.subheadline)
                    }
                }
                Section {
                    if items.isEmpty {
                        Text("Couldn't find any line items. Check the wording, or add an item by hand.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(items.indices, id: \.self) { i in
                        itemRow(i)
                    }
                    .onDelete { items.remove(atOffsets: $0) }
                    Button { items.append(ParsedLineItem(title: "", quantity: 1, unit: "ea")) } label: {
                        Label("Add Item", systemImage: "plus")
                    }
                } header: {
                    Text("Items to add")
                } footer: {
                    Text("Edit anything that was misheard before adding it to the estimate.")
                }
            }
            .navigationTitle("Review Items")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    let count = items.indices.filter { selected.contains($0) && !items[$0].title.trimmingCharacters(in: .whitespaces).isEmpty }.count
                    Button("Add \(count)") {
                        let lines = items.indices.compactMap { i -> LineItem? in
                            guard selected.contains(i) else { return nil }
                            let item = items[i]
                            guard !item.title.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
                            return item.makeLine()
                        }
                        onAdd(lines)
                        dismiss()
                    }
                    .disabled(items.indices.filter { selected.contains($0) && !items[$0].title.trimmingCharacters(in: .whitespaces).isEmpty }.isEmpty)
                }
            }
        }
        .onAppear {
            if selected.isEmpty, !items.isEmpty { selected = Set(items.indices) }
        }
    }

    @ViewBuilder
    private func itemRow(_ i: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    if selected.contains(i) { selected.remove(i) } else { selected.insert(i) }
                } label: {
                    Image(systemName: selected.contains(i) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected.contains(i) ? Color.brand : Color.secondary)
                        .font(.title3)
                }
                .buttonStyle(.borderless)
                TextField("Item", text: $items[i].title)
            }
            HStack {
                DecimalField("Qty", value: $items[i].quantity)
                TextField("Unit", text: $items[i].unit).frame(width: 64)
                DecimalField("Price", value: $items[i].unitPrice)
                Text(Fmt.money(items[i].unitPrice, currencyCode)).foregroundStyle(.secondary).frame(minWidth: 70, alignment: .trailing)
            }
            .font(.subheadline)
            Toggle("Taxable", isOn: $items[i].taxable).font(.subheadline)
        }
        .padding(.vertical, 4)
    }
}
