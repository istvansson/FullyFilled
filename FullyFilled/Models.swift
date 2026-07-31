import Foundation
import SwiftUI
import SwiftData

// MARK: - Emlékeztető típus (Codable → SwiftData el tudja tárolni)
// MARK: - Emlékeztető trigger típus
enum ReminderTriggerType: String, Codable {
    case date       // csak dátum alapú (eredeti)
    case odometer   // km-állás alapú
    case both       // amelyik előbb jön
}

// MARK: - Emlékeztető típus (Codable → SwiftData el tudja tárolni)
enum ReminderType: String, Codable, CaseIterable, Identifiable {
    case inspection, service, insurance, vignette
    case oilChange, tireChange, airFilter, brakes, timing
    var id: String { rawValue }

    var label: String {
        switch self {
        case .inspection: return NSLocalizedString("rem.type.inspection", comment: "")
        case .service:    return NSLocalizedString("rem.type.service", comment: "")
        case .insurance:  return NSLocalizedString("rem.type.insurance", comment: "")
        case .vignette:   return NSLocalizedString("rem.type.vignette", comment: "")
        case .oilChange:  return NSLocalizedString("rem.type.oil", comment: "")
        case .tireChange: return NSLocalizedString("rem.type.tire", comment: "")
        case .airFilter:  return NSLocalizedString("rem.type.airfilter", comment: "")
        case .brakes:     return NSLocalizedString("rem.type.brakes", comment: "")
        case .timing:     return NSLocalizedString("rem.type.timing", comment: "")
        }
    }
    var systemImage: String {
        switch self {
        case .inspection: return "checkmark.seal"
        case .service:    return "wrench.adjustable"
        case .insurance:  return "shield.lefthalf.filled"
        case .vignette:   return "ticket.fill"
        case .oilChange:  return "drop.fill"
        case .tireChange: return "circle.fill"
        case .airFilter:  return "wind"
        case .brakes:     return "stop.fill"
        case .timing:     return "timer"
        }
    }
    var color: Color {
        switch self {
        case .inspection: return Palette.accent
        case .service:    return Color(hex: "8B7355")
        case .insurance:  return Color(hex: "4A7A96")
        case .vignette:   return Color(hex: "5C6FA8")
        case .oilChange:  return Palette.peak
        case .tireChange: return Color(hex: "75808A")
        case .airFilter:  return Color(hex: "5E8B74")
        case .brakes:     return Palette.danger
        case .timing:     return Color(hex: "8A6FA8")
        }
    }
    var soft: Color {
        switch self {
        case .inspection: return Palette.accentSoft
        case .service:    return Color(hex: "F0EAE2")
        case .insurance:  return Color(hex: "E3EEF4")
        case .vignette:   return Color(hex: "E6EAF6")
        case .oilChange:  return Palette.peakSoft
        case .tireChange: return Color(hex: "EDEDEA")
        case .airFilter:  return Color(hex: "E4EFE8")
        case .brakes:     return Palette.dangerSoft
        case .timing:     return Color(hex: "EEE8F4")
        }
    }
    /// Alapértelmezett km-intervallum (ha km-alapú emlékeztetőt hoznak létre)
    var defaultIntervalKm: Int? {
        switch self {
        case .oilChange:  return 10000
        case .tireChange: return 40000
        case .airFilter:  return 20000
        case .brakes:     return 40000
        case .timing:     return 60000
        default:          return nil
        }
    }
    /// Ajánlott figyelmeztető küszöb km-ben
    var defaultWarningKm: Int {
        switch self {
        case .timing: return 2000
        default:      return 1000
        }
    }
    var supportsOdometer: Bool { defaultIntervalKm != nil }
}

// MARK: - Jármű (a kapcsolatok gazdája)
@Model
final class Vehicle {
    var id: UUID = UUID()
    var name: String = ""
    var trim: String = ""          // pl. "2.0 TDI"
    var fuelKind: String = "Petrol"    // English raw value – never display directly
    var plate: String = ""
    var km: Int = 0
    var colorHex: String = "23445C"
    /// Tanktérfogat literben, ha a felhasználó megadta. Opcionális:
    /// nil esetén a `estimatedTankCapacityL` becslésre esünk vissza.
    /// (CloudKit-kompatibilis: opcionális, alapérték nil.)
    var tankCapacityL: Double? = nil

    // Egy jármű törlése kaszkádként viszi a hozzá tartozó bejegyzéseket.
    @Relationship(deleteRule: .cascade, inverse: \FuelEntry.vehicle)
    var fuelEntries: [FuelEntry] = []
    @Relationship(deleteRule: .cascade, inverse: \Reminder.vehicle)
    var reminders: [Reminder] = []
    @Relationship(deleteRule: .cascade, inverse: \ServiceRecord.vehicle)
    var services: [ServiceRecord] = []
    @Relationship(deleteRule: .cascade, inverse: \BusinessTrip.vehicle)
    var businessTrips: [BusinessTrip] = []
    @Relationship(deleteRule: .cascade, inverse: \Expense.vehicle)
    var expenses: [Expense] = []

    init(id: UUID = UUID(), name: String, trim: String, fuelKind: String,
         plate: String, km: Int, colorHex: String, tankCapacityL: Double? = nil) {
        self.id = id; self.name = name; self.trim = trim; self.fuelKind = fuelKind
        self.plate = plate; self.km = km; self.colorHex = colorHex
        self.tankCapacityL = tankCapacityL
    }

    // MARK: Megjelenítés
    var color: Color { Color(hex: colorHex) }

