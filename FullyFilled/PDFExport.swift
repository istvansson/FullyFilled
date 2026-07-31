import SwiftUI
import WebKit
import PDFKit

// =====================================================================
// MARK: - Export időszak
// =====================================================================

enum ExportPeriod: String, CaseIterable, Identifiable {
    case weekly, monthly, yearly, custom
    var id: String { rawValue }

    var localizedLabel: LocalizedStringKey {
        switch self {
        case .weekly:  return "export.weekly"
        case .monthly: return "export.monthly"
        case .yearly:  return "export.yearly"
        case .custom:  return "export.custom"
        }
    }

    var localizationKey: String.LocalizationValue {
        switch self {
        case .weekly:  return "export.weekly"
        case .monthly: return "export.monthly"
        case .yearly:  return "export.yearly"
        case .custom:  return "export.custom"
        }
    }

    /// Az időszak kezdete és vége (custom esetén a paramétereket használja)
    func dateRange(customStart: Date = Date(), customEnd: Date = Date()) -> (Date, Date) {
        let cal = Calendar.current
        let now = Date()
        switch self {
        case .weekly:
            let start = cal.date(from: cal.dateComponents(
                [.yearForWeekOfYear, .weekOfYear], from: now)) ?? now
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? now
            return (start, end)
        case .monthly:
            let start = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
            let end = cal.date(byAdding: .month, value: 1, to: start) ?? now
            return (start, end)
        case .yearly:
            let start = cal.date(from: cal.dateComponents([.year], from: now)) ?? now
            let end = cal.date(byAdding: .year, value: 1, to: start) ?? now
            return (start, end)
        case .custom:
            // A záró napot beleszámítjuk: 23:59:59
            let endOfDay = cal.date(bySettingHour: 23, minute: 59, second: 59,
                                    of: customEnd) ?? customEnd
            return (customStart, endOfDay)
        }
    }

    /// Formázott felirat a PDF fejlécéhez
    func headerLabel(customStart: Date = Date(),
                     customEnd: Date = Date(),
                     locale: Locale = .current) -> String {
        let (start, end) = dateRange(customStart: customStart, customEnd: customEnd)
        switch self {
        case .weekly, .custom:
            let f = DateFormatter(); f.locale = locale
            f.setLocalizedDateFormatFromTemplate("yMMMMd")
            return "\(f.string(from: start)) – \(f.string(from: end))"
        case .monthly:
            let f = DateFormatter(); f.locale = locale
            f.setLocalizedDateFormatFromTemplate("yMMMM")
            return f.string(from: start)
        case .yearly:
            let f = DateFormatter(); f.locale = locale
            f.setLocalizedDateFormatFromTemplate("yyyy")
            return f.string(from: start)
        }
    }
}

// =====================================================================
// MARK: - Export tartalom típusa
// =====================================================================

enum ExportType: CaseIterable, Identifiable {
    case fuel, service, combined
    var id: Int { hashValue }

    var localizedLabel: LocalizedStringKey {
        switch self {
        case .fuel:     return "export.type.fuel"
        case .service:  return "export.type.service"
        case .combined: return "export.type.combined"
        }
    }
    var systemImage: String {
        switch self {
        case .fuel:     return "fuelpump.fill"
        case .service:  return "wrench.fill"
        case .combined: return "doc.text.fill"
        }
    }
}

// =====================================================================
// MARK: - HTML generátor
// =====================================================================

struct PDFHTMLGenerator {

    struct Config {
        let vehicle: Vehicle
        let period: ExportPeriod
        let type: ExportType
        let units: UnitPreferences
        let customStart: Date
        let customEnd: Date
        let includeReceipts: Bool
        let includeCO2: Bool
        let locale: Locale
        let languageCode: String?
        let bundle: Bundle
    }

    /// Lokalizált sztring a `cfg.bundle`-ból. A `bundle:` paraméter
    /// átadása megkerüli a `Bundle.main` swizzle-jét, így a kiválasztott
    /// nyelv akkor is érvényesül, ha a `LocalizedStringResource` belső
    /// útvonalat használ.
    private static func L(_ key: String.LocalizationValue, _ cfg: Config) -> String {
        String(localized: key, bundle: cfg.bundle, locale: cfg.locale)
    }

    /// A `cfg.locale`-hez igazított rövid dátum formátum.
    private static func shortDateFmt(_ locale: Locale) -> DateFormatter {
        let f = DateFormatter(); f.locale = locale
        f.setLocalizedDateFormatFromTemplate("yMMMd")
        return f
    }

    /// A `cfg.locale`-hez igazított hosszú dátum formátum.
    private static func longDateFmt(_ locale: Locale) -> DateFormatter {
        let f = DateFormatter(); f.locale = locale
        f.setLocalizedDateFormatFromTemplate("yMMMMd")
        return f
    }

