import AppIntents
import SwiftUI

// =====================================================================
// MARK: - Gyors-művelet központ
// =====================================================================
// Megosztott, megfigyelhető állapot, amelyen keresztül az App Intent jelez
// a futó appnak. A RootView figyeli, és a jelzésre megnyitja a tankolás-űrlapot.
@Observable
final class QuickActionCenter {
    @MainActor static let shared = QuickActionCenter()
    /// true → a RootView felnyitja az új tankolás űrlapot, majd visszaállítja.
    var requestNewFuelEntry = false
    private init() {}
}

// =====================================================================
// MARK: - App Intent: új tankolás
// =====================================================================
// A leggyorsabb belépés: Siri / Spotlight / Parancsok appból egyetlen
// lépésben a rögzítő-űrlapra ugrik. Szándékosan az appot nyitja meg (nem
// hangból visz be számokat), így az adat pontos marad – a km-óra javaslat
// és a kút-előtöltés gyorsítja a kitöltést.
struct LogRefuelIntent: AppIntent {
    static var title: LocalizedStringResource = "intent.logRefuel.title"
    static var description = IntentDescription("intent.logRefuel.desc")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionCenter.shared.requestNewFuelEntry = true
        return .result()
    }
}

// =====================================================================
// MARK: - App Shortcut szolgáltató (automatikusan elérhető, beállítás nélkül)
// =====================================================================
struct FullyFilledShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogRefuelIntent(),
            phrases: [
                "Log a refuel in \(.applicationName)",
                "Add a fill-up to \(.applicationName)",
                "New refuel in \(.applicationName)",
                "Tankolás a \(.applicationName) appban"
            ],
            shortTitle: "intent.logRefuel.short",
            systemImageName: "fuelpump.fill"
        )
    }
}