    /// Megjelenítési célra lokalizált üzemanyag-típusnév.
    /// Az adatbázisban semleges angol kulcs van tárolva ("Petrol", "Diesel", …).
    var localizedFuelKind: String {
        switch fuelKind {
        case "Petrol":   return NSLocalizedString("fk.petrol", comment: "")
        case "Diesel":   return NSLocalizedString("fk.diesel", comment: "")
        case "Electric": return NSLocalizedString("fk.electric", comment: "")
        case "Hybrid":   return NSLocalizedString("fk.hybrid", comment: "")
        default:         return fuelKind   // ismeretlen / régi adat
        }
    }
    var subtitle: String { trim.isEmpty ? localizedFuelKind : "\(trim) · \(localizedFuelKind)" }

    // MARK: Származtatott listák
    var entriesSorted: [FuelEntry]  { fuelEntries.sorted { $0.date > $1.date } }
    /// Emlékeztetők rendezve: előbb az overdue, majd a warning-közeliek, aztán a többiek.
    var remindersSorted: [Reminder] {
        reminders.sorted {
            let aS = $0.status(currentKm: currentKm)
            let bS = $1.status(currentKm: currentKm)
            if aS != bS {
                let order: [Reminder.Status: Int] = [.overdue: 0, .warning: 1, .ok: 2]
                return (order[aS] ?? 2) < (order[bS] ?? 2)
            }
            return $0.daysUntil < $1.daysUntil
        }
    }
    var servicesSorted: [ServiceRecord] { services.sorted { $0.date > $1.date } }

    // MARK: Fogyasztás (tanktól tankig, tele tankot feltételezve)
    /// Fogyasztás (l/100km) egy adott bejegyzéshez a kilométeróra-módszerrel.
    ///
    /// Helyes horgonyzás: csak TELI tanknál értelmezhető, az ELŐZŐ teli tanktól
    /// mérve. A két teli tank közötti részleges tankolások literjei beleszámítanak
    /// (azok is elfogytak a megtett távon). Részleges bejegyzésre nil-t adunk –
    /// ott a tank szintje ismeretlen, a szakasz-fogyasztás nem számolható.
    func consumption(for entry: FuelEntry) -> Double? {
        guard entry.fullTank else { return nil }
        let asc = fuelEntries.sorted { $0.km < $1.km }
        guard let idx = asc.firstIndex(where: { $0.id == entry.id }), idx > 0 else { return nil }
        // Előző TELI tank keresése visszafelé
        guard let prevFullIdx = asc[..<idx].lastIndex(where: { $0.fullTank }) else { return nil }
        let dist = entry.km - asc[prevFullIdx].km
        guard dist > 0 else { return nil }
        // Az előző teli tank UTÁNI összes liter (részlegesek + ez a teli)
        let liters = asc[(prevFullIdx + 1)...idx].reduce(0) { $0 + $1.liters }
        return liters / Double(dist) * 100
    }
    /// A legutóbbi ÉRVÉNYES (kiszámítható) fogyasztás. A legfrissebb
    /// bejegyzéstől visszafelé haladva az első nem-nil értéket adja vissza,
    /// így egy frissen felvett, még nem teljes (részleges vagy horgony nélküli)
    /// tankolás nem nullázza az „aktuális fogyasztás" kártyát.
    var latestConsumption: Double? {
        for e in entriesSorted {          // legfrissebb → legrégebbi
            if let c = consumption(for: e) { return c }
        }
        return nil
    }
    var averageConsumption: Double? {
        let v = fuelEntries.compactMap { consumption(for: $0) }
        return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
    }
    var monthlyFuelCost: Double {
        let cal = Calendar.current
        let now = cal.dateComponents([.year, .month], from: Date())
        return fuelEntries.filter {
            let c = cal.dateComponents([.year, .month], from: $0.date)
            return c.year == now.year && c.month == now.month
        }.reduce(0) { $0 + $1.total }
    }
    var totalServiceCost: Double { services.reduce(0) { $0 + $1.cost } }

