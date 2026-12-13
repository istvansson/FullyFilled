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

    /// Első forgalomba helyezés (Erstzulassung) — a §57a-esedékesség számításához.
    /// Opcionális, alapérték nil (CloudKit-kompatibilis).
    var firstRegistration: Date? = nil

    // Egy jármű törlése kaszkádként viszi a hozzá tartozó bejegyzéseket.
    //
    // CLOUDKIT: a CloudKit-szinkron csak OPCIONÁLIS relációkat fogad el. A korábbi
    // nem-opcionális tömbök miatt a CloudKit-os ModelContainer létrehozása hibára
    // futott, és az app csendben a helyi tárolóra esett vissza (a szinkron sosem
    // működött volna). A tárolt relációk ezért opcionálisak (`…Rel`), az
    // `originalName` megőrzi a meglévő helyi adatokat, a régi nevű számított
    // tulajdonságok pedig változatlan API-t adnak a kód többi részének.
    @Relationship(deleteRule: .cascade, originalName: "fuelEntries", inverse: \FuelEntry.vehicle)
    var fuelEntriesRel: [FuelEntry]? = []
    @Relationship(deleteRule: .cascade, originalName: "reminders", inverse: \Reminder.vehicle)
    var remindersRel: [Reminder]? = []
    @Relationship(deleteRule: .cascade, originalName: "services", inverse: \ServiceRecord.vehicle)
    var servicesRel: [ServiceRecord]? = []
    @Relationship(deleteRule: .cascade, originalName: "businessTrips", inverse: \BusinessTrip.vehicle)
    var businessTripsRel: [BusinessTrip]? = []
    @Relationship(deleteRule: .cascade, originalName: "expenses", inverse: \Expense.vehicle)
    var expensesRel: [Expense]? = []

    var fuelEntries: [FuelEntry] {
        get { fuelEntriesRel ?? [] }
        set { fuelEntriesRel = newValue }
    }
    var reminders: [Reminder] {
        get { remindersRel ?? [] }
        set { remindersRel = newValue }
    }
    var services: [ServiceRecord] {
        get { servicesRel ?? [] }
        set { servicesRel = newValue }
    }
    var businessTrips: [BusinessTrip] {
        get { businessTripsRel ?? [] }
        set { businessTripsRel = newValue }
    }
    var expenses: [Expense] {
        get { expensesRel ?? [] }
        set { expensesRel = newValue }
    }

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
    var ratePerKm: Double = 0.50    // érvényes km-pénz ráta (€/km) — = MileageRules.defaultRateAT
    var vehicle: Vehicle?

    // ── Fahrtenbuch-mezők (osztrák elvárás: km-óraállás az út elején és végén,
    //    konkrét üzleti partner, időben vezetett és nyomon követhető napló) ──
    var odometerStart: Int? = nil   // km-óraállás indulásnál
    var odometerEnd: Int? = nil     // km-óraállás érkezéskor (oda-vissza: a visszaérkezéskor)
    var partner: String = ""        // üzleti partner / ügyfél neve
    var createdAt: Date = Date()    // a rögzítés időpontja (az utólagos rögzítés jelzéséhez)
    /// Változásnapló: minden mentett módosítás egy sora ("ISO-dátum · mező: régi → új").
    var changeLog: [String] = []

    init(id: UUID = UUID(), date: Date = Date(), purpose: String,
         from: String = "", to: String = "",
         distanceKm: Double, isReturn: Bool = false, ratePerKm: Double,
         odometerStart: Int? = nil, odometerEnd: Int? = nil, partner: String = "") {
        self.id = id; self.date = date; self.purpose = purpose
        self.from = from; self.to = to
        self.distanceKm = distanceKm; self.isReturn = isReturn
        self.ratePerKm = ratePerKm
        self.odometerStart = odometerStart; self.odometerEnd = odometerEnd
        self.partner = partner
        self.createdAt = Date()
    }

    /// A ténylegesen elszámolható távolság (oda-vissza esetén duplázva)
    var billableDistanceKm: Double { isReturn ? distanceKm * 2 : distanceKm }
    /// Elszámolható összeg (€)
    var deductibleAmount: Double { billableDistanceKm * ratePerKm }

    /// Utólag rögzített-e (az út után több mint `MileageRules.lateEntryDays` nappal).
    var isLateEntry: Bool {
        createdAt.timeIntervalSince(date) > Double(MileageRules.lateEntryDays) * 86_400
    }
    /// Módosították-e a rögzítés után.
    var wasEdited: Bool { !changeLog.isEmpty }
}