    static func html(cfg: Config) -> String {
        let (start, end) = cfg.period.dateRange(customStart: cfg.customStart, customEnd: cfg.customEnd)

        let fuelEntries = cfg.vehicle.fuelEntriesSorted
            .filter { $0.date >= start && $0.date <= end }
        let svcEntries = cfg.vehicle.serviceRecordsSorted
            .filter { $0.date >= start && $0.date <= end }

        let fuelHTML   = cfg.type != .service ? fuelTable(fuelEntries, cfg: cfg) : ""
        let svcHTML    = cfg.type != .fuel    ? svcTable(svcEntries,   cfg: cfg) : ""
        let summaryHTML = summary(fuelEntries: fuelEntries, svcEntries: svcEntries, cfg: cfg)

        let periodLabel = cfg.period.headerLabel(customStart: cfg.customStart,
                                                 customEnd: cfg.customEnd,
                                                 locale: cfg.locale)
        let generatedStr = String(format: L("export.pdf.generated", cfg),
                                  longDateFmt(cfg.locale).string(from: Date()))

        return """
        <!DOCTYPE html><html lang="\(cfg.locale.language.languageCode?.identifier ?? "en")">
        <head><meta charset="UTF-8"><style>
        /* ── FullyFilled · Daylight paletta ──
           paper #F7F7F5 · surface #FFFFFF · ink #1C2226 · sub #75808A
           line #E7E6E2 · accent #23445C · accentSoft #E4EBF0
           peak #C77F2E · peakSoft #F6EBDB                         */
        *{box-sizing:border-box;margin:0;padding:0;
          -webkit-font-smoothing:antialiased;}
        @page{size:A4;margin:0;}
        /* A WKPDFConfiguration `rect` 595×842 pt-en captureöl. Az HTML/body
           pontosan ezt a szélességet veszi fel, a belső biztonsági paddinget
           a `.page` wrapperen alkalmazzuk → bal és jobb oldal pontosan egyenlő
           távolságra van a lap szélétől. */
        html,body{width:595pt;margin:0;padding:0;overflow:hidden;}
        body{font-family:-apple-system,'SF Pro Text','Helvetica Neue',Arial,sans-serif;
             font-size:10px;color:#1C2226;background:#F7F7F5;
             font-variant-numeric:tabular-nums;}
        .page{padding:46pt 36pt 36pt 36pt;width:595pt;}

        /* ── Fejléc ── */
        .hdr{display:flex;justify-content:space-between;align-items:flex-start;
             padding:0 0 18px;border-bottom:1px solid #E7E6E2;margin-bottom:22px;}
        .hdr-app{font-size:9px;font-weight:600;color:#23445C;letter-spacing:1.5px;
                 text-transform:uppercase;margin-bottom:8px;}
        .hdr-name{font-size:22px;font-weight:600;color:#1C2226;letter-spacing:-0.3px;
                  margin-bottom:4px;}
        .hdr-sub{font-size:10px;color:#75808A;}
        .hdr-r{text-align:right;}
        .hdr-period{font-size:11px;font-weight:600;color:#1C2226;margin-bottom:4px;
                    letter-spacing:.2px;}
        .hdr-range{font-size:9px;color:#75808A;}

        /* ── Összesítő kártyák ── */
        .summary{display:flex;gap:10px;margin-bottom:22px;}
        .sc{flex:1;background:#FFFFFF;border:1px solid #E7E6E2;border-radius:16px;
            padding:14px 16px;}
        .sc-label{font-size:8px;font-weight:600;color:#75808A;text-transform:uppercase;
                  letter-spacing:.7px;margin-bottom:6px;}
        .sc-value{font-size:18px;font-weight:500;color:#1C2226;letter-spacing:-0.2px;}
        .sc-peak{color:#C77F2E;}

        /* ── Szekciócím ── */
        .sec{font-size:9px;font-weight:600;color:#1C2226;text-transform:uppercase;
             letter-spacing:.9px;margin:20px 0 10px;}

        /* ── Tábla kártya keret ── */
        .table-wrap{background:#FFFFFF;border:1px solid #E7E6E2;border-radius:14px;
                    overflow:hidden;}

        /* ── Tábla ──
           `table-layout:fixed` + `word-break` biztosítja, hogy a sok oszlopú
           tankolás-tábla SE húzza szét a kontéterét — hosszú állomásnév
           tördelődik, a tábla mindig a `.page` belső szélességén marad. */
        table{width:100%;border-collapse:collapse;table-layout:fixed;}
        thead tr{background:#1C2226;}
        thead th:first-child{padding-left:14px;}
        thead th:last-child{padding-right:14px;}
        thead th{color:#FFFFFF;padding:10px 8px;text-align:left;font-weight:600;
                 font-size:8px;letter-spacing:.5px;text-transform:uppercase;
                 word-wrap:break-word;overflow-wrap:anywhere;}
        thead th.r{text-align:right;}
        tbody td:first-child{padding-left:14px;}
        tbody td:last-child{padding-right:14px;}
        tbody td{padding:8px 8px;border-bottom:1px solid #E7E6E2;
                 font-size:9px;vertical-align:middle;color:#1C2226;
                 word-wrap:break-word;overflow-wrap:anywhere;}
        tbody tr:last-child td{border-bottom:none;}
        tbody td.r{text-align:right;font-weight:500;}
        tbody td.sub{font-size:8.5px;color:#75808A;}

        .pill{display:inline-block;background:#E4EBF0;color:#23445C;border-radius:6px;
              padding:2px 7px;font-weight:600;font-size:8.5px;letter-spacing:.1px;}
        .pill-warn{background:#F6EBDB;color:#C77F2E;}
        .muted{color:#E7E6E2;}

        /* ── Tábla lábléc ── */
        tfoot tr{background:#F7F7F5;border-top:1px solid #E7E6E2;}
        tfoot td:first-child{padding-left:14px;}
        tfoot td:last-child{padding-right:14px;}
        tfoot td{padding:10px 8px;font-size:9px;font-weight:600;color:#1C2226;
                 border-top:1px solid #E7E6E2;}
        tfoot td.r{text-align:right;}

        /* ── Nyugtakép ── */
        .receipt-img{width:48px;height:36px;object-fit:cover;border-radius:6px;
                     border:1px solid #E7E6E2;vertical-align:middle;}

        /* ── Üres állapot ── */
        .empty{padding:16px 18px;background:#FFFFFF;border:1px dashed #E7E6E2;
               border-radius:12px;color:#75808A;font-size:9.5px;text-align:center;}

        /* ── Lábléc ── */
        .footer{margin-top:26px;padding:12px 4px 0;border-top:1px solid #E7E6E2;
                display:flex;justify-content:space-between;align-items:center;
                font-size:8.5px;color:#75808A;}
        .footer-brand{font-weight:600;color:#23445C;letter-spacing:.6px;
                      text-transform:uppercase;font-size:8.5px;}
        </style></head>
        <body><div class="page">

        <div class="hdr">
          <div>
            <div class="hdr-app">FullyFilled</div>
            <div class="hdr-name">\(esc(cfg.vehicle.name))</div>
            <div class="hdr-sub">\(esc(cfg.vehicle.subtitle)) · \(esc(cfg.vehicle.plate))</div>
          </div>
          <div class="hdr-r">
            <div class="hdr-period">\(esc(L(cfg.period.localizationKey, cfg)))</div>
            <div class="hdr-range">\(esc(periodLabel))</div>
          </div>
        </div>

        \(summaryHTML)
        \(fuelHTML)
        \(svcHTML)

        <div class="footer">
          <span class="footer-brand">FullyFilled</span>
          <span>\(esc(generatedStr))</span>
        </div>

        </div></body></html>
        """
    }

