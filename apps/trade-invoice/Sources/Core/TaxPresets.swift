import Foundation

/// Ready-made tax rows. Rates are editable on every document; they are a starting point,
/// not tax advice (rates as of 2026; NS HST is 14% since 2025-04-01).
public struct TaxPreset: Identifiable, Equatable, Sendable {
    public var id: String { "\(region)-\(name)-\(ratePercent)" }
    public let region: String      // ISO region code
    public let name: String        // printed on the document
    public let label: String       // shown in the picker
    public let ratePercent: Decimal
    public let compound: Bool

    public func makeLine() -> TaxLine { TaxLine(name: name, ratePercent: ratePercent, compound: compound) }
}

public enum TaxRegion: String, CaseIterable, Sendable {
    case us = "US", gb = "GB", ca = "CA", au = "AU", kr = "KR", other = "ZZ"

    public static func forRegionCode(_ code: String?) -> TaxRegion {
        switch code?.uppercased() {
        case "US", "PR": return .us
        case "GB", "UK", "IM", "JE", "GG": return .gb
        case "CA": return .ca
        case "AU": return .au
        case "KR": return .kr
        default: return .other
        }
    }

    public var currencyCode: String {
        switch self {
        case .us: return "USD"
        case .gb: return "GBP"
        case .ca: return "CAD"
        case .au: return "AUD"
        case .kr: return "KRW"
        case .other: return "USD"
        }
    }

    /// Rows added to every new document. US sales tax depends on the city, so it starts at 0%
    /// and the user types their combined rate once in Settings.
    public var defaultTaxes: [TaxLine] {
        switch self {
        case .us: return [TaxLine(name: "Sales Tax", ratePercent: 0)]
        case .gb: return [TaxLine(name: "VAT", ratePercent: 20)]
        case .ca: return [TaxLine(name: "GST", ratePercent: 5)]
        case .au: return [TaxLine(name: "GST", ratePercent: 10)]
        case .kr: return [TaxLine(name: "VAT", ratePercent: 10)]
        case .other: return []
        }
    }
}

public enum TaxPresets {
    public static let all: [TaxPreset] = [
        TaxPreset(region: "US", name: "Sales Tax", label: "US sales tax (enter your rate)", ratePercent: 0, compound: false),
        TaxPreset(region: "GB", name: "VAT", label: "UK VAT standard 20%", ratePercent: 20, compound: false),
        TaxPreset(region: "GB", name: "VAT", label: "UK VAT reduced 5%", ratePercent: 5, compound: false),
        TaxPreset(region: "GB", name: "VAT", label: "UK VAT zero 0%", ratePercent: 0, compound: false),
        TaxPreset(region: "CA", name: "GST", label: "Canada GST 5%", ratePercent: 5, compound: false),
        TaxPreset(region: "CA", name: "HST", label: "HST 13% (ON)", ratePercent: 13, compound: false),
        TaxPreset(region: "CA", name: "HST", label: "HST 14% (NS)", ratePercent: 14, compound: false),
        TaxPreset(region: "CA", name: "HST", label: "HST 15% (NB, NL, PE)", ratePercent: 15, compound: false),
        TaxPreset(region: "CA", name: "PST", label: "PST 7% (BC, MB)", ratePercent: 7, compound: false),
        TaxPreset(region: "CA", name: "PST", label: "PST 6% (SK)", ratePercent: 6, compound: false),
        TaxPreset(region: "CA", name: "QST", label: "QST 9.975% (QC)", ratePercent: Decimal(string: "9.975")!, compound: false),
        TaxPreset(region: "AU", name: "GST", label: "Australia GST 10%", ratePercent: 10, compound: false),
        TaxPreset(region: "KR", name: "VAT", label: "Korea VAT 10%", ratePercent: 10, compound: false),
    ]

    public static func presets(for region: TaxRegion) -> [TaxPreset] {
        let first = all.filter { $0.region == region.rawValue }
        return first + all.filter { $0.region != region.rawValue }
    }
}

/// Currencies offered in Settings (device currency is added if missing).
public enum Currencies {
    public static let common = ["USD", "CAD", "GBP", "EUR", "AUD", "NZD", "KRW", "JPY", "MXN", "CHF", "SGD"]
}