    // MARK: Üzemeltetési költség (TCO) ───────────────────────────────
    /// Összes üzemanyagköltség (minden tankolás).
    var totalFuelCost: Double { fuelEntries.reduce(0) { $0 + $1.total } }
    /// Összes egyéb kiadás.
    var totalExpenseCost: Double { expenses.reduce(0) { $0 + $1.amount } }
    /// Teljes üzemeltetési költség: üzemanyag + szerviz + egyéb.
    var totalCostOfOwnership: Double { totalFuelCost + totalServiceCost + totalExpenseCost }
    /// A követett táv (km): a legnagyobb és legkisebb km-óraállás különbsége
    /// a tankolásokból. Ez alapján számoljuk a fajlagos (táv/költség) mutatót.
    var trackedDistanceKm: Int {
        let kms = fuelEntries.map { $0.km }
        guard let mn = kms.min(), let mx = kms.max(), mx > mn else { return 0 }
        return mx - mn
    }
    /// A követés első dátuma (bármely rekordból: tankolás, szerviz, kiadás).
    var firstRecordDate: Date? {
        (fuelEntries.map { $0.date } + services.map { $0.date } + expenses.map { $0.date }).min()
    }
    /// Hány hónapja követjük (csak ha ≥ 1 hónap, hogy a havi átlag értelmes legyen).
    var monthsTracked: Double? {
        guard let first = firstRecordDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: first, to: Date()).day ?? 0
        let months = Double(days) / 30.44
        return months >= 1 ? months : nil
    }
    /// Havi átlagos üzemeltetési költség (csak ha legalább 1 hónapnyi adat van).
    var averageMonthlyCost: Double? {
        guard let m = monthsTracked, m > 0 else { return nil }
        return totalCostOfOwnership / m
    }

    // MARK: CO₂ kalkuláció
    /// EU tank-to-wheel koefficiensek (kg CO₂ / liter)
    var co2PerLiter: Double {
        switch fuelKind {
        case "Diesel":   return 2.64
        case "Electric": return 0.0   // közvetlen kibocsátás nulla
        case "Hybrid":   return 2.31  // benzinalap
        default:         return 2.31  // Petrol / ismeretlen
        }
    }
    var isElectric: Bool { fuelKind == "Electric" }

    /// Összes CO₂ (kg) az összes tankolásból
    var totalCO2Kg: Double {
        fuelEntries.reduce(0) { $0 + $1.liters * co2PerLiter }
    }
    /// Havi CO₂ (kg)
    var monthlyCO2Kg: Double {
        let cal = Calendar.current
        let now = cal.dateComponents([.year, .month], from: Date())
        return fuelEntries.filter {
            let c = cal.dateComponents([.year, .month], from: $0.date)
            return c.year == now.year && c.month == now.month
        }.reduce(0) { $0 + $1.liters * co2PerLiter }
    }
    /// Átlagos CO₂ g/km (utolsó 6 teljes tank alapján)
    var averageCO2GPerKm: Double? {
        guard let avgCons = averageConsumption, avgCons > 0 else { return nil }
        return avgCons * co2PerLiter * 10   // l/100km × kg/l × 10 = g/km
    }
    /// CO₂ chart adatok (havi kg)
    var co2ChartData: [ChartPoint] {
        let cal = Calendar.current
        let entries = fuelEntries.sorted { $0.date < $1.date }
        var result: [ChartPoint] = []
        var seen = Set<String>()
        for e in entries {
            let comps = cal.dateComponents([.year, .month], from: e.date)
            guard let y = comps.year, let m = comps.month else { continue }
            let key = "\(y)-\(m)"
            guard !seen.contains(key) else {
                if let idx = result.firstIndex(where: { $0.label == key }) {
                    result[idx] = ChartPoint(label: key,
                        value: result[idx].value + e.liters * co2PerLiter)
                }
                continue
            }
            seen.insert(key)
            let lbl = DateFmt.monthAbbrev.string(from: e.date)
            result.append(ChartPoint(label: lbl, value: e.liters * co2PerLiter))
        }
        return Array(result.suffix(6))
    }

    // MARK: Alias-ok (Screens.swift és Forms.swift ezeket használja)
    /// A legfrissebb ismert km-állás: az utolsó tankolásbejegyzésből,
    /// vagy ha nincs, a manuálisan beírt érték.
    var currentKm: Int {
        fuelEntriesSorted.first?.km ?? km
    }
    var fuelEntriesSorted: [FuelEntry]      { entriesSorted }
    var serviceRecordsSorted: [ServiceRecord] { servicesSorted }
    var lastConsumption: Double             { latestConsumption ?? 0 }
    var consumptionChartData: [ChartPoint]  { recentConsumptionPoints() }
    var monthlyCostChartData: [ChartPoint]  { monthlyCostPoints() }

    // MARK: Tankolás-előrejelzés ─────────────────────────────────────────

    /// Átlagos napi km az összes rögzített tankolásból (legalább 2 bejegyzés kell).
    var avgDailyKm: Double? {
        let sorted = entriesSorted            // legújabb elöl
        guard sorted.count >= 2 else { return nil }
        let newest = sorted.first!
        let oldest = sorted.last!
        let days = Calendar.current.dateComponents([.day],
            from: oldest.date, to: newest.date).day ?? 0
        guard days > 0 else { return nil }
        return Double(newest.km - oldest.km) / Double(days)
    }

    /// Becsült jelenlegi kilométeróra-állás: az utolsó tankolás km-e + az átlagos
    /// napi km × az azóta eltelt napok. Csak ha van átlag és telt el legalább 1 nap.
    /// Az új tankolás-űrlapon javaslatként kínáljuk fel (a felhasználó felülírhatja).
    var estimatedCurrentKm: Int? {
        guard let avg = avgDailyKm, let last = entriesSorted.first else { return nil }
        let days = Calendar.current.dateComponents([.day], from: last.date, to: Date()).day ?? 0
        guard days > 0 else { return nil }
        return last.km + Int((avg * Double(days)).rounded())
    }

    /// Becsült tanktérfogat: a tele-tankos feltöltések maximuma.
    /// Ez tisztán a megfigyelt adatból számol (a felhasználói értéket nem nézi).
    var estimatedTankCapacityL: Double? {
        let fullFills = fuelEntries.filter { $0.fullTank }.map { $0.liters }
        guard !fullFills.isEmpty else { return nil }
        return fullFills.max()
    }

    /// A számításokhoz használt tanktérfogat. A felhasználó által megadott
    /// `tankCapacityL` az elsődleges (pontosabb); ha nincs megadva (vagy ≤ 0),
    /// a `estimatedTankCapacityL` becslésre esünk vissza.
    var effectiveTankCapacityL: Double? {
        if let cap = tankCapacityL, cap > 0 { return cap }
        return estimatedTankCapacityL
    }

    /// Becsült maradék üzemanyag (liter) az utolsó teli tank óta megtett km alapján.
    var estimatedRemainingFuelL: Double? {
        guard
            let lastFull = entriesSorted.first(where: { $0.fullTank }),
            let tankCap  = effectiveTankCapacityL,
            let avgCons  = averageConsumption, avgCons > 0
        else { return nil }
        let kmSinceFull = Double(currentKm - lastFull.km)
        guard kmSinceFull >= 0 else { return nil }
        let consumed = kmSinceFull * avgCons / 100.0
        return max(0, tankCap - consumed)
    }

    /// Becsült hatótávolság km-ben.
    var estimatedRangeKm: Double? {
        guard
            let remaining = estimatedRemainingFuelL,
            let avgCons   = averageConsumption, avgCons > 0
        else { return nil }
        return remaining * 100.0 / avgCons
    }

    /// Becsült napok száma a következő tankolásig (átlagos napi km alapján).
    var estimatedDaysToRefuel: Double? {
        guard
            let rangeKm  = estimatedRangeKm,
            let dailyKm  = avgDailyKm, dailyKm > 0
        else { return nil }
        return rangeKm / dailyKm
    }

    /// Tank szint 0–1 között (a gauge-hez és progressbar-hoz).
    var estimatedTankLevel: Double? {
        guard
            let remaining = estimatedRemainingFuelL,
            let tankCap   = effectiveTankCapacityL, tankCap > 0
        else { return nil }
        return min(remaining / tankCap, 1.0)
    }

    /// Figyelmeztetési szint? (< 25% vagy < 80 km)
    var isLowFuel: Bool {
        if let level = estimatedTankLevel, level < 0.25 { return true }
        if let range = estimatedRangeKm, range < 80      { return true }
        return false
    }

    /// Becsült tankolási dátum (értesítés ütemezéséhez).
    var estimatedRefuelDate: Date? {
        guard let days = estimatedDaysToRefuel, days > 0 else { return nil }
        return Calendar.current.date(byAdding: .second,
            value: Int(days * 86400), to: Date())
    }

    // MARK: Diagramadatok
    func recentConsumptionPoints(_ count: Int = 6) -> [ChartPoint] {
        let asc = fuelEntries.sorted { $0.km < $1.km }
        let pts = asc.compactMap { e -> ChartPoint? in
            consumption(for: e).map { ChartPoint(label: DateFmt.shortDate.string(from: e.date), value: $0) }
        }
        return Array(pts.suffix(count))
    }
    func monthlyCostPoints(_ count: Int = 5) -> [ChartPoint] {
        let cal = Calendar.current
        var result: [ChartPoint] = []
        for i in stride(from: count - 1, through: 0, by: -1) {
            guard let m = cal.date(byAdding: .month, value: -i, to: Date()) else { continue }
            let comp = cal.dateComponents([.year, .month], from: m)
            let total = fuelEntries.filter {
                let c = cal.dateComponents([.year, .month], from: $0.date)
                return c.year == comp.year && c.month == comp.month
            }.reduce(0) { $0 + $1.total }
            result.append(ChartPoint(label: DateFmt.monthAbbrev.string(from: m), value: total))
        }
        return result
    }

    // MARK: Bontható (heti / havi / éves) diagramsorozatok ───────────────
    //
    // A tankolásokat a kiválasztott bontás szerint periódusokba csoportosítjuk,
    // és az utolsó N periódust adjuk vissza időrendben. A fogyasztás a periódus
    // ÁTLAGA, a költség és a CO₂ a periódus ÖSSZEGE.

    /// Egy periódushoz tartozó csoportkulcs az adott bontás szerint.
    private func periodComponents(_ date: Date, _ gran: StatGranularity,
                                  _ cal: Calendar) -> DateComponents {
        switch gran {
        case .weekly:  return cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        case .monthly: return cal.dateComponents([.year, .month], from: date)
        case .yearly:  return cal.dateComponents([.year], from: date)
        }
    }

    /// Stabil string-kulcs a csoportosításhoz.
    private func periodKeyString(_ date: Date, _ gran: StatGranularity,
                                 _ cal: Calendar) -> String {
        let c = periodComponents(date, gran, cal)
        switch gran {
        case .weekly:  return "\(c.yearForWeekOfYear ?? 0)-W\(c.weekOfYear ?? 0)"
        case .monthly: return "\(c.year ?? 0)-\(c.month ?? 0)"
        case .yearly:  return "\(c.year ?? 0)"
        }
    }

    /// Emberi olvasható, lokalizált címke a periódushoz.
    private func periodLabel(_ date: Date, _ gran: StatGranularity,
                             _ cal: Calendar) -> String {
        switch gran {
        case .weekly:
            // A hét kezdőnapja (rövid dátum), pl. „máj. 12."
            let start = cal.date(from: cal.dateComponents(
                [.yearForWeekOfYear, .weekOfYear], from: date)) ?? date
            return DateFmt.shortDate.string(from: start)
        case .monthly:
            return DateFmt.monthAbbrev.string(from: date)
        case .yearly:
            return DateFmt.year.string(from: date)
        }
    }

    /// Csoportosított vödrök időrendben (utolsó `count` periódus).
    private func buckets(_ gran: StatGranularity) -> [(label: String, entries: [FuelEntry])] {
        let cal = Calendar.current
        let asc = fuelEntries.sorted { $0.date < $1.date }
        var order: [String] = []
        var map: [String: (date: Date, entries: [FuelEntry])] = [:]
        for e in asc {
            let key = periodKeyString(e.date, gran, cal)
            if map[key] == nil { map[key] = (e.date, []); order.append(key) }
            map[key]?.entries.append(e)
        }
        return order.suffix(gran.bucketCount).map { key in
            let b = map[key]!
            return (label: periodLabel(b.date, gran, cal), entries: b.entries)
        }
    }

    /// Fogyasztás-sorozat (l/100km, periódusonkénti átlag).
    func consumptionSeries(_ gran: StatGranularity) -> [ChartPoint] {
        buckets(gran).map { b in
            let vals = b.entries.compactMap { consumption(for: $0) }.filter { $0 > 0 }
            let avg = vals.isEmpty ? 0 : vals.reduce(0, +) / Double(vals.count)
            return ChartPoint(label: b.label, value: avg)
        }
    }

    /// Költség-sorozat (periódusonkénti összeg, EUR-ban tárolva).
    func costSeries(_ gran: StatGranularity) -> [ChartPoint] {
        buckets(gran).map { b in
            ChartPoint(label: b.label, value: b.entries.reduce(0) { $0 + $1.total })
        }
    }

    /// CO₂-sorozat (periódusonkénti összeg, kg).
    func co2Series(_ gran: StatGranularity) -> [ChartPoint] {
        buckets(gran).map { b in
            ChartPoint(label: b.label, value: b.entries.reduce(0) { $0 + $1.liters * co2PerLiter })
        }
    }
}