    // ── Összesítő kártyák ─────────────────────────────────────────────
    private static func summary(fuelEntries: [FuelEntry],
                                svcEntries: [ServiceRecord],
                                cfg: Config) -> String {
        var cards: [String] = []

        if cfg.type != .service {
            let totalVol  = fuelEntries.reduce(0) { $0 + $1.liters }
            let totalCost = fuelEntries.reduce(0) { $0 + $1.total }
            let consValues = fuelEntries.map { $0.consumption }.filter { $0 > 0 }
            let avgCons = consValues.isEmpty ? nil
                : consValues.reduce(0, +) / Double(consValues.count)

            cards.append(summaryCard(
                label: L("export.sum.count", cfg),
                value: "\(fuelEntries.count)",
                peak: false))
            cards.append(summaryCard(
                label: L("export.sum.volume", cfg),
                value: Fmt.volume(totalVol, cfg.units),
                peak: false))
            cards.append(summaryCard(
                label: L("export.sum.cost", cfg),
                value: Fmt.currency(totalCost, cfg.units),
                peak: false))
            if let ac = avgCons {
                cards.append(summaryCard(
                    label: L("export.sum.avg", cfg),
                    value: Fmt.consumption(ac, cfg.units),
                    peak: true))
            }
        }

        if cfg.type != .fuel {
            let svcTotal = svcEntries.reduce(0) { $0 + $1.cost }
            cards.append(summaryCard(
                label: L("export.sum.svc.count", cfg),
                value: "\(svcEntries.count)",
                peak: false))
            cards.append(summaryCard(
                label: L("export.sum.svc.cost", cfg),
                value: Fmt.currency(svcTotal, cfg.units),
                peak: true))
        }

        guard !cards.isEmpty else { return "" }
        return "<div class=\"summary\">\(cards.joined())</div>"
    }

    private static func summaryCard(label: String, value: String, peak: Bool) -> String {
        let cls = peak ? "sc-value sc-peak" : "sc-value"
        return """
        <div class="sc">
          <div class="sc-label">\(esc(label))</div>
          <div class="\(cls)">\(esc(value))</div>
        </div>
        """
    }

