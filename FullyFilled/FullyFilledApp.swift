import SwiftUI
import SwiftData

// iOS 17+ szükséges (SwiftData, @Observable, .sensoryFeedback, Swift Charts).
@main
struct FullyFilledApp: App {
    let container: ModelContainer
    private let cloudKitEnabled: Bool
    @State private var appState   = AppState()
    @State private var unitPrefs  = UnitPreferences()
    @State private var langMgr    = LanguageManager()
    private var store = StoreManager.shared    // singleton, appindításkor inicializálódik
    @State private var cloudKitAvailable = true
    @State private var showSplash = true

    // MARK: - Container inicializálás
    // Először CloudKit-tel próbálunk; ha az iCloud nincs bejelentkezve vagy
    // a capability hiányzik, csendesen visszaesünk a csak-lokális tárolóra.
    init() {
        // Crash reporting – production buildben aktiválódik (debug buildben inaktív)
        CrashReporter.setup()

        let schema = Schema([
            Vehicle.self,
            FuelEntry.self,
            Reminder.self,
            ServiceRecord.self,
            BusinessTrip.self,
            Expense.self
        ])

        // CloudKit – privát adatbázis (csak a bejelentkezett iCloud-fiók látja)
        let cloudConfig = ModelConfiguration(
            schema: schema,
            cloudKitDatabase: .automatic   // az entitlements-ben lévő első containert veszi
        )

        if let cloudContainer = try? ModelContainer(for: schema, configurations: [cloudConfig]) {
            container = cloudContainer
            cloudKitEnabled = true
        } else {
            // Visszaesés: helyi tároló, ha nincs iCloud-bejelentkezés / nincs capability
            let localConfig = ModelConfiguration(schema: schema)
            do {
                container = try ModelContainer(for: schema, configurations: [localConfig])
            } catch {
                // Utolsó védvonal: memóriabeli tároló. Az app így sem omlik össze
                // (pl. tele lemez / sérült store esetén); az adatok a munkamenet
                // végéig élnek, és a következő sikeres indításkor visszaáll a lemez.
                let memoryConfig = ModelConfiguration(schema: schema,
                                                      isStoredInMemoryOnly: true)
                container = try! ModelContainer(for: schema, configurations: [memoryConfig])
            }
            cloudKitEnabled = false
            // Az @State-et init()-ben nem tudjuk közvetlenül írni;
            // a banner megjelenítéséhez Task-ot használunk a body-ban.
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environment(appState)
                    .environment(unitPrefs)
                    .environment(store)
                    .environment(langMgr)
                    .environment(\.locale, langMgr.locale)
                    .id(langMgr.code)
                    .tint(Palette.accent)
                    // iCloud-státusz meghatározása induláskor
                    .task {
                        cloudKitAvailable = cloudKitEnabled
                    }

                // Indító splash – a statikus launch screen folytatása.
                // A paper háttér azonos, így az átmenet varratmentes.
                if showSplash {
                    SplashView { withAnimation(.easeInOut(duration: 0.35)) { showSplash = false } }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            // Az app csak light módban működik (a Paper paletta light-tervezésű)
            .preferredColorScheme(.light)
        }
        .modelContainer(container)
    }
}
