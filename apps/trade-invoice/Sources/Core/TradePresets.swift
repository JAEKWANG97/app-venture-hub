import Foundation

/// The five launch trades. Preset titles/units are English source strings; the app localizes
/// them through the String Catalog (`scripts/extract_strings.py` reads the `item(` calls below).
public enum Trade: String, Codable, CaseIterable, Identifiable, Sendable {
    case handyman, plumber, electrician, landscaper, cleaner

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .handyman: return "Handyman"
        case .plumber: return "Plumbing"
        case .electrician: return "Electrical"
        case .landscaper: return "Landscaping"
        case .cleaner: return "Cleaning"
        }
    }

    public var symbolName: String {
        switch self {
        case .handyman: return "hammer.fill"
        case .plumber: return "drop.fill"
        case .electrician: return "bolt.fill"
        case .landscaper: return "leaf.fill"
        case .cleaner: return "sparkles"
        }
    }
}

/// A ready-made line. `unitPriceUSD` is a typical US starting price; for other currencies the
/// price starts empty (0) so nobody sends a dollar figure in pounds or won by mistake.
public struct PresetItem: Identifiable, Equatable, Sendable {
    public var id: String { title }
    public let title: String
    public let unit: String
    public let unitPriceUSD: Decimal
    public let taxable: Bool

    public func makeLine(currencyCode: String, localizedTitle: String? = nil, localizedUnit: String? = nil) -> LineItem {
        LineItem(title: localizedTitle ?? title, quantity: 1, unit: localizedUnit ?? unit,
                 unitPrice: currencyCode == "USD" ? unitPriceUSD : 0, taxable: taxable)
    }
}

private func item(_ title: String, _ unit: String, _ price: Decimal, taxable: Bool = true) -> PresetItem {
    PresetItem(title: title, unit: unit, unitPriceUSD: price, taxable: taxable)
}

public enum TradePresets {
    public static func items(for trade: Trade) -> [PresetItem] {
        switch trade {
        case .handyman:
            return [
                item("Labor", "hr", 75, taxable: false),
                item("Service call / trip charge", "ea", 65, taxable: false),
                item("Drywall patch & paint", "ea", 150),
                item("TV wall mount", "ea", 120),
                item("Furniture assembly", "hr", 60, taxable: false),
                item("Door adjustment / repair", "ea", 95),
                item("Materials", "lot", 0),
            ]
        case .plumber:
            return [
                item("Labor", "hr", 110, taxable: false),
                item("Service call / trip charge", "ea", 89, taxable: false),
                item("Drain cleaning", "ea", 175),
                item("Faucet replacement", "ea", 220),
                item("Toilet repair", "ea", 180),
                item("Water heater install", "ea", 1450),
                item("Parts & materials", "lot", 0),
            ]
        case .electrician:
            return [
                item("Labor", "hr", 105, taxable: false),
                item("Service call / trip charge", "ea", 95, taxable: false),
                item("Outlet / switch replacement", "ea", 85),
                item("Light fixture install", "ea", 150),
                item("Ceiling fan install", "ea", 225),
                item("GFCI outlet install", "ea", 140),
                item("Panel inspection", "ea", 195, taxable: false),
            ]
        case .landscaper:
            return [
                item("Lawn mowing", "visit", 55, taxable: false),
                item("Hedge trimming", "hr", 60, taxable: false),
                item("Mulch installed", "cu yd", 85),
                item("Leaf cleanup", "hr", 65, taxable: false),
                item("Sod installed", "sq ft", Decimal(string: "1.75")!),
                item("Yard waste haul-away", "load", 120),
            ]
        case .cleaner:
            return [
                item("Standard clean", "visit", 140, taxable: false),
                item("Deep clean", "visit", 280, taxable: false),
                item("Move-out clean", "visit", 350, taxable: false),
                item("Inside oven", "ea", 35, taxable: false),
                item("Inside fridge", "ea", 30, taxable: false),
                item("Window cleaning", "window", 8, taxable: false),
                item("Cleaning supplies", "lot", 0),
            ]
        }
    }
}
