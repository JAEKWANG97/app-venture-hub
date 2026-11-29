import Foundation

/// The money math for one document. Rules (all amounts rounded to the currency minor unit):
/// 1. line total = round(quantity × unit price)
/// 2. subtotal = Σ line totals
/// 3. discount = round(subtotal × p / 100) for a percentage, or the fixed amount, capped to the subtotal
/// 4. the discount is shared between taxable and non-taxable lines in proportion to their value,
///    so taxable base = taxable subtotal − round(discount × taxable subtotal / subtotal)
/// 5. each non-compound tax = round(taxable base × rate / 100)
///    each compound tax = round((taxable base + every tax row above it) × rate / 100)
/// 6. total = subtotal − discount + Σ taxes
/// Tax is rounded per tax row on the document total (not per line), as US/UK/CA/AU invoices do.
public struct DocumentTotals: Equatable, Sendable {
    public struct TaxAmount: Equatable, Sendable {
        public let line: TaxLine
        public let base: Decimal
        public let amount: Decimal
    }

    public let currencyCode: String
    public let lineTotals: [UUID: Decimal]
    public let subtotal: Decimal
    public let taxableSubtotal: Decimal
    public let discount: Decimal
    public let taxableBase: Decimal
    public let taxes: [TaxAmount]
    public let total: Decimal

    public var taxTotal: Decimal { taxes.reduce(0) { $0 + $1.amount } }

    public init(items: [LineItem], discount: Discount, taxes: [TaxLine], currencyCode: String) {
        self.currencyCode = currencyCode
        let scale = Money.minorUnits(for: currencyCode)
        func r(_ v: Decimal) -> Decimal { Money.round(v, scale: scale) }

        var lineTotals: [UUID: Decimal] = [:]
        var subtotal: Decimal = 0
        var taxable: Decimal = 0
        for item in items {
            let t = r(item.quantity * item.unitPrice)
            lineTotals[item.id] = t
            subtotal += t
            if item.taxable { taxable += t }
        }
        self.lineTotals = lineTotals
        self.subtotal = subtotal
        self.taxableSubtotal = taxable

        var d: Decimal
        switch discount {
        case .none: d = 0
        case .percent(let p): d = r(subtotal * min(max(p, 0), 100) / 100)
        case .amount(let a): d = r(max(a, 0))
        }
        if subtotal <= 0 { d = 0 } else if d > subtotal { d = subtotal }
        self.discount = d

        let taxableDiscount: Decimal = (subtotal > 0 && d > 0) ? r(d * taxable / subtotal) : 0
        let base = max(taxable - taxableDiscount, 0)
        self.taxableBase = base

        var amounts: [TaxAmount] = []
        var running: Decimal = 0
        for line in taxes {
            let rate = max(line.ratePercent, 0)
            let lineBase = line.compound ? base + running : base
            let amount = r(lineBase * rate / 100)
            amounts.append(TaxAmount(line: line, base: lineBase, amount: amount))
            running += amount
        }
        self.taxes = amounts
        self.total = subtotal - d + running
    }

    public init(document: Document) {
        self.init(items: document.items, discount: document.discount, taxes: document.taxes, currencyCode: document.currencyCode)
    }

    public func lineTotal(_ item: LineItem) -> Decimal { lineTotals[item.id] ?? 0 }
}