// MARK: - Tankolás
@Model
final class FuelEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var km: Int = 0
    var liters: Double = 0
    var pricePerLiter: Double = 0
    var fullTank: Bool = true
    var station: String = ""
    var vehicle: Vehicle?

    init(id: UUID = UUID(), date: Date, km: Int, liters: Double,
         pricePerLiter: Double, fullTank: Bool, station: String,
         receiptImageData: Data? = nil,
         attachmentData: Data? = nil, attachmentName: String = "") {
        self.id = id; self.date = date; self.km = km; self.liters = liters
        self.pricePerLiter = pricePerLiter; self.fullTank = fullTank; self.station = station
        self.receiptImageData = receiptImageData
        self.attachmentData = attachmentData
        self.attachmentName = attachmentName
    }
    var receiptImageData: Data? = nil  // JPEG, tömörített; CloudKit CKAsset-ként szinkronizálja
    /// Opcionális dokumentum-melléklet (pl. e-mailből vagy Filesból feltöltött PDF
    /// nyugta). `attachmentName` üres = nincs csatolmány. Külön külső tárolóban.
    @Attribute(.externalStorage) var attachmentData: Data? = nil
    var attachmentName: String = ""
    var total: Double { liters * pricePerLiter }
    // Alias – Screens.swift és Forms.swift ezen a néven hivatkozik rá
    var totalCost: Double { total }
    /// A tankot megelőző tankolástól számított fogyasztás (l/100km) – nil ha nem számítható
    var consumption: Double { vehicle?.consumption(for: self) ?? 0 }
    /// CO₂ kibocsátás ennél a tankolásnál (kg)
    var co2Kg: Double { liters * (vehicle?.co2PerLiter ?? 2.31) }
    /// CO₂ g/km (ha ismert a fogyasztás)
    var co2GPerKm: Double {
        let c = consumption
        guard c > 0, let ppl = vehicle?.co2PerLiter else { return 0 }
        return c * ppl * 10
    }
}

