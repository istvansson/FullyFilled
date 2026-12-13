import Foundation
import WidgetKit

// =====================================================================
// MARK: - App Group azonosító
// =====================================================================
// Ugyanez az App Group szerepel a FullyFilled.entitlements-ben és a
// FullyFilledWidget target entitlements-ében is (lásd VALTOZASOK_HU.md).
let appGroupID = "group.com.lakatos.fullyfilled"

// =====================================================================
// MARK: - Widget adat-snapshot (Codable, JSON-ben tárolva)
// =====================================================================
struct WidgetSnapshot: Codable {
    // Jármű
    var vehicleName: String
    var vehicleSubtitle: String
    var vehicleColorHex: String

    // Fogyasztás
    var lastConsumptionL100: Double    // mindig l/100km-ben tárolva
    var monthlyFuelCostEUR: Double     // mindig EUR-ban tárolva

    // Legsürgősebb emlékeztető
    var reminderTitle: String?
    var reminderDaysUntil: Int?
    var reminderKmUntil: Int?          // nil ha csak dátum alapú
    var reminderIsOverdue: Bool
    var reminderTypeRaw: String?       // ReminderType.rawValue az ikonhoz

    // Frissítés ideje
    var updatedAt: Date

    // A felhasználó mértékegységére / pénznemére formázott szövegek
    // (opcionálisak, így a régebbi snapshotok is dekódolhatók).
    var consumptionDisplay: String? = nil   // pl. "8.2"
    var consumptionUnitLabel: String? = nil // pl. "l/100km", "mpg", "kWh/100km"
    var monthlyCostDisplay: String? = nil   // pl. "€138.00"

    // ── Üres állapot (nincs jármű) ─────────────────────────────
    static let empty = WidgetSnapshot(
        vehicleName: "", vehicleSubtitle: "",
        vehicleColorHex: "23445C",
        lastConsumptionL100: 0, monthlyFuelCostEUR: 0,
        reminderTitle: nil, reminderDaysUntil: nil,
        reminderKmUntil: nil, reminderIsOverdue: false,
        reminderTypeRaw: nil,
        updatedAt: Date()
    )
}

// =====================================================================
// MARK: - WidgetDataManager (főappban fut)
// =====================================================================
struct WidgetDataManager {
    private static let snapshotKey = "widget.snapshot"

    /// Frissíti az App Group UserDefaults-ban tárolt snapshot-ot,
    /// majd jelzi a WidgetKit-nek, hogy töltse újra a timeline-t.
    static func update(vehicle: Vehicle?) {
        guard let v = vehicle else {
            save(.empty); return
        }
        let nextReminder = v.remindersSorted.first
        let units = UnitPreferences()
        let consValue = v.isElectric ? Fmt.consumptionValueEV(v.lastConsumption, units)
                                     : Fmt.consumptionValue(v.lastConsumption, units)
        let consLabel = v.isElectric ? Fmt.consumptionLabelEV(units)
                                     : units.consumptionUnit.shortLabel

        let snapshot = WidgetSnapshot(
            vehicleName:          v.name,
            vehicleSubtitle:      v.subtitle,
            vehicleColorHex:      v.colorHex,
            lastConsumptionL100:  v.lastConsumption,
            monthlyFuelCostEUR:   v.monthlyFuelCost,
            reminderTitle:        nextReminder?.title,
            reminderDaysUntil:    nextReminder?.daysUntil,
            reminderKmUntil:      nextReminder.flatMap {
                ($0.triggerType == .odometer || $0.triggerType == .both)
                    ? $0.kmUntilDue(currentKm: v.currentKm) : nil
            },
            reminderIsOverdue:    nextReminder.map {
                $0.status(currentKm: v.currentKm) == .overdue
            } ?? false,
            reminderTypeRaw:      nextReminder?.type.rawValue,
            updatedAt:            Date(),
            consumptionDisplay:   consValue,
            consumptionUnitLabel: consLabel,
            monthlyCostDisplay:   Fmt.currency(v.monthlyFuelCost, units)
        )
        save(snapshot)
    }

    static func load() -> WidgetSnapshot {
        guard
            let defaults = UserDefaults(suiteName: appGroupID),
            let data = defaults.data(forKey: snapshotKey),
            let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
        else { return .empty }
        return snap
    }

    private static func save(_ snap: WidgetSnapshot) {
        guard
            let defaults = UserDefaults(suiteName: appGroupID),
            let data = try? JSONEncoder().encode(snap)
        else { return }
        defaults.set(data, forKey: snapshotKey)
        // Minden widget újratölti a timeline-ját
        WidgetCenter.shared.reloadAllTimelines()
    }
}
