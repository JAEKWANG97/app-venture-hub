import SwiftUI
import UIKit
import CounterCore

/// The current counting session (cumulative total across photos), persisted on-device only.
/// Counts live in UserDefaults; annotated images are JPEG files in Application Support.
@MainActor
@Observable
final class SessionStore {
    nonisolated static let sessionKey = "session.current.v1"

    private(set) var session: CountSession
    @ObservationIgnored private var imageCache: [UUID: UIImage] = [:]
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.sessionKey),
           let saved = try? JSONDecoder().decode(CountSession.self, from: data) {
            session = saved
        } else {
            session = CountSession(startedAt: Date())
        }
    }

    var total: Int { session.total }
    var photos: [PhotoCount] { session.photos }

    var title: String {
        get { session.title }
        set { session.title = newValue; save() }
    }

    func add(_ photo: PhotoCount, annotated: UIImage) {
        session.append(photo)
        imageCache[photo.id] = annotated
        if let data = annotated.jpegData(compressionQuality: 0.85) {
            try? FileManager.default.createDirectory(at: Self.imageDirectory, withIntermediateDirectories: true)
            try? data.write(to: Self.imageURL(for: photo.id), options: .atomic)
        }
        save()
    }

    func remove(id: UUID) {
        session.remove(id: id)
        imageCache[id] = nil
        try? FileManager.default.removeItem(at: Self.imageURL(for: id))
        save()
    }

    func updateMemo(id: UUID, memo: String) {
        session.updateMemo(id: id, memo: memo)
        save()
    }

    func reset() {
        for p in session.photos { try? FileManager.default.removeItem(at: Self.imageURL(for: p.id)) }
        imageCache = [:]
        session.reset(at: Date())
        session.title = ""
        save()
    }

    func image(for id: UUID) -> UIImage? {
        if let cached = imageCache[id] { return cached }
        let image = UIImage(contentsOfFile: Self.imageURL(for: id).path)
        imageCache[id] = image
        return image
    }

    /// Writes the CSV report to a temporary file for sharing.
    func writeCSV() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(CSVExporter.fileName(for: Date()))
        try CSVExporter.csv(for: session).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Annotated image files for every photo in the session (in order).
    var annotatedImageURLs: [URL] {
        session.photos.map { Self.imageURL(for: $0.id) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(session) {
            defaults.set(data, forKey: Self.sessionKey)
        }
    }

    nonisolated static var imageDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Annotated", isDirectory: true)
    }

    nonisolated static func imageURL(for id: UUID) -> URL {
        imageDirectory.appendingPathComponent("\(id.uuidString).jpg")
    }

    nonisolated static func removeAllImages() {
        try? FileManager.default.removeItem(at: imageDirectory)
    }
}
