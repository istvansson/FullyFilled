import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// =====================================================================
// MARK: - CSV motor (export + import)
// =====================================================================
// Cél: a tankolási napló CSV-be írása (bizalom / nincs lock-in), és más
// appok exportjának beolvasása (akvizíció – váltás konkurensről).
//
// Az import "best effort": felismeri az elválasztót (',' / ';' / tab), a
// tizedesjelet (EU vessző vs. pont), és többféle fejlécnevet/dátumformátumot.

struct ParsedFuelRow: Identifiable {
    let id = UUID()
    var date: Date
    var km: Int
    var liters: Double
    var pricePerLiter: Double
    var total: Double
    var fullTank: Bool
    var station: String
}

struct CSVImportResult {
    var rows: [ParsedFuelRow]
    var skipped: Int
    var errorKey: String?
}

enum FuelCSV {

    // ── Export (FullyFilled saját, stabil formátum) ──────────────────────
    static let header = "Date,Odometer_km,Volume_L,PricePerLiter,TotalCost,FullTank,Station"

    static func export(_ vehicle: Vehicle) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        var lines = [header]
        // időrendben (legrégebbi elöl)
        for e in vehicle.fuelEntries.sorted(by: { $0.date < $1.date }) {
            let fields = [
                df.string(from: e.date),
                String(e.km),
                String(format: "%.2f", e.liters),
                String(format: "%.3f", e.pricePerLiter),
                String(format: "%.2f", e.total),
                e.fullTank ? "true" : "false",
                e.station
            ]
            lines.append(fields.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    private nonisolated static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }

    // ── Import ───────────────────────────────────────────────────────
    private enum Column { case date, odometer, volume, price, total, fullTank, station }

    static func parse(_ text: String) -> CSVImportResult {
        let norm = text.replacingOccurrences(of: "\r\n", with: "\n")
                       .replacingOccurrences(of: "\r", with: "\n")
        var lines = norm.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        guard lines.count >= 2 else {
            return CSVImportResult(rows: [], skipped: 0, errorKey: "csv.import.empty")
        }

        let delimiter = detectDelimiter(lines[0])
        let eu = (delimiter == ";")
        let headerFields = parseLine(lines[0], delimiter: delimiter).map(normalize)

        var map: [Column: Int] = [:]
        for (i, h) in headerFields.enumerated() {
            if let col = columnFor(h), map[col] == nil { map[col] = i }
        }
        guard map[.date] != nil, map[.odometer] != nil, map[.volume] != nil else {
            return CSVImportResult(rows: [], skipped: 0, errorKey: "csv.import.error.columns")
        }

        var rows: [ParsedFuelRow] = []
        var skipped = 0
        for line in lines.dropFirst() {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let f = parseLine(line, delimiter: delimiter)
            func field(_ c: Column) -> String? {
                guard let idx = map[c], idx < f.count else { return nil }
                return f[idx]
            }
            guard let ds = field(.date), let date = parseDate(ds),
                  let kms = field(.odometer), let kmD = parseNumber(kms, eu: eu),
                  let vs = field(.volume), let liters = parseNumber(vs, eu: eu), liters > 0 else {
                skipped += 1; continue
            }
            var price = field(.price).flatMap { parseNumber($0, eu: eu) } ?? 0
            let total = field(.total).flatMap { parseNumber($0, eu: eu) } ?? 0
            if price == 0, total > 0, liters > 0 { price = total / liters }
            let displayTotal = total > 0 ? total : price * liters
            let full = field(.fullTank).map(parseBool) ?? true
            let station = (field(.station) ?? "").trimmingCharacters(in: .whitespaces)
            rows.append(ParsedFuelRow(date: date, km: Int(kmD.rounded()),
                                      liters: liters, pricePerLiter: price,
                                      total: displayTotal, fullTank: full, station: station))
        }
        rows.sort { $0.date < $1.date }
        return CSVImportResult(rows: rows, skipped: skipped,
                               errorKey: rows.isEmpty ? "csv.import.empty" : nil)
    }

    // ── Segédfüggvények ──────────────────────────────────────────────
    private static func detectDelimiter(_ headerLine: String) -> Character {
        let semis = headerLine.filter { $0 == ";" }.count
        let commas = headerLine.filter { $0 == "," }.count
        let tabs = headerLine.filter { $0 == "\t" }.count
        if tabs > semis, tabs > commas { return "\t" }
        return semis > commas ? ";" : ","
    }

    private nonisolated static func normalize(_ s: String) -> String {
        s.lowercased()
         .replacingOccurrences(of: " ", with: "")
         .replacingOccurrences(of: "_", with: "")
         .replacingOccurrences(of: "/", with: "")
         .replacingOccurrences(of: ".", with: "")
         .trimmingCharacters(in: .whitespaces)
    }

    private static func columnFor(_ h: String) -> Column? {
        switch h {
        case "date","datum","dátum","datetime","ido","idő":
            return .date
        case "odometer","odometerkm","km","mileage","kilometerstand","kilométeróra",
             "odo","kmstand","kmállás","kmallas":
            return .odometer
        case "volume","volumel","liters","litres","litre","liter","fuel","menge",
             "tankmenge","quantity","mennyiség","mennyiseg":
            return .volume
        case "priceperliter","pricel","priceperunit","unitprice","preisl","árliter",
             "arliter","ppl","fuelprice","egységár","egysegar","price","preis","ár","ar","prix":
            return .price
        case "totalcost","total","cost","amount","kosten","összeg","osszeg","betrag",
             "gesamt","sum","totalprice","költség","koltseg":
            return .total
        case "fulltank","full","volltank","fill","teli","tele","telitank":
            return .fullTank
        case "station","tankstelle","gasstation","kút","kut","kutallomas","fuelstation",
             "place","location","helyszín","helyszin":
            return .station
        default:
            return nil
        }
    }

    private static func parseLine(_ line: String, delimiter: Character) -> [String] {
        var fields: [String] = []
        var cur = ""
        var inQuotes = false
        let chars = Array(line)
        var idx = 0
        while idx < chars.count {
            let c = chars[idx]
            if inQuotes {
                if c == "\"" {
                    if idx + 1 < chars.count, chars[idx + 1] == "\"" { cur.append("\""); idx += 1 }
                    else { inQuotes = false }
                } else { cur.append(c) }
            } else {
                if c == "\"" { inQuotes = true }
                else if c == delimiter { fields.append(cur); cur = "" }
                else { cur.append(c) }
            }
            idx += 1
        }
        fields.append(cur)
        return fields
    }

    private static func parseNumber(_ raw: String, eu: Bool) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "")
        guard !s.isEmpty else { return nil }
        if eu {
            s = s.replacingOccurrences(of: ".", with: "")   // ezres elválasztó
            s = s.replacingOccurrences(of: ",", with: ".")   // tizedes
        } else {
            s = s.replacingOccurrences(of: ",", with: "")    // ezres elválasztó
        }
        return Double(s)
    }

    private nonisolated static func parseBool(_ raw: String) -> Bool {
        let s = raw.lowercased().trimmingCharacters(in: .whitespaces)
        return ["true", "1", "yes", "y", "ja", "igen", "x", "full", "igaz"].contains(s)
    }

    private static let dateFormats = [
        "yyyy-MM-dd", "yyyy/MM/dd", "yyyy.MM.dd",
        "dd.MM.yyyy", "dd/MM/yyyy", "MM/dd/yyyy"
    ]
    private static func parseDate(_ raw: String) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        // időbélyeg esetén csak a dátumrész
        let datePart = s.split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? s
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .current
        for f in dateFormats {
            df.dateFormat = f
            if let d = df.date(from: datePart) { return d }
            if let d = df.date(from: s) { return d }
        }
        let iso = ISO8601DateFormatter()
        if let d = iso.date(from: s) { return d }
        return nil
    }
}

