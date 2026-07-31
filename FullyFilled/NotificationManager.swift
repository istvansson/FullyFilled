import Foundation
import UserNotifications

// MARK: - Értesítés-kezelő
// Felelős: engedélykérés, ütemezés (14 és 3 nappal előtte), törlés.
// @Observable → a nézetek automatikusan frissülnek, ha az isAuthorized változik.
@Observable
final class NotificationManager {
    static let shared = NotificationManager()
    private(set) var isAuthorized = false
    private init() {}

    // Engedélykérés (csak egyszer jelenik meg; utána csak leellenőrzi az állapotot).
    @MainActor
    func requestAndCheck() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            isAuthorized = (try? await center
                .requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        case .authorized, .provisional, .ephemeral:
            isAuthorized = true
        default:
            isAuthorized = false
        }
    }

    // Ütemezi az emlékeztető 14 és 3 nappal előtti értesítését (reggel 9-kor).
    func schedule(for reminder: Reminder) {
        cancel(for: reminder)
        guard isAuthorized else { return }
        let center = UNUserNotificationCenter.current()

        for daysAhead in [14, 3] {
            guard
                let fireDate = Calendar.current.date(
                    byAdding: .day, value: -daysAhead, to: reminder.dueDate),
                fireDate > Date()
            else { continue }

            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = daysAhead == 14
                ? String(format: String(localized: "notif.14"), DateFmt.longDate.string(from: reminder.dueDate))
                : String(format: String(localized: "notif.3"),  DateFmt.longDate.string(from: reminder.dueDate))
            content.sound = .default

            // Reggel 9:00-kor tüzel a kiválasztott napon.
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: fireDate)
            comps.hour = 9; comps.minute = 0

            center.add(UNNotificationRequest(
                identifier: notifID(reminder, daysAhead),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            ))
        }
    }

    // Törli az adott emlékeztető mindkét értesítését.
    func cancel(for reminder: Reminder) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [notifID(reminder, 14), notifID(reminder, 3)])
    }

    // Több emlékeztető törlése egyszerre (jármű törlésekor).
    func cancelAll(for reminders: [Reminder]) {
        reminders.forEach { cancel(for: $0) }
    }

    // Az összes jelenlegi értesítést törli és újraütemezi (appindításkor).
    func rescheduleAll(_ reminders: [Reminder]) {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        guard isAuthorized else { return }
        reminders.forEach { schedule(for: $0) }
    }

    // Km-alapú emlékeztetők ellenőrzése új tankolás rögzítésekor.
    // Ha elértük a figyelmeztető küszöböt → azonnali értesítés.
    func checkOdometerReminders(_ reminders: [Reminder], currentKm: Int) {
        guard isAuthorized else { return }
        let center = UNUserNotificationCenter.current()
        for r in reminders {
            guard r.triggerType == .odometer || r.triggerType == .both else { continue }
            guard r.needsWarning(currentKm: currentKm) else { continue }

            let content = UNMutableNotificationContent()
            content.title = r.title
            let remaining = r.kmUntilDue(currentKm: currentKm)
            if remaining <= 0 {
                content.body = String(format: String(localized: "notif.km.overdue"),
                                      abs(remaining))
            } else {
                content.body = String(format: String(localized: "notif.km.warning"),
                                      remaining)
            }
            content.sound = .default

            // 3 másodperces késleltetés (hogy a mentés animáció lefusson)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)
            let id = "\(r.id.uuidString)-km-\(currentKm)"
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }

    private func notifID(_ r: Reminder, _ days: Int) -> String {
        "\(r.id.uuidString)-\(days)"
    }

    // ── Tankolás-előrejelzés értesítés ──────────────────────────────
    // Teli tank rögzítésekor: ütemez egy "X nap múlva kell tankolni" értesítést.
    // Ha az előző értesítés még nem tüzelt, törli és újraütemezi.
    func scheduleRefuelPrediction(for vehicle: Vehicle) {
        let id = "refuel-predict-\(vehicle.id.uuidString)"
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        guard
            isAuthorized,
            let refuelDate = vehicle.estimatedRefuelDate,
            let days       = vehicle.estimatedDaysToRefuel,
            let rangeKm    = vehicle.estimatedRangeKm,
            days > 1                              // legalább 1 nap múlva
        else { return }

        // Figyelmeztetés 1 nappal a becsült tankolás előtt (reggel 9)
        guard let warningDate = Calendar.current.date(
            byAdding: .day, value: -1, to: refuelDate) else { return }
        var comps = Calendar.current.dateComponents([.year, .month, .day],
                                                    from: warningDate)
        comps.hour = 9; comps.minute = 0

        let content = UNMutableNotificationContent()
        content.title = String(localized: "notif.refuel.title")
        content.body  = String(format: String(localized: "notif.refuel.body"),
                               Int(rangeKm), vehicle.name)
        content.sound = .default

        UNUserNotificationCenter.current().add(
            UNNotificationRequest(
                identifier: id,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            )
        )
    }

    func cancelRefuelPrediction(for vehicle: Vehicle) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["refuel-predict-\(vehicle.id.uuidString)"])
    }
}

// =====================================================================
// MARK: - Gumiszezon ütemező (évenként ismétlődő értesítések)
// =====================================================================

struct TireSeasonScheduler {
    private static let winterID = "tire-season-winter"
    private static let summerID = "tire-season-summer"

    /// Ütemezi a téli és nyári gumicsere értesítéseket (reggel 9:00, évente ismétlődő).
    static func schedule(winter: (month: Int, day: Int),
                         summer: (month: Int, day: Int)) {
        let center = UNUserNotificationCenter.current()
        cancel()

        for (id, comps, key) in [
            (winterID, winter, "notif.tire.winter"),
            (summerID, summer, "notif.tire.summer")
        ] {
            let content = UNMutableNotificationContent()
            content.title = String(localized: LocalizedStringResource(stringLiteral: key + ".title"))
            content.body  = String(localized: LocalizedStringResource(stringLiteral: key + ".body"))
            content.sound = .default

            var dc = DateComponents()
            dc.month = comps.month
            dc.day   = comps.day
            dc.hour  = 9
            dc.minute = 0

            center.add(UNNotificationRequest(
                identifier: id,
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: dc, repeats: true)
            ))
        }
    }

    /// Törli a gumiszezon értesítéseket.
    static func cancel() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [winterID, summerID])
    }

    /// Appindításkor: ha engedélyezett, újraütemezi (biztonsági hívás).
    static func rescheduleIfNeeded(units: UnitPreferences) {
        guard units.tireSeasonEnabled else { return }
        schedule(winter: (units.tireWinterMonth, units.tireWinterDay),
                 summer: (units.tireSummerMonth, units.tireSummerDay))
    }
}