    // ── Tankolás tábla ────────────────────────────────────────────────
    private static func fuelTable(_ entries: [FuelEntry], cfg: Config) -> String {
        guard !entries.isEmpty else {
            return "<div class=\"sec\">\(esc(L("log.title", cfg)))</div>"
                 + "<div class=\"empty\">" + esc(L("export.empty", cfg)) + "</div>"
        }

        let th = { (t: String, right: Bool) in
            "<th\(right ? " class=\"r\"" : "")>\(esc(t))</th>"
        }
        let header = "<thead><tr>"
            + th(L("fuel.date", cfg), false)
            + th(L("fuel.station", cfg), false)
            + th(L("fuel.odometer", cfg), false)
            + th(L("fuel.quantity", cfg), true)
            + th(L("fuel.unit.price", cfg), true)
            + th(L("fuel.total", cfg), true)
            + th(L("dash.consumption.current", cfg), true)
            + (cfg.includeCO2 ? th("CO₂", true) : "")
            + (cfg.includeReceipts ? "<th></th>" : "")
            + "</tr></thead>"

        var rows = ""
        for e in entries {
            let cons = e.consumption
            let consPill = cons > 0
                ? "<span class=\"pill\">\(Fmt.consumption(cons, cfg.units))</span>"
                : "<span class=\"muted\">—</span>"
            let receiptCell: String
            if cfg.includeReceipts {
                if let data = e.receiptImageData {
                    let b64 = data.base64EncodedString()
                    receiptCell = "<td><img class=\"receipt-img\" src=\"data:image/jpeg;base64,\(b64)\"/></td>"
                } else {
                    receiptCell = "<td></td>"
                }
            } else {
                receiptCell = ""
            }

            rows += "<tr>"
                + "<td>\(esc(shortDateFmt(cfg.locale).string(from: e.date)))</td>"
                + "<td>\(esc(e.station))</td>"
                + "<td class=\"sub\">\(esc(Fmt.distance(e.km, cfg.units)))</td>"
                + "<td class=\"r\">\(esc(Fmt.volume(e.liters, cfg.units)))</td>"
                + "<td class=\"r\">\(esc(Fmt.unitPrice(e.pricePerLiter, cfg.units)))</td>"
                + "<td class=\"r\">\(esc(Fmt.currency(e.total, cfg.units)))</td>"
                + "<td class=\"r\">\(consPill)</td>"
                + (cfg.includeCO2 ? "<td class=\"r\">\(e.co2GPerKm > 0 ? esc(Fmt.co2GPerKm(e.co2GPerKm)) : "—")</td>" : "")
                + receiptCell
                + "</tr>"
        }

        let totalCost = entries.reduce(0) { $0 + $1.total }
        let totalCO2 = entries.reduce(0) { $0 + $1.co2Kg }
        let footer = "<tfoot><tr>"
            + "<td colspan=\"5\">"
            + esc(L("export.total", cfg)) + "</td>"
            + "<td class=\"r\">\(esc(Fmt.currency(totalCost, cfg.units)))</td>"
            + "<td></td>"
            + (cfg.includeCO2 ? "<td class=\"r\">\(esc(Fmt.co2Kg(totalCO2)))</td>" : "")
            + (cfg.includeReceipts ? "<td></td>" : "")
            + "</tr></tfoot>"

        return "<div class=\"sec\">\(esc(L("log.title", cfg)))</div>"
             + "<div class=\"table-wrap\"><table>\(header)<tbody>\(rows)</tbody>\(footer)</table></div>"
    }

    // ── Szerviz tábla ─────────────────────────────────────────────────
    private static func svcTable(_ entries: [ServiceRecord], cfg: Config) -> String {
        guard !entries.isEmpty else {
            return "<div class=\"sec\">\(esc(L("ss.title", cfg)))</div>"
                 + "<div class=\"empty\">" + esc(L("export.empty", cfg)) + "</div>"
        }

        let th = { (t: String, right: Bool) in
            "<th\(right ? " class=\"r\"" : "")>\(esc(t))</th>"
        }
        let header = "<thead><tr>"
            + th(L("fuel.date", cfg), false)
            + th(L("svc.desc", cfg), false)
            + th(L("fuel.odometer", cfg), false)
            + th(L("svc.parts", cfg), false)
            + th(L("svc.shop", cfg), false)
            + th(L("svc.cost", cfg), true)
            + "</tr></thead>"

        var rows = ""
        for s in entries {
            rows += "<tr>"
                + "<td>\(esc(shortDateFmt(cfg.locale).string(from: s.date)))</td>"
                + "<td style=\"font-weight:600\">\(esc(s.title))</td>"
                + "<td class=\"sub\">\(esc(Fmt.distance(s.km, cfg.units)))</td>"
                + "<td class=\"sub\">\(esc(s.parts == "—" ? "" : s.parts))</td>"
                + "<td class=\"sub\">\(esc(s.shop == "—" ? "" : s.shop))</td>"
                + "<td class=\"r\">\(esc(Fmt.currency(s.cost, cfg.units)))</td>"
                + "</tr>"
        }

        let totalCost = entries.reduce(0) { $0 + $1.cost }
        let footer = "<tfoot><tr>"
            + "<td colspan=\"5\">"
            + esc(L("export.total", cfg)) + "</td>"
            + "<td class=\"r\">\(esc(Fmt.currency(totalCost, cfg.units)))</td>"
            + "</tr></tfoot>"

        return "<div class=\"sec\">\(esc(L("ss.title", cfg)))</div>"
             + "<div class=\"table-wrap\"><table>\(header)<tbody>\(rows)</tbody>\(footer)</table></div>"
    }

    /// HTML-biztonságos escape
    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// =====================================================================