// MARK: - Emlékeztető
@Model
final class Reminder {
    var id: UUID = UUID()
    var type: ReminderType = ReminderType.inspection
    var title: String = ""
    var dueDate: Date = Date()
    var note: String = ""
    var vehicle: Vehicle?

    // ── Km-alapú emlékeztető mezők (opcionális, alapérték = csak dátum) ──
    var triggerType: ReminderTriggerType = ReminderTriggerType.date
    var lastServiceKm: Int = 0       // az utolsó elvégzett karbantartás km-állása
    var intervalKm: Int = 10000      // ismétlési intervallum km-ben
    var warningKm: Int = 1000        // ennyivel előbb figyelmeztet

    init(id: UUID = UUID(), type: ReminderType, title: String, dueDate: Date, note: String,
         triggerType: ReminderTriggerType = .date,
         lastServiceKm: Int = 0, intervalKm: Int = 10000, warningKm: Int = 1000) {
        self.id = id; self.type = type; self.title = title
        self.dueDate = dueDate; self.note = note
        self.triggerType = triggerType
        self.lastServiceKm = lastServiceKm
        self.intervalKm = intervalKm
        self.warningKm = warningKm
    }

    // ── Dátum-alapú számítások ──────────────────────────────────────────
    var daysUntil: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: Date()),
                                  to: cal.startOfDay(for: dueDate)).day ?? 0
    }

    // ── Km-alapú számítások ─────────────────────────────────────────────
    var nextDueKm: Int { lastServiceKm + intervalKm }

    /// Hány km van még a következő esedékességig (negatív = lejárt)
    func kmUntilDue(currentKm: Int) -> Int { nextDueKm - currentKm }

    /// Haladás 0–1 között (a progressbar-hoz)
    func progress(currentKm: Int) -> Double {
        guard intervalKm > 0 else { return 0 }
        let done = currentKm - lastServiceKm
        return min(max(Double(done) / Double(intervalKm), 0), 1)
    }

    /// Figyelmeztetés szükséges?
    func needsWarning(currentKm: Int) -> Bool {
        kmUntilDue(currentKm: currentKm) <= warningKm
    }

    /// Lejárt?
    func isOverdue(currentKm: Int) -> Bool {
        kmUntilDue(currentKm: currentKm) <= 0
    }

    // ── Kombinált státusz (both trigger esetén) ─────────────────────────
    enum Status { case ok, warning, overdue }

    func status(currentKm: Int) -> Status {
        var dateOverdue  = false; var dateWarning  = false
        var kmOverdue    = false; var kmWarning    = false

        if triggerType == .date || triggerType == .both {
            dateOverdue = daysUntil < 0
            dateWarning = daysUntil <= 14 && !dateOverdue
        }
        if triggerType == .odometer || triggerType == .both {
            kmOverdue = isOverdue(currentKm: currentKm)
            kmWarning = needsWarning(currentKm: currentKm) && !kmOverdue
        }
        if dateOverdue || kmOverdue  { return .overdue }
        if dateWarning || kmWarning  { return .warning }
        return .ok
    }
}