// MARK: - Kilométerpénz-szabályok (Ausztria)
/// Az amtliches Kilometergeld PKW-ra: 0,50 €/km 2025. január 1. óta (2024-ig 0,42 €/km),
/// évente legfeljebb 30 000 km-ig adómentes. Forrás: oesterreich.gv.at (Pendlerpauschale
/// und Kilometergeld). A felhasználó minden úton felülírhatja a tételt.
enum MileageRules {
    static let defaultRateAT: Double = 0.50
    static let legacyRateAT: Double  = 0.42          // 2024. december 31-ig
    static let rateChangeAT: Date = {
        var c = DateComponents(); c.year = 2025; c.month = 1; c.day = 1
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSince1970: 1_735_689_600)
    }()
    /// Évi adómentes plafon km-ben (AT).
    static let annualCapKmAT: Double = 30_000
    /// Ennyi nap után számít egy bejegyzés utólagos rögzítésnek.
    static let lateEntryDays = 7

    /// Az út dátumához tartozó osztrák alaptétel (régi utakhoz a 2024-es érték).
    static func rateAT(for date: Date) -> Double {
        date < rateChangeAT ? legacyRateAT : defaultRateAT
    }

    /// Adott naptári év elszámolható km-jei.
    static func billableKm(in year: Int, trips: [BusinessTrip], calendar: Calendar = .current) -> Double {
        trips.filter { calendar.component(.year, from: $0.date) == year }
             .reduce(0) { $0 + $1.billableDistanceKm }
    }

    /// A plafon fölötti km-ek száma (0, ha nincs túllépés).
    static func kmOverCap(in year: Int, trips: [BusinessTrip], calendar: Calendar = .current) -> Double {
        max(0, billableKm(in: year, trips: trips, calendar: calendar) - annualCapKmAT)
    }
}

// MARK: - Út-változásnapló
/// Egy út mentett módosításainak rögzítése a `BusinessTrip.changeLog`-ba.
/// Sorformátum: `ISO-időbélyeg|mezőkulcs|régi|új` (a mezőkulcs nyelvfüggetlen,
/// megjelenítéskor lokalizáljuk), így a napló bármely app-nyelven olvasható marad.
struct TripChangeLog {
    let trip: BusinessTrip
    private var lines: [String] = []

    init(trip: BusinessTrip) { self.trip = trip }

    mutating func track(_ field: String, _ old: String, _ new: String) {
        guard old != new else { return }
        let stamp = ISO8601DateFormatter().string(from: Date())
        lines.append([stamp, field, Self.clean(old), Self.clean(new)].joined(separator: "|"))
    }

    func commit() {
        guard !lines.isEmpty else { return }
        trip.changeLog.append(contentsOf: lines)
    }

    private static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ")
    }

    struct Entry {
        let date: Date?
        let field: String
        let old: String
        let new: String
    }

    static func parse(_ line: String) -> Entry? {
        let p = line.components(separatedBy: "|")
        guard p.count == 4 else { return nil }
        return Entry(date: ISO8601DateFormatter().date(from: p[0]), field: p[1], old: p[2], new: p[3])
    }

    /// A mezőkulcs lokalizált címkéje (a meglévő űrlap-címkéket használja).
    static func fieldLabel(_ key: String) -> String {
        switch key {
        case "date":     return NSLocalizedString("fuel.date", comment: "")
        case "purpose":  return NSLocalizedString("mileage.purpose", comment: "")
        case "partner":  return NSLocalizedString("trip.partner", comment: "")
        case "from":     return NSLocalizedString("mileage.from", comment: "")
        case "to":       return NSLocalizedString("mileage.to", comment: "")
        case "distance": return NSLocalizedString("mileage.distance", comment: "")
        case "return":   return NSLocalizedString("mileage.return.label", comment: "")
        case "rate":     return NSLocalizedString("mileage.rate", comment: "")
        case "odoStart": return NSLocalizedString("trip.odo.start", comment: "")
        case "odoEnd":   return NSLocalizedString("trip.odo.end", comment: "")
        default:         return key
        }
    }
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
/// Demóadat — KIZÁRÓLAG DEBUG buildben fut (lásd RootView). Screenshot-minőségű:
/// reális osztrák értékek (2026-os árak, 0,50 €/km Kilometergeld, 2026-os
/// éves matrica 106,80 €), nincs kiugró fogyasztás és nincs lejárt határidő.
/// Nyelve az app nyelvét követi (de / en / hu, egyébként angol), így a német
/// App Store-screenshotok német tartalommal készülnek.
enum SeedData {
    private static var lang: String {
        let stored = UserDefaults.standard.string(forKey: LanguageManager.storageKey)
        let code = (stored == nil || stored == LanguageManager.systemValue)
            ? (Locale.preferredLanguages.first ?? "en") : (stored ?? "en")
        let base = String(code.prefix(2))
        return ["de", "hu"].contains(base) ? base : "en"
    }

