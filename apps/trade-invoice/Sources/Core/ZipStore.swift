import Foundation

/// Minimal ZIP writer/reader using the STORE method (no compression). Enough for a backup
/// of JSON + images, and it runs on Linux. Archives we write can be opened by Files, macOS
/// Archive Utility and Windows Explorer.
public enum ZipStore {
    public enum ZipError: Error, Equatable {
        case invalidArchive
        case unsupportedCompression
        case truncated
    }

    public static func pack(_ files: [String: Data]) throws -> Data {
        var local = Data()
        var central = Data()
        var entries: [(name: String, offset: UInt32, crc: UInt32, size: UInt32)] = []
        for name in files.keys.sorted() {
            let data = files[name] ?? Data()
            let utf8 = Array(name.utf8)
            let crc = CRC32.hash(data)
            let size = UInt32(data.count)
            let offset = UInt32(local.count)
            local.append(localFileHeader(name: utf8, crc: crc, size: size))
            local.append(data)
            entries.append((name, offset, crc, size))
        }
        let centralOffset = UInt32(local.count)
        for e in entries {
            let utf8 = Array(e.name.utf8)
            central.append(centralDirectoryHeader(name: utf8, crc: e.crc, size: e.size, localOffset: e.offset))
        }
        let centralSize = UInt32(central.count)
        var out = local + central
        out.append(endOfCentralDirectory(entryCount: UInt16(entries.count), centralSize: centralSize, centralOffset: centralOffset))
        return out
    }

    public static func unpack(_ data: Data) throws -> [String: Data] {
        guard let eocd = findEOCD(data) else { throw ZipError.invalidArchive }
        var files: [String: Data] = [:]
        var cursor = Int(eocd.centralOffset)
        for _ in 0..<eocd.entries {
            guard cursor + 46 <= data.count else { throw ZipError.truncated }
            guard le32(data, cursor) == 0x02014b50 else { throw ZipError.invalidArchive }
            let method = le16(data, cursor + 10)
            let crc = le32(data, cursor + 16)
            let compSize = Int(le32(data, cursor + 20))
            let nameLen = Int(le16(data, cursor + 28))
            let extraLen = Int(le16(data, cursor + 30))
            let commentLen = Int(le16(data, cursor + 32))
            let localOffset = Int(le32(data, cursor + 42))
            guard cursor + 46 + nameLen <= data.count else { throw ZipError.truncated }
            let name = String(decoding: data[cursor + 46 ..< cursor + 46 + nameLen], as: UTF8.self)
            cursor += 46 + nameLen + extraLen + commentLen
            if method != 0 { throw ZipError.unsupportedCompression }
            guard localOffset + 30 <= data.count else { throw ZipError.truncated }
            guard le32(data, localOffset) == 0x04034b50 else { throw ZipError.invalidArchive }
            let localNameLen = Int(le16(data, localOffset + 26))
            let localExtra = Int(le16(data, localOffset + 28))
            let dataStart = localOffset + 30 + localNameLen + localExtra
            guard dataStart + compSize <= data.count else { throw ZipError.truncated }
            let payload = Data(data[dataStart ..< dataStart + compSize])
            if CRC32.hash(payload) != crc { throw ZipError.invalidArchive }
            files[name] = payload
        }
        return files
    }

    // MARK: - Headers

    private static func localFileHeader(name: [UInt8], crc: UInt32, size: UInt32) -> Data {
        var d = Data()
        d.appendUInt32(0x04034b50)
        d.appendUInt16(20)
        d.appendUInt16(1 << 11) // UTF-8
        d.appendUInt16(0)       // store
        d.appendUInt16(0); d.appendUInt16(0)
        d.appendUInt32(crc)
        d.appendUInt32(size)
        d.appendUInt32(size)
        d.appendUInt16(UInt16(name.count))
        d.appendUInt16(0)
        d.append(contentsOf: name)
        return d
    }

    private static func centralDirectoryHeader(name: [UInt8], crc: UInt32, size: UInt32, localOffset: UInt32) -> Data {
        var d = Data()
        d.appendUInt32(0x02014b50)
        d.appendUInt16(20)
        d.appendUInt16(20)
        d.appendUInt16(1 << 11)
        d.appendUInt16(0)
        d.appendUInt16(0); d.appendUInt16(0)
        d.appendUInt32(crc)
        d.appendUInt32(size)
        d.appendUInt32(size)
        d.appendUInt16(UInt16(name.count))
        d.appendUInt16(0); d.appendUInt16(0)
        d.appendUInt16(0); d.appendUInt16(0)
        d.appendUInt32(0)
        d.appendUInt32(localOffset)
        d.append(contentsOf: name)
        return d
    }

    private static func endOfCentralDirectory(entryCount: UInt16, centralSize: UInt32, centralOffset: UInt32) -> Data {
        var d = Data()
        d.appendUInt32(0x06054b50)
        d.appendUInt16(0); d.appendUInt16(0)
        d.appendUInt16(entryCount); d.appendUInt16(entryCount)
        d.appendUInt32(centralSize)
        d.appendUInt32(centralOffset)
        d.appendUInt16(0)
        return d
    }

    private struct EOCD { let entries: Int; let centralOffset: UInt32 }

    private static func findEOCD(_ data: Data) -> EOCD? {
        // EOCD is 22 bytes plus an optional comment; search backwards from the end.
        guard data.count >= 22 else { return nil }
        let maxComment = min(65535, data.count - 22)
        for comment in 0...maxComment {
            let off = data.count - 22 - comment
            if le32(data, off) == 0x06054b50, Int(le16(data, off + 20)) == comment {
                return EOCD(entries: Int(le16(data, off + 10)), centralOffset: le32(data, off + 16))
            }
        }
        return nil
    }
}

enum CRC32 {
    private static let table: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
            return c
        }
    }()

    static func hash(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for b in data { crc = table[Int((crc ^ UInt32(b)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }
}

private func le16(_ data: Data, _ offset: Int) -> UInt16 {
    UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
}

private func le32(_ data: Data, _ offset: Int) -> UInt32 {
    UInt32(data[offset]) | (UInt32(data[offset + 1]) << 8) | (UInt32(data[offset + 2]) << 16) | (UInt32(data[offset + 3]) << 24)
}

private extension Data {
    mutating func appendUInt16(_ v: UInt16) {
        append(UInt8(v & 0xFF)); append(UInt8((v >> 8) & 0xFF))
    }
    mutating func appendUInt32(_ v: UInt32) {
        append(UInt8(v & 0xFF)); append(UInt8((v >> 8) & 0xFF))
        append(UInt8((v >> 16) & 0xFF)); append(UInt8((v >> 24) & 0xFF))
    }
}