// =====================================================================
// MARK: - CSV export nézet
// =====================================================================
struct CSVExportView: View {
    let vehicle: Vehicle
    @Environment(\.dismiss) private var dismiss
    @State private var fileURL: URL?

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 12) {
                    Image(systemName: "tablecells")
                        .font(.scaled(44)).foregroundStyle(Palette.accent)
                    Text("csv.export.title")
                        .font(.title3.weight(.bold)).foregroundStyle(Palette.ink)
                    Text("csv.export.desc")
                        .font(.subheadline).foregroundStyle(Palette.sub)
                        .multilineTextAlignment(.center)
                    Text(verbatim: String(format: String(localized: "csv.export.rows"),
                                           vehicle.fuelEntries.count))
                        .font(.caption).foregroundStyle(Palette.sub)
                }
                .padding(.top, 24)

                Spacer()

                if let url = fileURL {
                    ShareLink(item: url,
                              preview: SharePreview(url.lastPathComponent,
                                                    icon: Image(systemName: "tablecells"))) {
                        Label("export.share", systemImage: "square.and.arrow.up")
                            .font(.headline).foregroundStyle(Palette.surface)
                            .frame(maxWidth: .infinity).padding(.vertical, 17)
                            .background(Palette.action,
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                }
            }
            .padding(20)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("csv.export.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("cancel") { dismiss() } }
            }
            .onAppear(perform: generate)
        }
    }

    private func generate() {
        let csv = FuelCSV.export(vehicle)
        let safe = vehicle.name.replacingOccurrences(of: "/", with: "-")
                               .replacingOccurrences(of: ":", with: "")
        let name = safe.isEmpty ? "FullyFilled" : safe
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)-fuel-log.csv")
        try? csv.data(using: .utf8)?.write(to: url)
        fileURL = url
    }
}

// =====================================================================
// MARK: - CSV import nézet
// =====================================================================
struct CSVImportView: View {
    let vehicle: Vehicle
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss

    private enum State {
        case idle
        case parsed(CSVImportResult)
        case error(String)
        case done(Int)
    }
    @SwiftUI.State private var state: State = .idle
    @SwiftUI.State private var showPicker = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    switch state {
                    case .idle:        idleView
                    case .parsed(let r): previewView(r)
                    case .error(let k): errorView(k)
                    case .done(let n):  doneView(n)
                    }
                }
                .padding(20)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("csv.import.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("cancel") { dismiss() } }
            }
            .fileImporter(isPresented: $showPicker,
                          allowedContentTypes: [.commaSeparatedText, .plainText, .text],
                          allowsMultipleSelection: false) { result in
                handlePick(result)
            }
        }
    }

    // ── Állapot-nézetek ──────────────────────────────────────────────
    private var idleView: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.and.arrow.down")
                .font(.scaled(44)).foregroundStyle(Palette.accent).padding(.top, 24)
            Text("csv.import.title").font(.title3.weight(.bold)).foregroundStyle(Palette.ink)
            Text("csv.import.desc")
                .font(.subheadline).foregroundStyle(Palette.sub).multilineTextAlignment(.center)
            Text(verbatim: String(format: String(localized: "csv.import.into"), vehicle.name))
                .font(.caption).foregroundStyle(Palette.sub)

            Button { showPicker = true } label: {
                Label("csv.import.choose", systemImage: "folder")
                    .font(.headline).foregroundStyle(Palette.surface)
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .background(Palette.action,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .padding(.top, 8)
        }
    }

    private func previewView(_ r: CSVImportResult) -> some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.scaled(40)).foregroundStyle(Palette.accent)
                Text(verbatim: String(format: String(localized: "csv.import.parsed"), r.rows.count))
                    .font(.headline).foregroundStyle(Palette.ink)
                if r.skipped > 0 {
                    Text(verbatim: String(format: String(localized: "csv.import.skipped"), r.skipped))
                        .font(.caption).foregroundStyle(Palette.peak)
                }
                if let first = r.rows.first?.date, let last = r.rows.last?.date {
                    Text(verbatim: String(format: String(localized: "csv.import.range"),
                                           DateFmt.shortDate.string(from: first),
                                           DateFmt.shortDate.string(from: last)))
                        .font(.caption).foregroundStyle(Palette.sub)
                }
            }
            .padding(.top, 16)

            // Minta (első néhány sor)
            VStack(spacing: 0) {
                ForEach(r.rows.prefix(5)) { row in
                    HStack {
                        Text(verbatim: DateFmt.shortDate.string(from: row.date))
                            .font(.caption).foregroundStyle(Palette.ink)
                        Spacer()
                        Text(verbatim: "\(Fmt.km(row.km)) km · \(Fmt.liters(row.liters)) L")
                            .font(.caption).foregroundStyle(Palette.sub)
                    }
                    .padding(.vertical, 8).padding(.horizontal, 12)
                    Divider().opacity(0.4)
                }
            }
            .card()

            Button { performImport(r.rows) } label: {
                Label(String(format: String(localized: "csv.import.confirm"), r.rows.count),
                      systemImage: "tray.and.arrow.down.fill")
                    .font(.headline).foregroundStyle(Palette.surface)
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .background(Palette.action,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func errorView(_ key: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.scaled(40)).foregroundStyle(Palette.danger).padding(.top, 24)
            Text(LocalizedStringKey(key))
                .font(.subheadline).foregroundStyle(Palette.ink).multilineTextAlignment(.center)
            Button { showPicker = true } label: {
                Label("csv.import.choose", systemImage: "folder")
                    .font(.headline).foregroundStyle(Palette.surface)
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .background(Palette.action,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle())
        }
    }

    private func doneView(_ n: Int) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.seal.fill")
                .font(.scaled(48)).foregroundStyle(Palette.accent).padding(.top, 24)
            Text(verbatim: String(format: String(localized: "csv.import.done"), n))
                .font(.title3.weight(.bold)).foregroundStyle(Palette.ink)
            Button { dismiss() } label: {
                Text("done")
                    .font(.headline).foregroundStyle(Palette.surface)
                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                    .background(Palette.action,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle())
        }
    }

    // ── Logika ───────────────────────────────────────────────────────
    private func handlePick(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url),
                  let text = String(data: data, encoding: .utf8)
                          ?? String(data: data, encoding: .isoLatin1) else {
                state = .error("csv.import.error.read"); return
            }
            let res = FuelCSV.parse(text)
            if let key = res.errorKey { state = .error(key) } else { state = .parsed(res) }
        case .failure:
            state = .error("csv.import.error.read")
        }
    }

    private func performImport(_ rows: [ParsedFuelRow]) {
        for r in rows {
            let e = FuelEntry(date: r.date, km: r.km, liters: r.liters,
                              pricePerLiter: r.pricePerLiter, fullTank: r.fullTank, station: r.station)
            ctx.insert(e); e.vehicle = vehicle
        }
        try? ctx.save()
        state = .done(rows.count)
    }
}