// MARK: - PDF renderer (WKWebView, @MainActor)
// =====================================================================

@MainActor
final class PDFRenderer: NSObject, WKNavigationDelegate {
    private var webView: WKWebView?
    private var continuation: CheckedContinuation<Data?, Never>?

    func render(html: String) async -> Data? {
        return await withCheckedContinuation { cont in
            self.continuation = cont
            let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 595, height: 842))
            wv.navigationDelegate = self
            self.webView = wv
            wv.loadHTMLString(html, baseURL: nil)
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            let cfg = WKPDFConfiguration()
            cfg.rect = CGRect(x: 0, y: 0, width: 595, height: 842)
            let data = try? await webView.pdf(configuration: cfg)
            self.continuation?.resume(returning: data)
            self.continuation = nil
            self.webView = nil
        }
    }

    nonisolated func webView(_ webView: WKWebView,
                             didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in
            self.continuation?.resume(returning: nil)
            self.continuation = nil
            self.webView = nil
        }
    }
}

// =====================================================================
// MARK: - Mellékletek hozzáfűzése a fő PDF-hez (PDFKit)
// =====================================================================

/// Egy hozzáfűzendő melléklet a kontextus-fejléccel együtt.
struct PDFAttachment {
    /// Rövid címke a melléklet oldalfejléchez (pl. "Tankolás · 2026-05-12 · OMV Wien").
    let title: String
    /// A nyers fájl adata (PDF, JPEG, PNG, HEIC, stb.).
    let data: Data
    /// Eredeti fájlnév vagy szintetikus név (megjelenik a fejlécben).
    let filename: String
}

enum PDFAttachmentMerger {
    /// A fő PDF után minden mellékletet hozzáfűz külön oldalakon.
    /// PDF mellékletnél minden oldal átkerül, kép-mellékletnél egy A4-es
    /// oldalt rajzol a képpel; minden melléklet kap egy diszkrét fejlécet
    /// (cím + fájlnév), hogy az olvasónak egyértelmű melyik bejegyzéshez tartozik.
    static func merge(mainPDF: Data, attachments: [PDFAttachment]) -> Data {
        guard !attachments.isEmpty,
              let doc = PDFDocument(data: mainPDF) else { return mainPDF }

        for att in attachments {
            // Próbáljuk PDF-ként betölteni
            if let attDoc = PDFDocument(data: att.data) {
                appendPDFPages(attDoc, into: doc, title: att.title, filename: att.filename)
            } else if let image = UIImage(data: att.data) {
                appendImagePage(image, into: doc, title: att.title, filename: att.filename)
            }
            // Egyéb (pl. txt, csv): kihagyjuk — nem hasznos PDF-be embedolni nyersen.
        }

        return doc.dataRepresentation() ?? mainPDF
    }

    private static func appendPDFPages(_ src: PDFDocument,
                                       into dst: PDFDocument,
                                       title: String,
                                       filename: String) {
        // Az első melléklet-oldalra raknánk a kontextus-bannert, de mivel a PDF
        // oldalainak méretei eltérőek lehetnek, biztonságosabb egy külön
        // előfedlap-oldalt beilleszteni a melléklet előtt.
        if let cover = makeCoverPage(title: title, filename: filename) {
            dst.insert(cover, at: dst.pageCount)
        }
        for i in 0..<src.pageCount {
            guard let p = src.page(at: i) else { continue }
            dst.insert(p, at: dst.pageCount)
        }
    }

    private static func appendImagePage(_ image: UIImage,
                                        into dst: PDFDocument,
                                        title: String,
                                        filename: String) {
        if let cover = makeCoverPage(title: title, filename: filename) {
            dst.insert(cover, at: dst.pageCount)
        }
        if let page = makeImagePage(image) {
            dst.insert(page, at: dst.pageCount)
        }
    }

    /// A4 fedlap egyetlen oldallal: cím + fájlnév, a fő PDF stílusához igazítva.
    private static func makeCoverPage(title: String, filename: String) -> PDFPage? {
        let pageBounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        UIGraphicsBeginImageContextWithOptions(pageBounds.size, true, 2)
        defer { UIGraphicsEndImageContext() }
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }

