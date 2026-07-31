import Foundation
// import Sentry   ← SPM után uncomment: https://github.com/getsentry/sentry-cocoa

// =====================================================================
// MARK: - CrashReporter
// =====================================================================
// Sentry SDK wrapper. Ahhoz, hogy valóban működjön:
// 1. Xcode → File → Add Package Dependencies →
//    https://github.com/getsentry/sentry-cocoa  (branch: main)
// 2. Az alábbi SentrySDK.* hívásokat uncommenteld.
// 3. Cseréld le a DSN-t a saját Sentry projektedével.
//
// Addig is az összes log NSLog-on keresztül a Xcode konzolra megy.
// =====================================================================

struct CrashReporter {
    private static let sentryDSN = "https://YOUR_KEY@oXXXXXX.ingest.sentry.io/XXXXXXX"

    /// Appindításkor hívandó – ideális hely: FullyFilledApp init().
    static func setup() {
        #if !DEBUG
        // SentrySDK.start { options in
        //     options.dsn = sentryDSN
        //     options.debug = false
        //     options.tracesSampleRate = 0.2        // 20% performance trace
        //     options.profilesSampleRate = 0.1
        //     options.enableAutoSessionTracking = true
        //     options.attachScreenshot = true
        //     options.attachViewHierarchy = true
        // }
        NSLog("[Sentry] Production init – DSN beállítva (uncomment után)")
        #else
        NSLog("[CrashReporter] DEBUG – Sentry inaktív")
        #endif
    }

    /// Nem fatális hiba rögzítése (pl. CloudKit szinkron hiba).
    static func capture(error: Error, context: String? = nil) {
        let msg = context.map { "[\($0)] \(error)" } ?? "\(error)"
        NSLog("[Error] %@", msg)
        // SentrySDK.capture(error: error) { scope in
        //     scope.setTag(value: context ?? "unknown", key: "context")
        // }
    }

    /// Egyedi esemény rögzítése (pl. PDF export, tankolás).
    static func event(_ name: String, data: [String: String] = [:]) {
        NSLog("[Event] %@ %@", name, data.description)
        // let event = Event(level: .info)
        // event.message = SentryMessage(formatted: name)
        // event.extra = data
        // SentrySDK.capture(event: event)
    }

    /// Felhasználó azonosítása (anonymizált – csak vásárlás esetén).
    /// A felhasználó igazi nevét / emailjét SOHA ne küldjük.
    static func identifyUser(id: String) {
        // let user = User()
        // user.userId = id    // pl. UUID hash, nem Apple ID
        // SentrySDK.setUser(user)
        NSLog("[CrashReporter] User identified: %@", String(id.prefix(8)) + "***")
    }

    static func clearUser() {
        // SentrySDK.setUser(nil)
    }
}

// =====================================================================
// MARK: - AppLogger (strukturált naplózás)
// =====================================================================
// OSLog-alapú, Xcode Instruments-szel is olvasható.
// Sentry SDK nélkül is működik – a CrashReporter-rel együtt használandó.

import os.log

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
