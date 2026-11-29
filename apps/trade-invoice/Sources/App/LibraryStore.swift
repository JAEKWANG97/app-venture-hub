import Foundation
import Observation
import UIKit
import InvoiceCore

/// Owns the on-device `Library` (one JSON file) plus job photos and the logo (JPEG/PNG files)
/// in Application Support. Every mutation is saved immediately with an atomic write.
@MainActor
@Observable
final class LibraryStore {
    private(set) var library: Library
    private(set) var lastError: String?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let imagesFolder: URL

    nonisolated static var defaultFolder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("TradeInvoice", isDirectory: true)
    }

    init(folder: URL = LibraryStore.defaultFolder) {
        self.folder = folder
        fileURL = folder.appendingPathComponent("library.json")
        imagesFolder = folder.appendingPathComponent("Images", isDirectory: true)
        try? FileManager.default.createDirectory(at: imagesFolder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: fileURL), let lib = try? Library.decode(data) {
            library = lib
        } else {
            library = LibraryStore.firstRunLibrary()
        }
    }

    static func firstRunLibrary() -> Library {
        var profile = BusinessProfile.defaults(forRegion: Locale.current.region?.identifier)
        profile.defaultTaxes = profile.defaultTaxes.map { TaxLine(name: TaxNames.localized($0.name), ratePercent: $0.ratePercent, compound: $0.compound) }
        profile.defaultNotes = String(localized: "Thank you for your business!")
        return Library(profile: profile)
    }

    // MARK: Profile & clients

    var profile: BusinessProfile { library.profile }

    func updateProfile(_ profile: BusinessProfile) {
        library.profile = profile
        save()
    }

    func upsert(_ client: Client) {
        library.upsert(client)
        save()
    }

    func deleteClient(_ id: UUID) {
        library.deleteClient(id)
        save()
    }

    func client(_ id: UUID?) -> Client? { library.client(id) }

    // MARK: Documents

    func canCreate(isPro: Bool) -> Bool { library.quota.canCreate(isPro: isPro) }

    func create(_ kind: DocumentKind, clientID: UUID? = nil, isPro: Bool) -> Document? {
        guard let doc = try? library.create(kind, clientID: clientID, on: Date(), isPro: isPro) else { return nil }
        save()
        return doc
    }

    func convertToInvoice(_ estimateID: UUID) -> Document? {
        guard let inv = try? library.convertToInvoice(estimateID: estimateID, on: Date()) else { return nil }
        save()
        return inv
    }

    func update(_ doc: Document) {
        guard library.document(doc.id) != doc else { return }
        library.update(doc)
        save()
    }

    func document(_ id: UUID) -> Document? { library.document(id) }

    func delete(_ id: UUID) {
        let orphaned = library.deleteDocument(id)
        orphaned.forEach(deleteImage(named:))
        save()
    }


    func addPayment(to id: UUID, _ payment: PaymentRecord) throws {
        try library.addPayment(to: id, payment)
        save()
    }

    func removePayment(_ paymentID: UUID, from id: UUID) throws {
        try library.removePayment(paymentID, from: id)
        save()
    }

    func applySignature(to id: UUID, image: UIImage, printedName: String, signedAt: Date = Date()) {
        guard let name = saveImage(image, maxSide: 1600, png: true) else { return }
        let existing = library.document(id)?.signature?.imageFileName
        do {
            try library.applySignature(to: id, DocumentSignature(imageFileName: name, printedName: printedName, signedAt: signedAt))
            save()
            if let existing, existing != name, !library.library.documents.contains(where: { $0.allFileNames.contains(existing) }) {
                deleteImage(named: existing)
            }
        } catch {
            lastError = error.localizedDescription
            deleteImage(named: name)
        }
    }

    func revise(_ id: UUID) -> Document? {
        guard let revision = try? library.revise(id, on: Date()) else { return nil }
        save()
        return revision
    }

    // MARK: Backup

    /// Packs the library JSON plus every photo, logo and signature into one `.zip`.
    func exportBackup() throws -> URL {
        var files: [String: Data] = [:]
        if let names = try? FileManager.default.contentsOfDirectory(atPath: imagesFolder.path) {
            for name in names {
                let url = imagesFolder.appendingPathComponent(name)
                if let data = try? Data(contentsOf: url) { files[name] = data }
            }
        }
        let zip = try BackupArchive.pack(library: library, files: files, createdAt: Date())
        let stamp = Date().formatted(.iso8601.year().month().day())
        let url = LibraryStore.exportURL(fileName: "QuoteRight-backup-\(stamp).zip")
        try zip.write(to: url, options: [.atomic])
        return url
    }

    func importBackup(from url: URL, mode: BackupArchive.RestoreMode) throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let unpacked = try BackupArchive.unpack(data)
        let applied = BackupArchive.apply(incoming: unpacked.library, incomingFiles: unpacked.files,
                                          onto: library, mode: mode)
        try FileManager.default.createDirectory(at: imagesFolder, withIntermediateDirectories: true)
        if mode == .overwrite {
            if let names = try? FileManager.default.contentsOfDirectory(atPath: imagesFolder.path) {
                for name in names { deleteImage(named: name) }
            }
        }
        for (name, bytes) in applied.filesToWrite {
            let dest = imagesFolder.appendingPathComponent(name)
            if mode == .merge, FileManager.default.fileExists(atPath: dest.path) { continue }
            try bytes.write(to: dest, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        library = applied.library
        save()
    }

    // MARK: Images

    /// Downscales to at most `maxSide` px and stores a JPEG. Returns the file name.
    func saveImage(_ image: UIImage, maxSide: CGFloat = 1600, png: Bool = false) -> String? {
        let scaled = image.scaledToFit(maxSide: maxSide)
        let name = UUID().uuidString + (png ? ".png" : ".jpg")
        guard let data = png ? scaled.pngData() : scaled.jpegData(compressionQuality: 0.72) else { return nil }
        do {
            try data.write(to: imagesFolder.appendingPathComponent(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return name
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    func image(named name: String?) -> UIImage? {
        guard let name, !name.isEmpty else { return nil }
        return UIImage(contentsOfFile: imagesFolder.appendingPathComponent(name).path)
    }

    func deleteImage(named name: String) {
        try? FileManager.default.removeItem(at: imagesFolder.appendingPathComponent(name))
    }

    // MARK: Persistence

    func replaceAll(with library: Library) {
        self.library = library
        save()
    }

    func removeAllFiles() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: imagesFolder, withIntermediateDirectories: true)
    }

    private func save() {
        do {
            try library.encoded().write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Temporary file for sharing (PDF / CSV). Old exports are cleared each time.
    nonisolated static func exportURL(fileName: String) -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(fileName)
    }
}

/// Tax row names printed on documents, localized when a profile is first created.
enum TaxNames {
    static func localized(_ name: String) -> String {
        switch name {
        case "Sales Tax": return String(localized: "Sales Tax")
        case "VAT": return String(localized: "VAT")
        default: return name   // GST / HST / PST / QST stay as official abbreviations
        }
    }
}

extension UIImage {
    func scaledToFit(maxSide: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxSide, longest > 0 else { return self }
        let factor = maxSide / longest
        let target = CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
