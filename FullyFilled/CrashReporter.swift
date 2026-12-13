import Foundation
import os.log

// =====================================================================
// MARK: - CrashReporter (csak helyi naplózás)
// =====================================================================
// A FullyFilled nem küld semmilyen hiba-, használati vagy diagnosztikai adatot
// a fejlesztőnek — ez az adatvédelmi ígéret része (nincs analitika, nincs tracker).
// Minden itt rögzített esemény kizárólag a készülék rendszernaplójába (OSLog)
// kerül; távoli crash-reporting SDK (pl. Sentry) szándékosan NINCS beépítve.
// Összeomlási jelentéseket az Apple a felhasználó hozzájárulásával ad át
// (App Store Connect → Crashes), ehhez külön kód nem kell.
// =====================================================================

struct CrashReporter {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "FullyFilled",
                                    category: "Diagnostics")

    /// Appindításkor hívandó. Szándékosan nem indít semmilyen hálózati szolgáltatást.
    static func setup() {
        #if DEBUG
        log.debug("CrashReporter: DEBUG build, csak helyi naplózás")
        #endif
    }

    /// Nem fatális hiba rögzítése (pl. CloudKit-szinkron hiba) — csak helyben.
    static func capture(error: Error, context: String? = nil) {
        let msg = context.map { "[\($0)] \(error)" } ?? "\(error)"
        log.error("\(msg, privacy: .private)")
    }

    /// Egyedi esemény — csak helyben (nem hagyja el a készüléket).
    static func event(_ name: String, data: [String: String] = [:]) {
        log.info("\(name, privacy: .public) \(data.description, privacy: .private)")
    }
}

// =====================================================================
// MARK: - AppLogger (strukturált naplózás)
// =====================================================================
// OSLog-alapú, Xcode Instruments-szel is olvasható.
// Csak helyi naplózás – a CrashReporter-rel együtt használandó.


enum AppLogger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "FullyFilled"

    // Kategóriák – Xcode konzolon szűrhetők
    static let store    = Logger(subsystem: subsystem, category: "Store")
    static let sync     = Logger(subsystem: subsystem, category: "CloudKit")
    static let data     = Logger(subsystem: subsystem, category: "SwiftData")
    static let notif    = Logger(subsystem: subsystem, category: "Notifications")
    static let export   = Logger(subsystem: subsystem, category: "PDFExport")
    static let ui       = Logger(subsystem: subsystem, category: "UI")

    // Convenience wrappers
    static func error(_ msg: String, category: Logger = ui) {
        category.error("🔴 \(msg)")
        CrashReporter.event("log.error", data: ["msg": msg])
    }
    static func info(_ msg: String, category: Logger = ui) {
        category.info("ℹ️ \(msg)")
    }
    static func debug(_ msg: String, category: Logger = ui) {
        #if DEBUG
        category.debug("🐛 \(msg)")
        #endif
    }
}