        // Paper háttér
        ctx.setFillColor(UIColor(red: 247/255, green: 247/255, blue: 245/255, alpha: 1).cgColor)
        ctx.fill(pageBounds)

        // Felső hairline
        ctx.setFillColor(UIColor(red: 231/255, green: 230/255, blue: 226/255, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 36, y: 110, width: 523, height: 1))

        // Brand kapsi
        let brand = NSAttributedString(string: "FULLYFILLED · ATTACHMENT", attributes: [
            .font: UIFont.systemFont(ofSize: 9, weight: .semibold),
            .kern: 1.5,
            .foregroundColor: UIColor(red: 35/255, green: 68/255, blue: 92/255, alpha: 1)
        ])
        brand.draw(at: CGPoint(x: 36, y: 84))

        // Cím
        let titleAttr = NSAttributedString(string: title, attributes: [
            .font: UIFont.systemFont(ofSize: 22, weight: .semibold),
            .foregroundColor: UIColor(red: 28/255, green: 34/255, blue: 38/255, alpha: 1)
        ])
        let titleRect = CGRect(x: 36, y: 132, width: 523, height: 60)
        titleAttr.draw(with: titleRect, options: [.usesLineFragmentOrigin], context: nil)

        // Fájlnév
        let fileAttr = NSAttributedString(string: filename, attributes: [
            .font: UIFont.systemFont(ofSize: 11, weight: .regular),
            .foregroundColor: UIColor(red: 117/255, green: 128/255, blue: 138/255, alpha: 1)
        ])
        fileAttr.draw(at: CGPoint(x: 36, y: 188))

        guard let img = UIGraphicsGetImageFromCurrentImageContext() else { return nil }
        return PDFPage(image: img)
    }

    /// Egész lapnyi PDF oldal a kép skálázott illesztésével (aspectFit) +
    /// 36pt margóval. Megőrzi a kép arányait.
    private static func makeImagePage(_ image: UIImage) -> PDFPage? {
        let pageBounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        UIGraphicsBeginImageContextWithOptions(pageBounds.size, true, 2)
        defer { UIGraphicsEndImageContext() }
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }

        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fill(pageBounds)

        // Aspectfit a margók közé
        let margin: CGFloat = 36
        let area = pageBounds.insetBy(dx: margin, dy: margin)
        let imgSize = image.size
        guard imgSize.width > 0 && imgSize.height > 0 else { return nil }
        let scale = min(area.width / imgSize.width, area.height / imgSize.height)
        let drawSize = CGSize(width: imgSize.width * scale, height: imgSize.height * scale)
        let drawOrigin = CGPoint(
            x: area.midX - drawSize.width / 2,
            y: area.midY - drawSize.height / 2)
        image.draw(in: CGRect(origin: drawOrigin, size: drawSize))

        guard let rendered = UIGraphicsGetImageFromCurrentImageContext() else { return nil }
        return PDFPage(image: rendered)
    }
}

// =====================================================================
// MARK: - ExportView
// =====================================================================

struct ExportView: View {
    let vehicle: Vehicle
    let initialType: ExportType

    @Environment(UnitPreferences.self) private var units
    @Environment(LanguageManager.self) private var langMgr
    @Environment(\.dismiss) private var dismiss

