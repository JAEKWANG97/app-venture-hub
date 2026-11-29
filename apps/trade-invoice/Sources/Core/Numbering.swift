import Foundation

/// Sequential document numbers per kind: EST-0001, INV-0001 … Never reuses a number,
/// even after deletion, because the counter only moves forward.
public struct DocumentCounters: Codable, Equatable, Sendable {
    public var nextEstimate: Int
    public var nextInvoice: Int

    public init(nextEstimate: Int = 1, nextInvoice: Int = 1) {
        self.nextEstimate = nextEstimate
        self.nextInvoice = nextInvoice
    }

    public static func format(_ kind: DocumentKind, _ n: Int) -> String {
        let digits = String(n)
        let padded = digits.count >= 4 ? digits : String(repeating: "0", count: 4 - digits.count) + digits
        return "\(kind.numberPrefix)-\(padded)"
    }

    /// Returns the next number and advances the counter, skipping any number already used.
    public mutating func take(_ kind: DocumentKind, existing: Set<String> = []) -> String {
        while true {
            let n: Int
            switch kind {
            case .estimate: n = nextEstimate; nextEstimate += 1
            case .invoice: n = nextInvoice; nextInvoice += 1
            }
            let s = Self.format(kind, n)
            if !existing.contains(s) { return s }
        }
    }

    /// Base number with any `-R{n}` suffix stripped (`EST-0007-R2` → `EST-0007`).
    public static func baseNumber(of number: String) -> String {
        guard let range = number.range(of: #"-R[0-9]+$"#, options: .regularExpression) else { return number }
        return String(number[..<range.lowerBound])
    }

    /// Next revision label: `EST-0007` → `EST-0007-R2`, `EST-0007-R2` → `EST-0007-R3`.
    /// Does not advance the main EST/INV counters.
    public static func revision(of number: String, nextRevision: Int) -> String {
        "\(baseNumber(of: number))-R\(nextRevision)"
    }
}
