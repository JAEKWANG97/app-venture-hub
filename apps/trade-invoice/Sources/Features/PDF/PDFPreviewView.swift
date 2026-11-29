import SwiftUI
import PDFKit
import InvoiceCore

/// Full-screen PDF preview with Share (Mail, Messages, AirDrop, Files, Print).
/// When the share completes on a draft, the document is marked as sent.
struct PDFPreviewView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    let documentID: UUID
    let onShared: (Bool) -> Void

    @State private var fileURL: URL?
    @State private var data: Data?
    @State private var share: ShareItem?
    @State private var showSentNote = false

    var body: some View {
        NavigationStack {
            Group {
                if let data {
                    PDFKitView(data: data, pageIndex: ScreenshotMode.pdfPageIndex, singlePage: ScreenshotMode.scene == .pdfPage2)
                } else {
                    ProgressView()
                }
            }
            .background(Color(.systemGray5))
            .navigationTitle(library.document(documentID)?.number ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        if let fileURL { share = ShareItem(urls: [fileURL]) }
                    } label: {
                        Label("Send PDF", systemImage: "paperplane.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(fileURL == nil)
                }
            }
            .sheet(item: $share) { item in
                ActivityView(items: item.urls) { completed in
                    if completed {
                        onShared(true)
                        showSentNote = true
                    }
                    share = nil
                }
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
            }
            .overlay(alignment: .top) {
                if showSentNote {
                    Label("Sent", systemImage: "checkmark.circle.fill")
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .task {
                let url = build()
                if ScreenshotMode.presentsShare, let url {
                    try? await Task.sleep(for: .milliseconds(500))
                    share = ShareItem(urls: [url])
                }
            }
        }
    }

    @discardableResult
    private func build() -> URL? {
        guard let doc = library.document(documentID) else { return nil }
        let client = library.client(doc.clientID)
        let photos = doc.photos.compactMap { photo -> PDFPhoto? in
            guard let image = library.image(named: photo.displayFileName) else { return nil }
            return PDFPhoto(image: image, caption: photo.caption)
        }
        let renderer = InvoicePDFRenderer(document: doc, profile: library.profile, client: client,
                                          logo: library.image(named: library.profile.logoFileName),
                                          photos: photos,
                                          signatureImage: library.image(named: doc.signature?.imageFileName))
        let pdf = renderer.render()
        let url = LibraryStore.exportURL(fileName: DocumentFileName.make(number: doc.number, clientName: client?.name, signed: doc.signature != nil))
        try? pdf.write(to: url, options: .atomic)
        data = pdf
        fileURL = url
        return url
    }
}

struct PDFKitView: UIViewRepresentable {
    let data: Data
    var pageIndex: Int = 0
    var singlePage: Bool = false

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = singlePage ? .singlePage : .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .systemGray5
        view.pageShadowsEnabled = true
        view.document = PDFDocument(data: data)
        goToPage(view)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        goToPage(view)
    }

    private func goToPage(_ view: PDFView) {
        guard let doc = view.document, pageIndex < doc.pageCount, let page = doc.page(at: pageIndex) else { return }
        view.go(to: page)
    }
}