    /// (de, en, hu) hármasból az aktuális nyelvű szöveg.
    private static func t(_ de: String, _ en: String, _ hu: String) -> String {
        switch lang { case "de": return de; case "hu": return hu; default: return en }
    }

    static func insert(into ctx: ModelContext) {
        let cal = Calendar.current
        func day(_ o: Int) -> Date { cal.date(byAdding: .day, value: o, to: Date()) ?? Date() }

        let a4 = Vehicle(name: "Audi A4", trim: "2.0 TDI", fuelKind: "Diesel", plate: "W-12345A", km: 179900, colorHex: "23445C")
        let polo = Vehicle(name: "VW Polo", trim: "1.0 TSI", fuelKind: "Petrol", plate: "W-88210B", km: 96540, colorHex: "C77F2E")
        let id3 = Vehicle(name: "VW ID.3", trim: "Pro", fuelKind: "Electric", plate: "W-44071C", km: 21330, colorHex: "5E8B74")
        a4.firstRegistration = cal.date(from: DateComponents(year: 2019, month: cal.component(.month, from: day(14)), day: 1))
        [a4, polo, id3].forEach { ctx.insert($0) }

        // ── Tankolások: teli tankok, ~6,3 l/100km, a tárgyhónapban is van bejegyzés ──
        func fuel(_ v: Vehicle, _ d: Int, _ km: Int, _ l: Double, _ p: Double, _ st: String) {
            let e = FuelEntry(date: day(d), km: km, liters: l, pricePerLiter: p, fullTank: true, station: st)
            ctx.insert(e); e.vehicle = v
        }
        fuel(a4, -76, 179900, 48.2, 1.629, "OMV Wien")
        fuel(a4, -61, 180680, 49.0, 1.615, "Shell A2")
        fuel(a4, -46, 181470, 50.1, 1.649, "BP Graz")
        fuel(a4, -31, 182230, 47.4, 1.599, "OMV Wien")
        fuel(a4, -17, 183020, 50.6, 1.639, "Eni Wien")
        fuel(a4,  -3, 183790, 48.5, 1.609, "OMV Wien")
        fuel(polo, -30, 96200, 32.0, 1.679, "OMV Wien")
        fuel(polo, -10, 96540, 30.5, 1.689, "Shell")
        // ID.3 szándékosan üres → üres állapot demója

        // ── Emlékeztetők: egyik sem lejárt ──
        func rem(_ v: Vehicle, _ type: ReminderType, _ title: String, _ d: Int, _ note: String) {
            let r = Reminder(type: type, title: title, dueDate: day(d), note: note)
            ctx.insert(r); r.vehicle = v
        }
        let nextJan31: Date = {
            let y = cal.component(.year, from: Date()) + (cal.component(.month, from: Date()) > 1 ? 1 : 0)
            return cal.date(from: DateComponents(year: y, month: 1, day: 31)) ?? day(80)
        }()
        let vignetteDays = max(1, cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: nextJan31).day ?? 80)

        rem(a4, .inspection, t("§57a-Begutachtung (Pickerl)", "§57a inspection (Pickerl)", "§57a műszaki vizsga (Pickerl)"), 14,
            t("Prüfstelle: ÖAMTC Wien", "Test centre: ÖAMTC Vienna", "Vizsgahely: ÖAMTC Bécs"))
        rem(a4, .oilChange, t("Ölwechsel + Filter", "Oil & filter change", "Olajcsere + szűrők"), 32, "~190 000 km")
        rem(a4, .brakes, t("Bremsbeläge prüfen", "Brake pad check", "Fékbetétek ellenőrzése"), 45, "")
        rem(a4, .vignette, t("Vignette 2027 (digital)", "Vignette 2027 (digital)", "Matrica 2027 (digitális)"), vignetteDays,
            t("Gültig ab 1. Dezember", "Valid from 1 December", "December 1-től érvényes"))
        rem(a4, .insurance, t("Kfz-Versicherung verlängern", "Car insurance renewal", "Kötelező biztosítás megújítása"), 91,
            t("Jahresprämie", "Annual premium", "Éves díj"))
        rem(polo, .inspection, t("§57a-Begutachtung (Pickerl)", "§57a inspection (Pickerl)", "§57a műszaki vizsga (Pickerl)"), 120, "")
        rem(id3, .inspection, t("Erste §57a-Begutachtung", "First §57a inspection", "Első §57a vizsga"), 400,
            t("Neu: 4-2-2-2-1 ab Mai 2027", "New: 4-2-2-2-1 from May 2027", "Új: 4-2-2-2-1, 2027 májusától"))

