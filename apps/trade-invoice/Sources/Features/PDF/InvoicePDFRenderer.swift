import UIKit
import InvoiceCore

struct PDFPhoto {
    let image: UIImage
    let caption: String
}

/// Draws an estimate / invoice as a clean, printable PDF (US Letter in the US/CA, A4 elsewhere).
/// Line items paginate; totals, notes and payment instructions follow the last row; job-site
/// photos get their own pages at the end. Everything is rendered on-device.
struct InvoicePDFRenderer {
    let document: Document
    let profile: BusinessProfile
    let client: Client?
    let logo: UIImage?
    let photos: [PDFPhoto]
    let paper: PaperSize

    init(document: Document, profile: BusinessProfile, client: Client?, logo: UIImage?, photos: [PDFPhoto],
         paper: PaperSize = PaperSize.forRegion(Locale.current.region?.identifier)) {
        self.document = document
        self.profile = profile
        self.client = client
        self.logo = logo
        self.photos = photos
        self.paper = paper
    }

    private let margin: CGFloat = 42
    private let footerHeight: CGFloat = 28
    private var pageSize: CGSize { CGSize(width: paper.points.width, height: paper.points.height) }
    private var contentWidth: CGFloat { pageSize.width - margin * 2 }

    private let ink = UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1)
    private let muted = UIColor(red: 0.42, green: 0.45, blue: 0.50, alpha: 1)
    private let accent = UIColor(red: 0.93, green: 0.42, blue: 0.10, alpha: 1)
    private let rule = UIColor(white: 0.86, alpha: 1)

    // Column widths
    private var qtyWidth: CGFloat { 56 }
    private var priceWidth: CGFloat { 92 }
    private var amountWidth: CGFloat { 96 }
    private var descWidth: CGFloat { contentWidth - qtyWidth - priceWidth - amountWidth }

    private func money(_ v: Decimal) -> String { CurrencyFormatter(currencyCode: document.currencyCode).string(v) }
    private func dateText(_ d: Date) -> String { d.formatted(date: .long, time: .omitted) }

    private func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont { .systemFont(ofSize: size, weight: weight) }

    private func attrs(_ font: UIFont, _ color: UIColor, align: NSTextAlignment = .left) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.lineBreakMode = .byWordWrapping
        return [.font: font, .foregroundColor: color, .paragraphStyle: p]
    }

    private func height(_ text: String, _ attributes: [NSAttributedString.Key: Any], width: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let r = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
        return ceil(r.height)
    }

    @discardableResult
    private func draw(_ text: String, _ attributes: [NSAttributedString.Key: Any], x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let h = height(text, attributes, width: width)
        (text as NSString).draw(with: CGRect(x: x, y: y, width: width, height: h),
                                options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
        return h
    }

    // MARK: - Measurements

    private var itemTitleAttrs: [NSAttributedString.Key: Any] { attrs(font(10.5, .medium), ink) }
    private var itemDetailAttrs: [NSAttributedString.Key: Any] { attrs(font(9), muted) }
    private var cellAttrs: [NSAttributedString.Key: Any] { attrs(font(10.5), ink, align: .right) }

    private func rowHeight(_ item: LineItem) -> CGFloat {
        let title = height(item.title.isEmpty ? " " : item.title, itemTitleAttrs, width: descWidth - 8)
        let detail = item.detail.isEmpty ? 0 : height(item.detail, itemDetailAttrs, width: descWidth - 8) + 2
        return title + detail + 12
    }

    private var tableHeaderHeight: CGFloat { 24 }

    private var totalsLines: [(String, String, Bool)] {
        let t = document.totals
        var lines: [(String, String, Bool)] = [(String(localized: "Subtotal"), money(t.subtotal), false)]
        if t.discount > 0 {
            var label = String(localized: "Discount")
            if case .percent(let p) = document.discount { label += " " + NumberText.string(p) + "%" }
            lines.append((label, "−" + money(t.discount), false))
        }
        for tax in t.taxes {
            lines.append(("\(tax.line.name) \(NumberText.string(tax.line.ratePercent))%", money(tax.amount), false))
        }
        lines.append((document.kind == .invoice ? String(localized: "Amount Due") : String(localized: "Estimate Total"), money(t.total), true))
        return lines
    }

    private var notesBlocks: [(String, String)] {
        var blocks: [(String, String)] = []
        let notes = document.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty { blocks.append((String(localized: "Notes"), notes)) }
        let pay = profile.paymentInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if document.kind == .invoice, !pay.isEmpty { blocks.append((String(localized: "Payment"), pay)) }
        if document.kind == .estimate {
            blocks.append((String(localized: "Acceptance"), String(localized: "Signature: ______________________   Date: __________")))
        }
        return blocks
    }

    private var totalsBlockHeight: CGFloat {
        var h: CGFloat = 14 + CGFloat(totalsLines.count) * 19 + 8
        for (_, body) in notesBlocks {
            h += 14 + 14 + height(body, attrs(font(9.5), ink), width: contentWidth)
        }
        return h
    }

    // MARK: - Render

    func render() -> Data {
        let bounds = CGRect(origin: .zero, size: pageSize)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "\(document.number) \(client?.name ?? "")",
            kCGPDFContextCreator as String: "QuoteRight",
            kCGPDFContextAuthor as String: profile.businessName,
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: bounds, format: format)

        let headerBottom = measureHeader()
        let rows = document.items.map { Double(rowHeight($0)) }
        let firstSpace = Double(pageSize.height - margin - footerHeight - headerBottom - tableHeaderHeight)
        let otherSpace = Double(pageSize.height - margin * 2 - footerHeight - tableHeaderHeight)
        let pagination = PDFPagination.pages(rowHeights: rows, firstPageSpace: max(firstSpace, 100),
                                             otherPageSpace: max(otherSpace, 100), totalsHeight: Double(totalsBlockHeight))
        let photoPages = photos.isEmpty ? 0 : (photos.count + 1) / 2
        let pageCount = pagination.pages.count + (pagination.totalsOnNewPage ? 1 : 0) + photoPages

        return renderer.pdfData { ctx in
            var pageNumber = 0
            for (index, range) in pagination.pages.enumerated() {
                ctx.beginPage()
                pageNumber += 1
                var y: CGFloat = margin
                if index == 0 { y = drawHeader() }
                y = drawTableHeader(y: y)
                for i in range { y = drawRow(document.items[i], y: y) }
                if index == pagination.pages.count - 1 && !pagination.totalsOnNewPage {
                    drawTotals(y: y + 4)
                }
                drawFooter(page: pageNumber, of: pageCount)
            }
            if pagination.totalsOnNewPage {
                ctx.beginPage()
                pageNumber += 1
                drawTotals(y: margin)
                drawFooter(page: pageNumber, of: pageCount)
            }
            if !photos.isEmpty {
                for chunkStart in stride(from: 0, to: photos.count, by: 2) {
                    ctx.beginPage()
                    pageNumber += 1
                    drawPhotos(Array(photos[chunkStart..<min(chunkStart + 2, photos.count)]), first: chunkStart == 0)
                    drawFooter(page: pageNumber, of: pageCount)
                }
            }
        }
    }

    // MARK: - Header

    private func businessLines() -> [String] {
        [profile.ownerName, profile.address, profile.phone, profile.email, profile.website, profile.registrationNumber]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func clientLines() -> [String] {
        guard let client else { return [] }
        return [client.address, client.phone, client.email]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private var leftColumnWidth: CGFloat { contentWidth * 0.58 }

    private func metaRows() -> [(String, String)] {
        var rows: [(String, String)] = [(String(localized: "Number"), document.number),
                                        (String(localized: "Date"), dateText(document.issueDate))]
        if let due = document.dueDate { rows.append((Labels.dueLabel(document.kind), dateText(due))) }
        return rows
    }

    private func measureHeader() -> CGFloat {
        var left: CGFloat = margin
        if let logo, logo.size.height > 0 { left += min(56, logo.size.height) + 8 }
        left += height(profile.businessName.isEmpty ? " " : profile.businessName, attrs(font(16, .bold), ink), width: leftColumnWidth)
        left += height(businessLines().joined(separator: "\n"), attrs(font(9.5), muted), width: leftColumnWidth) + 4
        let right = margin + 30 + CGFloat(metaRows().count) * 15
        var y = max(left, right) + 18
        y += 14
        let clientH = height(client?.name ?? "—", attrs(font(11.5, .semibold), ink), width: contentWidth / 2)
            + height(clientLines().joined(separator: "\n"), attrs(font(9.5), muted), width: contentWidth / 2)
        let titleH = document.title.isEmpty ? 0 : height(document.title, attrs(font(11.5, .semibold), ink), width: contentWidth / 2)
        y += max(clientH, titleH)
        return y + 22
    }

    private func drawHeader() -> CGFloat {
        accent.setFill()
        UIRectFill(CGRect(x: 0, y: 0, width: pageSize.width, height: 6))

        var left: CGFloat = margin
        if let logo, logo.size.height > 0 {
            let h = min(56, logo.size.height)
            let w = min(leftColumnWidth, logo.size.width * h / logo.size.height)
            logo.draw(in: CGRect(x: margin, y: left, width: w, height: h))
            left += h + 8
        }
        left += draw(profile.businessName.isEmpty ? " " : profile.businessName, attrs(font(16, .bold), ink), x: margin, y: left, width: leftColumnWidth)
        left += draw(businessLines().joined(separator: "\n"), attrs(font(9.5), muted), x: margin, y: left + 2, width: leftColumnWidth) + 4

        let rightX = margin + leftColumnWidth
        let rightW = contentWidth - leftColumnWidth
        draw(Labels.pdfTitle(document.kind), attrs(font(22, .heavy), accent, align: .right), x: rightX, y: margin - 2, width: rightW)
        var ry = margin + 30
        for (label, value) in metaRows() {
            draw(label, attrs(font(9), muted), x: rightX, y: ry, width: rightW / 2)
            draw(value, attrs(font(9.5, .medium), ink, align: .right), x: rightX + rightW * 0.3, y: ry, width: rightW * 0.7)
            ry += 15
        }
        if document.kind == .invoice && document.status == .paid {
            drawStamp(String(localized: "PAID"), center: CGPoint(x: rightX + rightW / 2, y: ry + 16))
        }

        var y = max(left, ry) + 18
        let billTo = document.kind == .invoice ? String(localized: "BILL TO") : String(localized: "PREPARED FOR")
        draw(billTo, attrs(font(8.5, .bold), muted), x: margin, y: y, width: contentWidth / 2)
        if !document.title.isEmpty {
            draw(String(localized: "JOB"), attrs(font(8.5, .bold), muted), x: margin + contentWidth / 2, y: y, width: contentWidth / 2)
        }
        y += 14
        let blockTop = y
        let titleH = document.title.isEmpty ? 0 : draw(document.title, attrs(font(11.5, .semibold), ink), x: margin + contentWidth / 2, y: y, width: contentWidth / 2)
        y += draw(client?.name ?? "—", attrs(font(11.5, .semibold), ink), x: margin, y: y, width: contentWidth / 2)
        y += draw(clientLines().joined(separator: "\n"), attrs(font(9.5), muted), x: margin, y: y, width: contentWidth / 2)
        y = max(y, blockTop + titleH)
        return y + 22
    }

    private func drawStamp(_ text: String, center: CGPoint) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: -0.18)
        let a = attrs(font(20, .heavy), UIColor.systemGreen, align: .center)
        let size = (text as NSString).size(withAttributes: a)
        let box = CGRect(x: -size.width / 2 - 10, y: -size.height / 2 - 3, width: size.width + 20, height: size.height + 6)
        UIColor.systemGreen.setStroke()
        let path = UIBezierPath(roundedRect: box, cornerRadius: 5)
        path.lineWidth = 2
        path.stroke()
        (text as NSString).draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height), withAttributes: a)
        ctx.restoreGState()
    }

    // MARK: - Table

    private func drawTableHeader(y: CGFloat) -> CGFloat {
        UIColor(white: 0.95, alpha: 1).setFill()
        UIRectFill(CGRect(x: margin, y: y, width: contentWidth, height: tableHeaderHeight))
        let a = attrs(font(8.5, .bold), muted)
        let ar = attrs(font(8.5, .bold), muted, align: .right)
        let ty = y + 7
        draw(String(localized: "DESCRIPTION"), a, x: margin + 8, y: ty, width: descWidth - 8)
        draw(String(localized: "QTY"), ar, x: margin + descWidth, y: ty, width: qtyWidth)
        draw(String(localized: "PRICE"), ar, x: margin + descWidth + qtyWidth, y: ty, width: priceWidth)
        draw(String(localized: "AMOUNT"), ar, x: margin + descWidth + qtyWidth + priceWidth, y: ty, width: amountWidth - 8)
        return y + tableHeaderHeight
    }

    private func drawRow(_ item: LineItem, y: CGFloat) -> CGFloat {
        let h = rowHeight(item)
        let top = y + 6
        let th = draw(item.title.isEmpty ? " " : item.title, itemTitleAttrs, x: margin + 8, y: top, width: descWidth - 8)
        if !item.detail.isEmpty { draw(item.detail, itemDetailAttrs, x: margin + 8, y: top + th + 2, width: descWidth - 8) }
        var qty = NumberText.string(item.quantity)
        if !item.unit.isEmpty { qty += " " + item.unit }
        draw(qty, cellAttrs, x: margin + descWidth, y: top, width: qtyWidth)
        draw(money(item.unitPrice), cellAttrs, x: margin + descWidth + qtyWidth, y: top, width: priceWidth)
        draw(money(document.totals.lineTotal(item)), attrs(font(10.5, .medium), ink, align: .right),
             x: margin + descWidth + qtyWidth + priceWidth, y: top, width: amountWidth - 8)
        rule.setFill()
        UIRectFill(CGRect(x: margin, y: y + h - 0.5, width: contentWidth, height: 0.5))
        return y + h
    }

    // MARK: - Totals, notes

    private func drawTotals(y start: CGFloat) {
        var y = start + 10
        let labelX = margin + contentWidth * 0.5
        let w = contentWidth * 0.5
        for (label, value, bold) in totalsLines {
            if bold {
                accent.setFill()
                UIRectFill(CGRect(x: labelX, y: y - 3, width: w, height: 1.5))
                y += 4
            }
            draw(label, attrs(font(bold ? 12 : 10, bold ? .bold : .regular), bold ? ink : muted), x: labelX, y: y, width: w * 0.55)
            draw(value, attrs(font(bold ? 13 : 10.5, bold ? .bold : .medium), ink, align: .right), x: labelX + w * 0.4, y: y, width: w * 0.6)
            y += 19
        }
        if document.items.contains(where: { !$0.taxable }) && !document.taxes.isEmpty {
            draw(String(localized: "Some items are not taxed."), attrs(font(8), muted), x: margin, y: start + 10, width: contentWidth * 0.45)
        }
        y += 8
        for (title, body) in notesBlocks {
            y += 14
            draw(title.uppercased(), attrs(font(8.5, .bold), muted), x: margin, y: y, width: contentWidth)
            y += 14
            y += draw(body, attrs(font(9.5), ink), x: margin, y: y, width: contentWidth)
        }
    }

    // MARK: - Photos & footer

    private func drawPhotos(_ chunk: [PDFPhoto], first: Bool) {
        var y = margin
        if first {
            y += draw(String(localized: "JOB-SITE PHOTOS"), attrs(font(10, .bold), muted), x: margin, y: y, width: contentWidth) + 10
        }
        let gap: CGFloat = 16
        let captionH: CGFloat = 28
        let available = pageSize.height - y - margin - footerHeight
        let cellH = chunk.count <= 1 ? available : (available - gap) / 2
        for (i, photo) in chunk.enumerated() {
            let cell = CGRect(x: margin, y: y + CGFloat(i) * (cellH + gap), width: contentWidth, height: cellH)
            let s = photo.image.size
            guard s.width > 0, s.height > 0 else { continue }
            let captionSpace: CGFloat = photo.caption.isEmpty ? 0 : captionH
            let box = CGRect(x: cell.minX, y: cell.minY, width: cell.width, height: cell.height - captionSpace)
            let scale = min(box.width / s.width, box.height / s.height)
            let drawn = CGSize(width: s.width * scale, height: s.height * scale)
            let imageRect = CGRect(x: box.midX - drawn.width / 2, y: box.minY, width: drawn.width, height: drawn.height)
            photo.image.draw(in: imageRect)
            if !photo.caption.isEmpty {
                draw(photo.caption, attrs(font(10, .medium), ink, align: .center),
                     x: margin, y: imageRect.maxY + 6, width: contentWidth)
            }
        }
    }

    private func drawFooter(page: Int, of total: Int) {
        let y = pageSize.height - margin + 6
        rule.setFill()
        UIRectFill(CGRect(x: margin, y: y - 8, width: contentWidth, height: 0.5))
        let left = [profile.businessName, document.number].filter { !$0.isEmpty }.joined(separator: " · ")
        draw(left, attrs(font(8), muted), x: margin, y: y, width: contentWidth * 0.7)
        draw(String(localized: "Page \(page) of \(total)"), attrs(font(8), muted, align: .right), x: margin + contentWidth * 0.5, y: y, width: contentWidth * 0.5)
    }
}