// MARK: - Szervizbejegyzés
@Model
final class ServiceRecord {
    var id: UUID = UUID()
    var date: Date = Date()
    var title: String = ""
    var km: Int = 0
    var cost: Double = 0
    var parts: String = ""
    var shop: String = ""
    var shopPhone: String = ""   // opcionális; tel: URL-en keresztül hívható
    var shopAddress: String = "" // opcionális; Maps-ben navigálható
    /// Opcionális számlafotó (≤500 KB JPEG, hossz ≤ 1200 px). Lazy migration:
    /// új mező, a meglévő bejegyzések `nil`-lel egyszerűen elindulnak.
    @Attribute(.externalStorage) var receiptImageData: Data? = nil
    /// Opcionális dokumentum-melléklet (PDF, szöveges fájl stb.). Az
    /// `attachmentName` üres = nincs csatolmány. Külön tárolóban.
    @Attribute(.externalStorage) var attachmentData: Data? = nil
    var attachmentName: String = ""
    var vehicle: Vehicle?

    init(id: UUID = UUID(), date: Date, title: String, km: Int,
         cost: Double, parts: String, shop: String,
         shopPhone: String = "", shopAddress: String = "",
         receiptImageData: Data? = nil,
         attachmentData: Data? = nil, attachmentName: String = "") {
        self.id = id; self.date = date; self.title = title; self.km = km
        self.cost = cost; self.parts = parts; self.shop = shop
        self.shopPhone = shopPhone; self.shopAddress = shopAddress
        self.receiptImageData = receiptImageData
        self.attachmentData = attachmentData
        self.attachmentName = attachmentName
    }
}

// MARK: - Üzleti út (km-pénz / kilométernapló)
@Model
final class BusinessTrip {
    var id: UUID = UUID()
    var date: Date = Date()
    var purpose: String = ""        // pl. "Ügyfél látogatás"
    var from: String = ""           // induló helyszín (opcionális)
    var to: String = ""             // célállomás (opcionális)
    var distanceKm: Double = 0      // mindig km-ben tárolva
    var isReturn: Bool = false      // oda-vissza? 2× a távolság a számításban
    var ratePerKm: Double = 0.42    // érvényes km-pénz ráta (€/km-ben tárolva)
    var vehicle: Vehicle?

    init(id: UUID = UUID(), date: Date = Date(), purpose: String,
         from: String = "", to: String = "",
         distanceKm: Double, isReturn: Bool = false, ratePerKm: Double) {
        self.id = id; self.date = date; self.purpose = purpose
        self.from = from; self.to = to
        self.distanceKm = distanceKm; self.isReturn = isReturn
        self.ratePerKm = ratePerKm
    }

    /// A ténylegesen elszámolható távolság (oda-vissza esetén duplázva)
    var billableDistanceKm: Double { isReturn ? distanceKm * 2 : distanceKm }
    /// Elszámolható összeg (€)
    var deductibleAmount: Double { billableDistanceKm * ratePerKm }
}

// MARK: - Kiadás kategória
enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case parking, insurance, vignette, carWash, tire, tax, repair, other
    var id: String { rawValue }

    var label: String {
        switch self {
        case .parking:   return NSLocalizedString("exp.cat.parking", comment: "")
        case .insurance: return NSLocalizedString("exp.cat.insurance", comment: "")
        case .vignette:  return NSLocalizedString("exp.cat.vignette", comment: "")
        case .carWash:   return NSLocalizedString("exp.cat.carwash", comment: "")
        case .tire:      return NSLocalizedString("exp.cat.tire", comment: "")
        case .tax:       return NSLocalizedString("exp.cat.tax", comment: "")
        case .repair:    return NSLocalizedString("exp.cat.repair", comment: "")
        case .other:     return NSLocalizedString("exp.cat.other", comment: "")
        }
    }
    var systemImage: String {
        switch self {
        case .parking:   return "parkingsign"
        case .insurance: return "umbrella.fill"
        case .vignette:  return "road.lanes.curved.right"
        case .carWash:   return "sparkles"
        case .tire:      return "circle.dashed"
        case .tax:       return "building.columns.fill"
        case .repair:    return "wrench.and.screwdriver.fill"
        case .other:     return "creditcard.fill"
        }
    }
    var color: Color {
        switch self {
        case .parking:   return Color(hex: "4A7A96")
        case .insurance: return Color(hex: "5E8B74")
        case .vignette:  return Color(hex: "5C6FA8")
        case .carWash:   return Color(hex: "4E96A8")
        case .tire:      return Color(hex: "75808A")
        case .tax:       return Color(hex: "8A6FA8")
        case .repair:    return Color(hex: "8B7355")
        case .other:     return Palette.sub
        }
    }
    var soft: Color {
        switch self {
        case .parking:   return Color(hex: "E3EEF4")
        case .insurance: return Color(hex: "E4EFE8")
        case .vignette:  return Color(hex: "E6EAF6")
        case .carWash:   return Color(hex: "E2F0F3")
        case .tire:      return Color(hex: "EDEDEA")
        case .tax:       return Color(hex: "EEE8F4")
        case .repair:    return Color(hex: "F0EAE2")
        case .other:     return Color(hex: "EDEDEA")
        }
    }
}

// MARK: - Egyéb kiadás
@Model
final class Expense {
    var id: UUID = UUID()
    var date: Date = Date()
    var category: ExpenseCategory = ExpenseCategory.other
    var title: String = ""
    var amount: Double = 0         // EUR-ban tárolva
    var note: String = ""
    var vehicle: Vehicle?