        // ── Szervizek ──
        func srv(_ v: Vehicle, _ d: Int, _ title: String, _ km: Int, _ cost: Double, _ parts: String, _ shop: String) {
            let s = ServiceRecord(date: day(d), title: title, km: km, cost: cost, parts: parts, shop: shop)
            ctx.insert(s); s.vehicle = v
        }
        srv(a4, -62, t("Ölwechsel + Filter", "Oil & filter change", "Olajcsere + szűrők"), 180650, 189.0,
            t("5W-30, Öl-/Luftfilter", "5W-30, oil/air filter", "5W-30, olaj-/levegőszűrő"), "Auto Müller, Wien")
        srv(a4, -120, t("Bremsflüssigkeit", "Brake fluid flush", "Fékfolyadék-csere"), 177900, 95.0, "DOT 4", "ÖAMTC Wien")
        srv(a4, -210, t("Bremsbeläge vorne", "Front brake pads", "Első fékbetétek"), 174800, 245.0,
            t("Beläge + Scheiben", "Pads + discs", "Betét + tárcsa"), "Auto Müller, Wien")
        srv(a4, -330, t("Großes Service", "Major service", "Nagyszerviz"), 170200, 642.0,
            t("Öl, 3 Filter, Zündkerzen", "Oil, 3 filters, spark plugs", "Olaj, 3 szűrő, gyertyák"), "Auto Müller, Wien")
        srv(polo, -120, t("Ölwechsel", "Oil change", "Olajcsere"), 92000, 180.0,
            t("Öl + Filter", "Oil + filter", "Olaj + szűrő"), "OMV Service")

        // ── Kiadások: a 2026-os éves matrica 106,80 € ──
        func exp(_ v: Vehicle, _ d: Int, _ cat: ExpenseCategory, _ title: String, _ amount: Double, _ note: String = "") {
            let e = Expense(date: day(d), category: cat, title: title, amount: amount, note: note)
            ctx.insert(e); e.vehicle = v
        }
        exp(a4, -5,   .parking,   t("Parkgarage Zentrum", "City garage", "Belvárosi parkolóház"), 12.0)
        exp(a4, -9,   .carWash,   t("Handwäsche", "Hand wash", "Kézi mosás"), 19.5)
        exp(a4, -28,  .parking,   t("Flughafen-Parken", "Airport parking", "Reptéri parkolás"), 48.0, t("3 Tage", "3 days", "3 nap"))
        exp(a4, -160, .insurance, t("Kfz-Haftpflicht", "Car liability insurance", "Kötelező biztosítás"), 142.0)
        exp(a4, -320, .vignette,  t("Jahresvignette 2026", "Annual vignette 2026", "Éves matrica 2026"), 106.80, t("Österreich", "Austria", "Ausztria"))

        // ── Üzleti utak (Fahrtenbuch): km-óraállással, partnerrel, 0,50 €/km ──
        func trip(_ d: Int, _ purpose: String, _ partner: String, _ from: String, _ to: String,
                  oneWay: Double, ret: Bool, _ odoStart: Int, _ odoEnd: Int) {
            let tr = BusinessTrip(date: day(d), purpose: purpose, from: from, to: to,
                                  distanceKm: oneWay, isReturn: ret,
                                  ratePerKm: MileageRules.rateAT(for: day(d)),
                                  odometerStart: odoStart, odometerEnd: odoEnd, partner: partner)
            tr.createdAt = day(d)
            ctx.insert(tr); tr.vehicle = a4
        }
        let wien = t("Wien", "Vienna", "Bécs")
        trip(-1,  t("Kundenpräsentation", "Customer demo", "Ügyfélbemutató"), "Pannonia Tech GmbH", wien, "Eisenstadt", oneWay: 60, ret: true, 183820, 183940)
        trip(-8,  t("Schulung", "Training", "Képzés"), "WIFI NÖ", wien, "St. Pölten", oneWay: 65, ret: true, 183560, 183690)
        trip(-12, t("Baustellenbesuch", "Site visit", "Helyszíni bejárás"), "Steiner Bau GmbH", wien, "Graz", oneWay: 200, ret: true, 183100, 183500)
        trip(-20, t("Lieferantenaudit", "Supplier audit", "Beszállítói audit"), "Hofer Metall KG", wien, "Wiener Neustadt", oneWay: 50, ret: true, 182800, 182900)
        trip(-26, t("Kundentermin", "Client meeting", "Ügyféltalálkozó"), "Müller Logistik GmbH", wien, "Linz", oneWay: 185, ret: true, 182300, 182670)
        trip(-40, t("Konferenz", "Conference", "Konferencia"), "Digital Days Salzburg", wien, "Salzburg", oneWay: 295, ret: false, 181600, 181895)
        trip(-55, t("Fachmesse", "Trade fair", "Szakvásár"), "Messe Innsbruck", wien, "Innsbruck", oneWay: 475, ret: false, 180750, 181225)

        try? ctx.save()
    }
}