    @State private var period: ExportPeriod = .monthly
    @State private var exportType: ExportType
    @State private var customStart = Calendar.current.date(
        byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var includeReceipts = false
    @State private var isGenerating = false
    @State private var pdfURL: URL? = nil
    @State private var errorMessage: String? = nil
    @State private var pdfLanguage: String = LanguageManager.systemValue
    @State private var showPreview = false
    @State private var didInitLanguage = false

    private var hasReceipts: Bool {
        vehicle.fuelEntriesSorted.contains { $0.receiptImageData != nil }
    }

    init(vehicle: Vehicle, initialType: ExportType = .fuel) {
        self.vehicle = vehicle
        self.initialType = initialType
        _exportType = State(initialValue: initialType)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {

                        // ── Időszak ──────────────────────────────────
                        exportSection("export.period", icon: "calendar") {
                            VStack(spacing: 0) {
                                ForEach(ExportPeriod.allCases) { p in
                                    periodRow(p)
                                    if p != ExportPeriod.allCases.last {
                                        Divider().padding(.leading, 44)
                                    }
                                }
                            }
                            .card()

                            if period == .custom {
                                VStack(spacing: 10) {
                                    DatePicker("export.custom.from", selection: $customStart,
                                               displayedComponents: .date)
                                        .datePickerStyle(.compact).tint(Palette.accent)
                                        .padding(14)
                                        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    DatePicker("export.custom.to", selection: $customEnd,
                                               in: customStart..., displayedComponents: .date)
                                        .datePickerStyle(.compact).tint(Palette.accent)
                                        .padding(14)
                                        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }

                        // ── Tartalom ─────────────────────────────────
                        exportSection("export.type", icon: "doc.text") {
                            HStack(spacing: 8) {
                                ForEach(ExportType.allCases) { t in
                                    typeButton(t)
                                }
                            }
                        }

                        // ── Nyelv ────────────────────────────────────
                        exportSection("export.language", icon: "globe") {
                            Menu {
                                ForEach(LanguageManager.supported, id: \.code) { item in
                                    Button {
                                        pdfLanguage = item.code
                                        if pdfURL != nil {
                                            withAnimation { pdfURL = nil }
                                        }
                                    } label: {
                                        HStack {
                                            Text(languageLabel(item))
                                            if pdfLanguage == item.code {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(languageLabel(currentLanguageItem))
                                        .foregroundStyle(Palette.ink)
                                    Spacer()
                                    Image(systemName: "chevron.up.chevron.down")
                                        .foregroundStyle(Palette.sub)
                                        .font(.scaled(13))
                                }
                                .padding(.horizontal, 16).padding(.vertical, 13)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .card()
                        }

                        // ── Opciók ────────────────────────────────────
                        if hasReceipts && exportType != .service {
                            exportSection("export.options", icon: "slider.horizontal.3") {
                                Toggle(isOn: $includeReceipts) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("export.receipts")
                                            .fontWeight(.medium).foregroundStyle(Palette.ink)
                                        Text("export.receipts.sub")
                                            .font(.caption).foregroundStyle(Palette.sub)
                                    }
                                }
                                .tint(Palette.accent)
                                .padding(14)
                                .card()
                            }
                        }

                        // ── Előnézet / hiba ───────────────────────────
                        if let err = errorMessage {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(Palette.danger)
                                Text(verbatim: err).font(.caption).foregroundStyle(Palette.danger)
                            }
                            .padding(14).card(Palette.dangerSoft)
                        }

                        // ── Gombok ────────────────────────────────────
                        if let url = pdfURL {
                            Button {
                                showPreview = true
                            } label: {
                                Label("export.preview", systemImage: "eye")
                                    .font(.headline)
                                    .foregroundStyle(Palette.surface)
                                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                                    .background(Palette.ink,
                                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())

                            ShareLink(item: url,
                                      preview: SharePreview(url.lastPathComponent,
                                                            icon: Image(systemName: "doc.fill"))) {
                                Label("export.share", systemImage: "square.and.arrow.up")
                                    .font(.headline)
                                    .foregroundStyle(Palette.surface)
                                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                                    .background(Palette.action,
                                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())

                            Button {
                                withAnimation { pdfURL = nil }
                            } label: {
                                Label("export.regenerate", systemImage: "arrow.clockwise")
                                    .font(.subheadline).foregroundStyle(Palette.accent)
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                            }
                            .buttonStyle(PressableStyle())
                        } else {
                            Button(action: generate) {
                                Group {
                                    if isGenerating {
                                        HStack(spacing: 10) {
                                            ProgressView().tint(Palette.surface)
                                            Text("export.generating")
                                        }
                                    } else {
                                        Label("export.generate", systemImage: "doc.badge.arrow.up")
                                    }
                                }
                                .font(.headline)
                                .foregroundStyle(Palette.surface)
                                .frame(maxWidth: .infinity).padding(.vertical, 17)
                                .background(Palette.ink,
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())
                            .disabled(isGenerating)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("export.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { DismissButton() }
            }
            .animation(.spring(response: 0.35), value: period)
            .animation(.spring(response: 0.3), value: pdfURL != nil)
            .onAppear {
                if !didInitLanguage {
                    pdfLanguage = langMgr.code
                    didInitLanguage = true
                }
            }
            .sheet(isPresented: $showPreview) {
                if let url = pdfURL {
                    PDFPreviewSheet(url: url)
                }
            }
        }
    }

    // ── Nyelvválasztó segédek ─────────────────────────────────────────
    private var currentLanguageItem: (code: String, nativeName: String) {
        LanguageManager.supported.first { $0.code == pdfLanguage }
            ?? (LanguageManager.systemValue, "")
    }

    private func languageLabel(_ item: (code: String, nativeName: String)) -> String {
        item.code == LanguageManager.systemValue
            ? String(localized: "settings.lang.system")
            : item.nativeName
    }

    // ── Időszak-sor ───────────────────────────────────────────────────
    private func periodRow(_ p: ExportPeriod) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { period = p }
        } label: {
            HStack {
                Text(p.localizedLabel).foregroundStyle(Palette.ink)
                Spacer()
                if p == period {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Palette.accent).font(.scaled(18))
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // ── Tartalom-gomb ─────────────────────────────────────────────────
    private func typeButton(_ t: ExportType) -> some View {
        let active = t == exportType
        return Button {
            withAnimation(.spring(response: 0.3)) { exportType = t }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: t.systemImage)
                    .font(.scaled(20))
                    .foregroundStyle(active ? Palette.accent : Palette.sub)
                Text(t.localizedLabel)
                    .font(.caption2).fontWeight(active ? .bold : .medium)
                    .foregroundStyle(active ? Palette.ink : Palette.sub)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14)
            .background(active ? Palette.surface : .clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: active ? .black.opacity(0.08) : .clear, radius: 4, y: 2)
        }
        .buttonStyle(PressableStyle())
        .padding(4)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    // ── Szekció wrapper ───────────────────────────────────────────────
    @ViewBuilder
    private func exportSection<Content: View>(_ title: LocalizedStringKey,
                                              icon: String,
                                              @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon).font(.scaled(13, .semibold))
                    .foregroundStyle(Palette.accent)
                Text(title).font(.subheadline).fontWeight(.semibold).foregroundStyle(Palette.ink)
            }
            content()
        }
    }

    // ── Mellékletek összegyűjtése ─────────────────────────────────────
    /// Az export-időszakba eső tankolások és szerviz-bejegyzések
    /// mellékleteit (PDF/kép) sorrendbe rendezi a fő PDF utáni hozzáfűzéshez.
    private func collectAttachments(cfg: PDFHTMLGenerator.Config) -> [PDFAttachment] {
        let (start, end) = cfg.period.dateRange(customStart: cfg.customStart, customEnd: cfg.customEnd)
        let df = DateFormatter()
        df.locale = cfg.locale
        df.setLocalizedDateFormatFromTemplate("yMMMd")
        let bundle = cfg.bundle

        var items: [(Date, PDFAttachment)] = []

        if cfg.type != .service {
            let fuelEntries = cfg.vehicle.fuelEntriesSorted
                .filter { $0.date >= start && $0.date <= end }
            for e in fuelEntries {
                let title = "\(String(localized: "log.title", bundle: bundle)) · \(df.string(from: e.date)) · \(e.station)"
                if let data = e.attachmentData, !e.attachmentName.isEmpty {
                    items.append((e.date, PDFAttachment(title: title, data: data, filename: e.attachmentName)))
                }
            }
        }
        if cfg.type != .fuel {
            let svcEntries = cfg.vehicle.serviceRecordsSorted
                .filter { $0.date >= start && $0.date <= end }
            for s in svcEntries {
                let title = "\(String(localized: "ss.title", bundle: bundle)) · \(df.string(from: s.date)) · \(s.title)"
                if let data = s.attachmentData, !s.attachmentName.isEmpty {
                    items.append((s.date, PDFAttachment(title: title, data: data, filename: s.attachmentName)))
                }
            }
        }

        // Dátum szerint növekvő sorrend
        return items.sorted(by: { $0.0 < $1.0 }).map(\.1)
    }

    // ── PDF generálás ─────────────────────────────────────────────────
    private func generate() {
        errorMessage = nil
        isGenerating = true

        let chosenCode = pdfLanguage
        let chosenLocale = LanguageManager.locale(forCode: chosenCode)
        let chosenBundle = LanguageManager.bundle(forCode: chosenCode)

        Task {
            let cfg = PDFHTMLGenerator.Config(
                vehicle: vehicle,
                period: period,
                type: exportType,
                units: units,
                customStart: customStart,
                customEnd: customEnd,
                includeReceipts: includeReceipts && hasReceipts,
                includeCO2: !vehicle.isElectric,
                locale: chosenLocale,
                languageCode: chosenCode == LanguageManager.systemValue ? nil : chosenCode,
                bundle: chosenBundle
            )

            let html = PDFHTMLGenerator.html(cfg: cfg)

            let renderer = PDFRenderer()
            guard let mainData = await renderer.render(html: html) else {
                await MainActor.run {
                    errorMessage = String(localized: "export.error")
                    isGenerating = false
                }
                return
            }

            // Mellékletek hozzáfűzése (PDF + képes nyugták) — a fő PDF után
            // minden bejegyzés mellékletei megjelennek olvasható oldalakon.
            let attachments = collectAttachments(cfg: cfg)
            let finalData = attachments.isEmpty
                ? mainData
                : PDFAttachmentMerger.merge(mainPDF: mainData, attachments: attachments)

            // Ideiglenes fájlba mentés → ShareLink-hez
            let fname = "\(vehicle.name)-\(period.headerLabel(customStart: customStart, customEnd: customEnd, locale: chosenLocale)).pdf"
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fname)
            try? finalData.write(to: url)

            await MainActor.run {
                pdfURL = url
                isGenerating = false
            }
        }
    }
}

// =====================================================================
// MARK: - PDF előnézet
// =====================================================================

struct PDFPreviewSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PDFKitView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("export.preview")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("done") { dismiss() }
                    }
                    ToolbarItem(placement: .topBarLeading) {
                        ShareLink(item: url,
                                  preview: SharePreview(url.lastPathComponent,
                                                        icon: Image(systemName: "doc.fill"))) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
        }
    }
}

struct PDFKitView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.backgroundColor = .systemBackground
        v.document = PDFDocument(url: url)
        return v
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.documentURL != url {
            uiView.document = PDFDocument(url: url)
        }
    }
}