    init(id: UUID = UUID(), date: Date = Date(), category: ExpenseCategory,
         title: String, amount: Double, note: String = "") {
        self.id = id; self.date = date; self.category = category
        self.title = title; self.amount = amount; self.note = note
    }
}

// MARK: - Diagrampont (csak memóriában, a Charts-hoz)
struct ChartPoint: Identifiable {
    let id = UUID()
    let label: String
    let value: Double
}

// MARK: - Statisztikai bontás (heti / havi / éves)
enum StatGranularity: String, CaseIterable, Identifiable {
    case weekly, monthly, yearly
    var id: String { rawValue }

    var labelKey: LocalizedStringKey {
        switch self {
        case .weekly:  return "st.gran.weekly"
        case .monthly: return "st.gran.monthly"
        case .yearly:  return "st.gran.yearly"
        }
    }

    /// Hány periódust mutatunk az adott bontásnál.
    var bucketCount: Int {
        switch self {
        case .weekly:  return 8
        case .monthly: return 6
        case .yearly:  return 5
        }
    }
}

// MARK: - UI-állapot: melyik jármű az aktív + melyik főtab van kiválasztva
@Observable
final class AppState {
    private static let selectedVehicleKey = "app.selectedVehicleID"

    /// A kiválasztott jármű azonosítója. Perzisztáljuk a UserDefaults-ba, így
    /// az app újraindításakor a legutóbb választott autót töltjük vissza.
    var selectedVehicleID: UUID? {
        didSet {
            if let id = selectedVehicleID {
                UserDefaults.standard.set(id.uuidString, forKey: Self.selectedVehicleKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.selectedVehicleKey)
            }
        }
    }
    /// A legutóbb mentett tankolás – a napló-sor felvillantásához (átmeneti).
    var lastSavedEntryID: UUID?
    /// Főképernyő tab indexe (0 = Áttekintés, 1 = Emlékeztetők, 2 = Szerviz, 3 = Statisztika)
    var selectedTab: Int = 0

    init() {
        if let raw = UserDefaults.standard.string(forKey: Self.selectedVehicleKey) {
            selectedVehicleID = UUID(uuidString: raw)
        }
    }
}

// MARK: - Dátumformázók
// Computed property-k, hogy az in-app nyelvváltás AZONNAL érvényesüljön
// (a korábbi `static let` az első hozzáféréskor lefagyasztotta a locale-t).
enum DateFmt {
    /// Az in-app választott nyelv locale-je. Rendszer-követés esetén `.current`.
    private static var currentLocale: Locale {
        let code = UserDefaults.standard.string(forKey: LanguageManager.storageKey)
            ?? LanguageManager.systemValue
        return code == LanguageManager.systemValue ? .current : Locale(identifier: code)
    }

    static var shortDate: DateFormatter {
        let f = DateFormatter()
        f.locale = currentLocale
        f.setLocalizedDateFormatFromTemplate("MMMd")
        return f
    }
    static var monthAbbrev: DateFormatter {
        let f = DateFormatter()
        f.locale = currentLocale
        f.setLocalizedDateFormatFromTemplate("MMM")
        return f
    }
    static var year: DateFormatter {
        let f = DateFormatter()
        f.locale = currentLocale
        f.setLocalizedDateFormatFromTemplate("yyyy")
        return f
    }
    static var longDate: DateFormatter {
        let f = DateFormatter()
        f.locale = currentLocale
        f.dateStyle = .medium
        return f
    }
}

