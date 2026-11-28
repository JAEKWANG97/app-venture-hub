import Foundation

public struct MeasurementRecord: Codable, Equatable, Identifiable {
    public let id: UUID
    public let recordedAt: Date
    public let kind: MeasurementKind
    public let locationLabel: String
    public let sourceID: String
    public let sourceName: String
    public let sourceVersion: String?
    public let sourceReference: String?
    public let conversionK: Double?
    public let calibrationProfileVersion: String?
    public let lux: Double?
    public let ppfd: Double?
    public let hours: Double?
    public let projectedDLI: Double?

    // Only manual readings can be saved by the current UI. Copy estimates and their provenance
    // together, so future coefficient changes cannot modify the meaning of a saved record.
    public init?(manualLux: Double, hours: Double?, source: LightSource, location: String,
                 recordedAt: Date = Date(), id: UUID = UUID()) {
        let reading = MeterReading(lux: manualLux, hours: hours, source: source, kind: .manual)
        guard let validLux = reading.lux else { return nil }
        self.id = id
        self.recordedAt = recordedAt
        self.kind = .manual
        self.locationLabel = String(location.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        self.sourceID = source.id
        self.sourceName = source.name
        self.sourceVersion = source.version
        self.sourceReference = source.source
        self.conversionK = source.k
        self.calibrationProfileVersion = nil
        self.lux = validLux
        self.ppfd = reading.ppfd
        self.hours = reading.hours
        self.projectedDLI = reading.projectedDLI
    }
}

public struct HistoryStore {
    private struct Archive: Codable {
        let schemaVersion: Int
        let records: [MeasurementRecord]
    }

    private let file: URL
    public init(file: URL) { self.file = file }

    public func load() throws -> [MeasurementRecord] {
        do {
            let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: file))
            guard archive.schemaVersion == 1 else { throw CocoaError(.fileReadUnknown) }
            return archive.records
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    // The app calls these on the main actor; the read-modify-write is not intended for concurrent writers.
    public func append(_ record: MeasurementRecord) throws -> [MeasurementRecord] {
        var records = try load() // Preserve unreadable archives rather than replacing them.
        records.insert(record, at: 0)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(Archive(schemaVersion: 1, records: records)).write(to: file, options: .atomic)
        return records
    }

    public func deleteAll() throws {
        do {
            try FileManager.default.removeItem(at: file)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            // Already empty.
        }
    }
}
