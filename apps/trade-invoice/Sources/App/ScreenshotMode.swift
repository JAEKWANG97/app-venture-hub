import Foundation
import SwiftUI
import UIKit
import InvoiceCore

/// Deterministic demo scenes for App Store screenshots (Simulator, **Debug builds only**).
///
/// Launch with `-screenshotScene <name>`; see `scripts/capture_screenshots.sh`.
/// In Release builds `scene` is always `nil`, so none of this can be triggered.
enum ScreenshotScene: String, CaseIterable {
    // App Store set
    case documents, estimate, presets, voice, markup, payments, signature, pdf, backup, paywall
    // Full-app captures (plus the App Store scenes above)
    case clients, clientDetail
    case settings, profile, paymentMethods
    case invoiceDraft, invoiceSigned, invoicePaid, invoiceOverdue, estimateSigned
    case itemEditor, recordPayment
    case pdfPage2, share
    case quota
}

enum ScreenshotMode {
    static var scene: ScreenshotScene? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "screenshotScene").flatMap(ScreenshotScene.init(rawValue:))
        #else
        nil
        #endif
    }

    @MainActor static var featuredEstimateID: UUID?
    @MainActor static var featuredInvoiceID: UUID?
    @MainActor static var featuredPaidID: UUID?
    @MainActor static var featuredOverdueID: UUID?
    @MainActor static var featuredDraftInvoiceID: UUID?
    @MainActor static var featuredSignedEstimateID: UUID?
    @MainActor static var featuredClientID: UUID?

    /// Tab to select when a scene launches.
    static var tabIndex: Int {
        switch scene {
        case .clients, .clientDetail: return 1
        case .settings, .profile, .paymentMethods, .backup: return 2
        default: return 0
        }
    }

    @MainActor
    static var documentToOpen: UUID? {
        switch scene {
        case .estimate, .presets, .voice, .markup, .itemEditor: return featuredEstimateID
        case .estimateSigned: return featuredSignedEstimateID
        case .payments, .signature, .pdf, .pdfPage2, .share, .recordPayment, .invoiceSigned: return featuredInvoiceID
        case .invoiceDraft: return featuredDraftInvoiceID
        case .invoicePaid: return featuredPaidID
        case .invoiceOverdue: return featuredOverdueID
        default: return nil
        }
    }

    static var showsPaywall: Bool { scene == .paywall || scene == .quota }
    static var exhaustsQuota: Bool { scene == .quota }
    static var pdfPageIndex: Int { scene == .pdfPage2 ? 1 : 0 }
    static var presentsShare: Bool { scene == .share }

    private static var isKorean: Bool { Locale.current.language.languageCode?.identifier == "ko" }

    /// Resets persisted state so every capture starts the same. Runs before stores exist.
    @MainActor
    static func prepare() {
        guard scene != nil else { return }
        UserDefaults.standard.removeObject(forKey: "store.cachedIsPro")
        try? FileManager.default.removeItem(at: LibraryStore.defaultFolder)
    }

    @MainActor
    static func seed(_ store: LibraryStore) {
        guard let scene else { return }
        store.removeAllFiles()
        let ko = isKorean
        let currency = ko ? "KRW" : "USD"
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        func day(_ offset: Int) -> Date { cal.date(byAdding: .day, value: offset, to: today)! }
        func price(_ usd: String, _ krw: String) -> Decimal { Decimal(string: ko ? krw : usd, locale: Locale(identifier: "en_US_POSIX"))! }
        let tax = ko ? TaxLine(name: String(localized: "VAT"), ratePercent: 10)
                     : TaxLine(name: String(localized: "Sales Tax"), ratePercent: Decimal(string: "8.25")!)

        var profile = BusinessProfile(
            businessName: String(localized: "Rivera Plumbing & Repair"),
            ownerName: String(localized: "Daniel Rivera"),
            phone: ko ? "010-5555-0148" : "(512) 555-0148",
            email: ko ? "baruen@seolbi.kr" : "daniel@riveraplumbing.com",
            address: String(localized: "2210 S Lamar Blvd, Austin, TX 78704"),
            registrationNumber: String(localized: "Master Plumber License M-41827"),
            paymentInstructions: String(localized: "Zelle (512) 555-0148 · Checks payable to Rivera Plumbing"),
            defaultNotes: String(localized: "1-year warranty on labor. Thank you for your business!"),
            currencyCode: currency, paymentTermsDays: 14, estimateValidDays: 30, defaultTaxes: [tax], trade: .plumber,
            paymentMethods: [
                SavedPaymentMethod(kind: .venmo, value: "rivera-plumbing"),
                SavedPaymentMethod(kind: .paypal, value: "riveraplumbing"),
                SavedPaymentMethod(kind: .cashApp, value: "RiveraPlumb"),
                SavedPaymentMethod(kind: .zelle, value: "(512) 555-0148"),
            ])
        profile.logoFileName = store.saveImage(demoLogo(), maxSide: 600, png: true)

        let clients = [
            Client(name: String(localized: "Johnson Residence"), email: "mjohnson@mail.com", phone: "(512) 555-0193", address: String(localized: "418 Elm Ridge Dr, Austin, TX")),
            Client(name: String(localized: "Patel Family"), phone: "(512) 555-0124", address: String(localized: "77 Barton Hills Ln, Austin, TX")),
            Client(name: String(localized: "Oak Street Café"), phone: "(512) 555-0101", address: String(localized: "1200 Oak St, Austin, TX")),
            Client(name: String(localized: "Miller Property Mgmt"), email: "ap@millerpm.com", address: String(localized: "Unit 4B, 900 Riverside Dr")),
            Client(name: String(localized: "Garcia Home"), address: String(localized: "35 Mesa Verde Ct, Austin, TX")),
            Client(name: String(localized: "Chen Residence"), address: String(localized: "5 Shoal Creek Blvd, Austin, TX")),
        ]

        let originalA = demoJobPhoto(variant: 0)
        let originalB = demoJobPhoto(variant: 1)
        let marksA = demoMarks(korean: ko)
        let markedA = PhotoMarkupRenderer.composite(original: originalA, marks: marksA)
        let photoA = store.saveImage(originalA)
        let photoAMark = store.saveImage(markedA, maxSide: 2000)
        let photoB = store.saveImage(originalB)
        let captionA = String(localized: "Replace shut-off valve")
        let jobPhotoA = photoA.map {
            JobPhoto(originalFileName: $0, markedUpFileName: photoAMark, caption: captionA, marks: marksA)
        }
        let jobPhotoB = photoB.map { JobPhoto(originalFileName: $0, caption: String(localized: "New 50 gal water heater")) }
        let jobPhotosBoth = [jobPhotoA, jobPhotoB].compactMap { $0 }
        let jobPhotosInvoice = jobPhotosBoth

        func line(_ title: String, _ q: String, _ unit: String, _ usd: String, _ krw: String, taxable: Bool = true, detail: String = "") -> LineItem {
            LineItem(title: Labels.preset(title), detail: detail, quantity: Decimal(string: q)!, unit: Labels.preset(unit), unitPrice: price(usd, krw), taxable: taxable)
        }

        var docs: [Document] = []
        let estimate = Document(kind: .estimate, number: "EST-0007", clientID: clients[1].id, title: String(localized: "Water heater replacement"),
                                issueDate: day(0), dueDate: day(30),
                                items: [line("Water heater install", "1", "ea", "1450", "1350000", detail: String(localized: "50 gal gas, 6-year tank warranty")),
                                        line("Labor", "3", "hr", "110", "60000", taxable: false),
                                        line("Parts & materials", "1", "lot", "185", "150000"),
                                        line("Yard waste haul-away", "1", "load", "120", "80000")],
                                discount: .percent(5), taxes: [tax], notes: profile.defaultNotes, status: .draft, currencyCode: currency,
                                photos: jobPhotosBoth)
        var invoice = Document(kind: .invoice, number: "INV-0006", clientID: clients[0].id, title: String(localized: "Kitchen faucet replacement"),
                               issueDate: day(-5), dueDate: day(9),
                               items: [line("Service call / trip charge", "1", "ea", "89", "50000", taxable: false),
                                       line("Faucet replacement", "1", "ea", "220", "180000", detail: String(localized: "Pull-down kitchen faucet, chrome")),
                                       line("Labor", "1.5", "hr", "110", "60000", taxable: false),
                                       line("Parts & materials", "1", "lot", "64.50", "35000")],
                               taxes: [tax], notes: profile.defaultNotes, status: .sent, currencyCode: currency,
                               photos: jobPhotosInvoice, sentDate: day(-5))
        let deposit = price("89", "50000")
        try? invoice.addPayment(PaymentRecord(date: day(-5), amount: deposit, method: "Venmo", note: String(localized: "Trip charge deposit"), isDeposit: true))
        let sigFile = store.saveImage(demoSignature(), maxSide: 1200, png: true)
        if let sigFile {
            invoice.applySignature(DocumentSignature(imageFileName: sigFile, printedName: String(localized: "A. Johnson"), signedAt: day(-5)))
        }
        let overdue = Document(kind: .invoice, number: "INV-0005", clientID: clients[2].id, title: String(localized: "Grease trap & drain cleaning"),
                             issueDate: day(-30), dueDate: day(-16),
                             items: [line("Drain cleaning", "2", "ea", "175", "150000"), line("Labor", "2", "hr", "110", "60000", taxable: false)],
                             taxes: [tax], status: .sent, currencyCode: currency, sentDate: day(-30))

        var signedEstimate = Document(kind: .estimate, number: "EST-0006", clientID: clients[4].id, title: String(localized: "Bathroom rough-in"),
                             issueDate: day(-3), dueDate: day(27),
                             items: [line("Labor", "16", "hr", "110", "60000", taxable: false), line("Parts & materials", "1", "lot", "940", "850000")],
                             taxes: [tax], status: .sent, currencyCode: currency, sentDate: day(-3))
        if let sigFile {
            signedEstimate.applySignature(DocumentSignature(imageFileName: sigFile, printedName: String(localized: "A. Johnson"), signedAt: day(-3)))
        }

        var paid = Document(kind: .invoice, number: "INV-0004", clientID: clients[3].id, title: String(localized: "Unit 4B leak repair"),
                             issueDate: day(-12), dueDate: day(2),
                             items: [line("Toilet repair", "1", "ea", "180", "120000"), line("Labor", "1", "hr", "110", "60000", taxable: false)],
                             taxes: [tax], status: .sent, currencyCode: currency, sentDate: day(-12))
        try? paid.addPayment(PaymentRecord(date: day(-4), amount: paid.totals.total, method: "Zelle"))

        let draftInvoice = Document(kind: .invoice, number: "INV-0007", clientID: clients[1].id, title: String(localized: "Water heater replacement"),
                                    issueDate: day(0), dueDate: day(14),
                                    items: [line("Water heater install", "1", "ea", "1450", "1350000", detail: String(localized: "50 gal gas, 6-year tank warranty")),
                                            line("Labor", "3", "hr", "110", "60000", taxable: false)],
                                    taxes: [tax], notes: profile.defaultNotes, status: .draft, currencyCode: currency)

        // Keep the visible library consistent with the free-tier banner:
        // 3 documents used / 2 of 5 left, except the quota-reached paywall (5 used).
        // Scene-specific docs swap into the 3-slot set so paid / signed / draft invoice
        // screenshots still work without inflating the documents list.
        switch scene {
        case .invoicePaid:
            docs = [paid, invoice, overdue]
        case .estimateSigned:
            docs = [signedEstimate, invoice, overdue]
        case .invoiceDraft:
            docs = [draftInvoice, invoice, overdue]
        default:
            if exhaustsQuota {
                docs = [estimate, invoice, overdue, paid, signedEstimate]
            } else {
                docs = [estimate, invoice, overdue]
            }
        }

        let used = exhaustsQuota ? 5 : docs.count
        let library = Library(profile: profile, clients: clients, documents: docs,
                              counters: DocumentCounters(nextEstimate: 8, nextInvoice: 8), freeDocumentsUsed: used)
        store.replaceAll(with: library)
        featuredEstimateID = estimate.id
        featuredInvoiceID = invoice.id
        featuredPaidID = paid.id
        featuredOverdueID = overdue.id
        featuredDraftInvoiceID = draftInvoice.id
        featuredSignedEstimateID = signedEstimate.id
        featuredClientID = clients[0].id
    }

    // MARK: - Generated artwork (no bundled photos needed)

    private static func demoMarks(korean: Bool) -> [PhotoMark] {
        let label = korean ? "스톱밸브 교체" : "Replace shut-off"
        return [
            PhotoMark(kind: .arrow,
                      points: [PhotoPoint(0.14, 0.22), PhotoPoint(0.26, 0.38)],
                      lineWidth: 0.012),
            PhotoMark(kind: .circle,
                      points: [PhotoPoint(0.275, 0.40), PhotoPoint(0.36, 0.40)],
                      lineWidth: 0.010),
            PhotoMark(kind: .text,
                      points: [PhotoPoint(0.38, 0.20)],
                      lineWidth: 0.010,
                      text: label),
        ]
    }

    private static func demoSignature() -> UIImage {
        let size = CGSize(width: 600, height: 220)
        let strokes = SignaturePadView.demoJohnsonStrokes.map { stroke in
            stroke.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
        }
        return SignatureCanvas.render(strokes: strokes, size: size) ?? UIImage()
    }

    private static func demoLogo() -> UIImage {
        let size = CGSize(width: 360, height: 360)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(red: 0.13, green: 0.17, blue: 0.24, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 80).fill()
            UIColor(red: 0.93, green: 0.42, blue: 0.10, alpha: 1).setFill()
            UIBezierPath(ovalIn: CGRect(x: 60, y: 60, width: 240, height: 240)).fill()
            let config = UIImage.SymbolConfiguration(pointSize: 150, weight: .bold)
            if let wrench = UIImage(systemName: "wrench.adjustable.fill", withConfiguration: config)?.withTintColor(.white, renderingMode: .alwaysOriginal) {
                let s = wrench.size
                wrench.draw(in: CGRect(x: (size.width - s.width) / 2, y: (size.height - s.height) / 2, width: s.width, height: s.height))
            }
            _ = ctx
        }
    }

    /// Variant 0 is a landscape "under the sink" photo; variant 1 is a portrait water heater.
    private static func demoJobPhoto(variant: Int) -> UIImage {
        let size = variant == 0 ? CGSize(width: 1200, height: 900) : CGSize(width: 900, height: 1200)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let c = ctx.cgContext
            let wall = variant == 0 ? UIColor(red: 0.86, green: 0.84, blue: 0.80, alpha: 1) : UIColor(red: 0.78, green: 0.82, blue: 0.86, alpha: 1)
            wall.setFill()
            c.fill(CGRect(origin: .zero, size: size))
            UIColor(white: 0, alpha: 0.07).setStroke()
            c.setLineWidth(4)
            for x in stride(from: 0, through: size.width, by: 150) { c.move(to: CGPoint(x: x, y: 0)); c.addLine(to: CGPoint(x: x, y: size.height)) }
            for y in stride(from: 0, through: size.height, by: 150) { c.move(to: CGPoint(x: 0, y: y)); c.addLine(to: CGPoint(x: size.width, y: y)) }
            c.strokePath()
            let copper = UIColor(red: 0.78, green: 0.45, blue: 0.24, alpha: 1)
            let pvc = UIColor(white: 0.96, alpha: 1)
            func pipe(_ rect: CGRect, _ color: UIColor) {
                color.setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2).fill()
                UIColor(white: 1, alpha: 0.35).setFill()
                let isVertical = rect.height > rect.width
                let shine = isVertical ? CGRect(x: rect.minX + rect.width * 0.2, y: rect.minY, width: rect.width * 0.15, height: rect.height)
                                       : CGRect(x: rect.minX, y: rect.minY + rect.height * 0.2, width: rect.width, height: rect.height * 0.15)
                c.fill(shine)
            }
            if variant == 0 {
                pipe(CGRect(x: 300, y: 0, width: 60, height: 620), copper)
                pipe(CGRect(x: 300, y: 560, width: 480, height: 60), copper)
                pipe(CGRect(x: 760, y: 200, width: 120, height: 700), pvc)
                UIColor(red: 0.85, green: 0.15, blue: 0.12, alpha: 1).setFill()
                c.fillEllipse(in: CGRect(x: 270, y: 300, width: 120, height: 120))
                pipe(CGRect(x: 240, y: 345, width: 180, height: 30), UIColor(red: 0.6, green: 0.1, blue: 0.1, alpha: 1))
            } else {
                UIColor(red: 0.30, green: 0.32, blue: 0.36, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: 180, y: 200, width: 540, height: 860), cornerRadius: 70).fill()
                pipe(CGRect(x: 300, y: 0, width: 55, height: 220), copper)
                pipe(CGRect(x: 545, y: 0, width: 55, height: 220), copper)
                UIColor(white: 0.9, alpha: 1).setFill()
                c.fill(CGRect(x: 370, y: 560, width: 160, height: 90))
                UIColor(red: 0.93, green: 0.42, blue: 0.10, alpha: 1).setFill()
                c.fill(CGRect(x: 395, y: 585, width: 110, height: 40))
            }
        }
    }
}
