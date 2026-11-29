import Foundation

public struct BackupManifest: Codable, Equatable, Sendable {
    public static let currentFormat = 1
    public var formatVersion: Int
    public var createdAt: Date
    public var documentCount: Int
    public var clientCount: Int

    public init(formatVersion: Int = BackupManifest.currentFormat, createdAt: Date, documentCount: Int, clientCount: Int) {
        self.formatVersion = formatVersion
        self.createdAt = createdAt
        self.documentCount = documentCount
        self.clientCount = clientCount
    }
}

public enum BackupError: Error, Equatable, Sendable {
    case missingLibrary
    case invalidLibrary
    case invalidArchive
}

/// Packs or unpacks a QuoteRight backup: `library.json`, `manifest.json`, and `Images/*`.
public enum BackupArchive {
    public static let libraryName = "library.json"
    public static let manifestName = "manifest.json"
    public static let imagesFolder = "Images/"

    public static func pack(library: Library, files: [String: Data], createdAt: Date) throws -> Data {
        let manifest = BackupManifest(createdAt: createdAt, documentCount: library.documents.count, clientCount: library.clients.count)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        var entries: [String: Data] = [
            libraryName: try library.encoded(),
            manifestName: try encoder.encode(manifest),
        ]
        for (name, data) in files {
            let safe = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: "\\", with: "-")
            guard !safe.isEmpty else { continue }
            entries[imagesFolder + safe] = data
        }
        return try ZipStore.pack(entries)
    }

    public static func unpack(_ data: Data) throws -> (library: Library, files: [String: Data], manifest: BackupManifest?) {
        let entries: [String: Data]
        do { entries = try ZipStore.unpack(data) } catch { throw BackupError.invalidArchive }
        guard let libData = entries[libraryName] else { throw BackupError.missingLibrary }
        let library: Library
        do { library = try Library.decode(libData) } catch { throw BackupError.invalidLibrary }
        var files: [String: Data] = [:]
        for (path, bytes) in entries {
            if path.hasPrefix(imagesFolder) {
                let name = String(path.dropFirst(imagesFolder.count))
                if !name.isEmpty { files[name] = bytes }
            }
        }
        var manifest: BackupManifest?
        if let m = entries[manifestName] {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            manifest = try? decoder.decode(BackupManifest.self, from: m)
        }
        return (library, files, manifest)
    }

    /// Overwrite replaces the whole library. Merge keeps existing records with the same id,
    /// adds incoming records with new ids, takes the higher document counters and free-quota
    /// used count, and keeps the existing business profile (but fills in empty payment methods).
    public static func apply(incoming: Library, incomingFiles: [String: Data],
                             onto existing: Library, mode: RestoreMode) -> (library: Library, filesToWrite: [String: Data]) {
        switch mode {
        case .overwrite:
            return (incoming, incomingFiles)
        case .merge:
            return merge(incoming, incomingFiles, onto: existing)
        }
    }

    public enum RestoreMode: String, Sendable { case overwrite, merge }

    private static func merge(_ incoming: Library, _ incomingFiles: [String: Data], onto existing: Library) -> (Library, [String: Data]) {
        var result = existing
        var filesToWrite: [String: Data] = [:]
        for client in incoming.clients where result.client(client.id) == nil {
            result.clients.append(client)
        }
        let existingIDs = Set(result.documents.map(\.id))
        for doc in incoming.documents where !existingIDs.contains(doc.id) {
            result.documents.append(doc)
            for name in doc.allFileNames {
                if incomingFiles[name] != nil { filesToWrite[name] = incomingFiles[name] }
            }
        }
        if result.profile.logoFileName == nil, let logo = incoming.profile.logoFileName {
            result.profile.logoFileName = logo
            if incomingFiles[logo] != nil { filesToWrite[logo] = incomingFiles[logo] }
        }
        if result.profile.paymentMethods.isEmpty {
            result.profile.paymentMethods = incoming.profile.paymentMethods
        }
        result.counters.nextEstimate = max(result.counters.nextEstimate, incoming.counters.nextEstimate)
        result.counters.nextInvoice = max(result.counters.nextInvoice, incoming.counters.nextInvoice)
        result.freeDocumentsUsed = max(result.freeDocumentsUsed, incoming.freeDocumentsUsed)
        return (result, filesToWrite)
    }
}