// MARK: - Kezdeti adatok (csak az első indításkor fut le)
enum SeedData {
    static func insert(into ctx: ModelContext) {
        func day(_ o: Int) -> Date { Calendar.current.date(byAdding: .day, value: o, to: Date()) ?? Date() }

        let a4 = Vehicle(name: "Audi A4", trim: "2.0 TDI", fuelKind: "Diesel", plate: "W-12345A", km: 184230, colorHex: "23445C")
        let polo = Vehicle(name: "VW Polo", trim: "1.0 TSI", fuelKind: "Petrol", plate: "W-88210B", km: 96540, colorHex: "C77F2E")
        let id3 = Vehicle(name: "VW ID.3", trim: "Pro", fuelKind: "Electric", plate: "W-44071C", km: 21330, colorHex: "5E8B74")
        [a4, polo, id3].forEach { ctx.insert($0) }

        func fuel(_ v: Vehicle, _ d: Int, _ km: Int, _ l: Double, _ p: Double, _ s: String) {
            let e = FuelEntry(date: day(d), km: km, liters: l, pricePerLiter: p, fullTank: true, station: s)
            ctx.insert(e); e.vehicle = v
        }
        fuel(a4, -140, 178900, 42.0, 1.679, "OMV Wien")
        fuel(a4, -126, 179540, 39.5, 1.699, "Shell Graz")
        fuel(a4, -112, 180210, 41.8, 1.665, "BP Linz")
        fuel(a4,  -98, 180880, 40.2, 1.712, "OMV Salzburg")
        fuel(a4,  -84, 181520, 43.1, 1.689, "Eni Wien")
        fuel(a4,  -70, 182180, 38.7, 1.705, "Shell A2")
        fuel(a4,  -56, 182810, 42.5, 1.659, "OMV Wien")
        fuel(a4,  -42, 183470, 40.9, 1.699, "BP Graz")
        fuel(a4,  -28, 184050, 39.8, 1.719, "Jet Wien")
        fuel(a4,  -12, 184230, 41.2, 1.689, "OMV Wien")
        fuel(polo, -30, 96200, 32.0, 1.749, "OMV Wien")
        fuel(polo, -10, 96540, 30.5, 1.759, "Shell")
        // ID.3 szándékosan üres → üres állapot demója

        func rem(_ v: Vehicle, _ t: ReminderType, _ title: String, _ d: Int, _ note: String) {
            let r = Reminder(type: t, title: title, dueDate: day(d), note: note)
            ctx.insert(r); r.vehicle = v
        }
        rem(a4, .inspection, "§57a roadworthy test",   14, "Due at 184,230 km")
        rem(a4, .oilChange,  "Oil & filter change",    32, "~187,000 km or 12 months")
        rem(a4, .insurance,  "Car insurance renewal",  91, "Annual premium")
        rem(a4, .tireChange, "Winter tyre swap",       -3, "Seasonal")
        rem(a4, .brakes,     "Brake pad inspection",   45, "Front pads ~30%")
        rem(a4, .vignette,   "Motorway vignette",      60, "Annual · Austria")
        rem(a4, .airFilter,  "Air filter replacement", 120, "Every 30,000 km")
        rem(a4, .timing,     "Timing belt check",      200, "Approaching interval")
        rem(a4, .service,    "Major service",          75, "Inspection + fluids")
        rem(a4, .inspection, "Emissions test",         -10, "Overdue")
        rem(polo, .service,  "Brake inspection",       20, "—")
        rem(id3, .inspection, "Első §57a vizsga",            220, "3 év után")

        func srv(_ v: Vehicle, _ d: Int, _ title: String, _ km: Int, _ cost: Double, _ parts: String, _ shop: String) {
            let s = ServiceRecord(date: day(d), title: title, km: km, cost: cost, parts: parts, shop: shop)
            ctx.insert(s); s.vehicle = v
        }
        srv(a4, -440, "Roadworthy + exhaust", 165900, 95.0,  "Pickerl sticker",            "Auto Müller, Wien")
        srv(a4, -380, "Rear brake discs",     172500, 298.0, "Brembo discs + pads",        "Auto Müller, Wien")
        srv(a4, -330, "Air-con service",      174300, 129.0, "Refrigerant refill",         "Klima Service Graz")
        srv(a4, -280, "Battery replacement",  175800, 178.0, "Varta AGM 70Ah",             "ÖAMTC Wien")
        srv(a4, -230, "Wiper blades",         177200, 38.0,  "Bosch Aerotwin",             "ATU Wien")
        srv(a4, -190, "Major service",        178400, 642.0, "Oil, 3 filters, brake fluid","Auto Müller, Wien")
        srv(a4, -160, "Tyre rotation",        180100, 45.0,  "—",                          "Reifen Profi")
        srv(a4, -120, "Front brake pads",     181000, 245.0, "Bosch pads + discs",         "Auto Müller, Wien")
        srv(a4,  -75, "Brake fluid flush",    182600, 95.0,  "DOT4 fluid",                 "ÖAMTC Wien")
        srv(a4,  -30, "Oil & filter change",  183900, 189.0, "5W-30 oil, oil filter",      "Auto Müller, Wien")
        srv(polo, -120, "Oil change",          92000, 180.0, "Oil + filter",               "OMV Service")

        // ── Üzleti utak (kilométernapló) ──────────────────────────────
        func trip(_ v: Vehicle, _ d: Int, _ purpose: String, _ from: String,
                  _ to: String, _ km: Double, _ ret: Bool) {
            let t = BusinessTrip(date: day(d), purpose: purpose, from: from, to: to,
                                 distanceKm: km, isReturn: ret, ratePerKm: 0.42)
            ctx.insert(t); t.vehicle = v
        }
        trip(a4,  -5, "Client meeting", "Vienna", "Linz",            185, true)
        trip(a4, -12, "Site visit",     "Vienna", "Graz",            200, true)
        trip(a4, -19, "Conference",     "Vienna", "Salzburg",        295, false)
        trip(a4, -26, "Supplier audit", "Vienna", "Wiener Neustadt",  50, true)
        trip(a4, -33, "Training",       "Vienna", "St. Pölten",       65, true)
        trip(a4, -40, "Trade fair",     "Vienna", "Innsbruck",       475, false)
        trip(a4, -47, "Customer demo",  "Vienna", "Eisenstadt",       60, true)
        trip(a4, -54, "Branch visit",   "Vienna", "Klagenfurt",      310, false)
        trip(a4, -61, "Workshop",       "Vienna", "Krems",            75, true)
        trip(a4, -68, "Sales call",     "Vienna", "Baden",            30, true)

        // ── Egyéb kiadások ────────────────────────────────────────────
        func exp(_ v: Vehicle, _ d: Int, _ cat: ExpenseCategory,
                 _ title: String, _ amount: Double, _ note: String) {
            let e = Expense(date: day(d), category: cat, title: title, amount: amount, note: note)
            ctx.insert(e); e.vehicle = v
        }
        exp(a4,   -2, .parking,   "Airport parking",        48.0,  "3 days")
        exp(a4,   -8, .carWash,   "Premium wash",           19.5,  "Hand wash")
        exp(a4,  -15, .vignette,  "Motorway vignette",      96.4,  "Annual · Austria")
        exp(a4,  -22, .parking,   "City garage",            12.0,  "Downtown")
        exp(a4,  -30, .tire,      "Winter tyre storage",    60.0,  "Seasonal")
        exp(a4,  -45, .insurance, "Insurance instalment",  142.0,  "Quarterly")
        exp(a4,  -60, .tax,       "Vehicle tax",           220.0,  "Annual")
        exp(a4,  -80, .repair,    "Windscreen chip repair", 89.0,  "Stone chip")
        exp(a4, -100, .carWash,   "Interior detailing",     75.0,  "Full clean")
        exp(a4, -130, .other,     "Roadside assistance",    55.0,  "Membership")

        try? ctx.save()
    }
}
