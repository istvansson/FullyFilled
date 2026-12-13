import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var appState
    @Environment(UnitPreferences.self) private var units
    @Query(sort: \Vehicle.name) private var vehicles: [Vehicle]
    @Query private var allReminders: [Reminder]

    @State private var showNewFuel = false
    @State private var showNewReminder = false
    @State private var showNewService = false
    @State private var gatedFeature: Feature? = nil

    @Environment(StoreManager.self) private var store

    private var selected: Vehicle? {
        vehicles.first { $0.id == appState.selectedVehicleID } ?? vehicles.first
    }

    /// A lebegő gomb csak a tankolás / emlékeztető / szerviz füleken jelenik meg
    /// (a statisztika fülön nincs „hozzáadás" művelet).
    private var fabVisible: Bool {
        selected != nil && appState.selectedTab != 3
    }

    /// A lebegő gomb ikonja a fülhöz igazodik.
    private var fabIcon: String {
        switch appState.selectedTab {
        case 1:  return "bell.badge.fill"
        case 2:  return "wrench.adjustable.fill"
        default: return "plus"
        }
    }

    /// A lebegő gomb művelete a kiválasztott fül szerint.
    private func fabAction() {
        switch appState.selectedTab {
        case 1:
            showNewReminder = true
        case 2:
            // A szerviznapló fizetős funkció – megtartjuk a kapuzást.
            store.has(.serviceLog) ? (showNewService = true)
                                   : (gatedFeature = .serviceLog)
        default:
            showNewFuel = true
        }
    }

    var body: some View {
        @Bindable var appState = appState
        // ── Egyedi fül-hoszt: mind a négy panel él (állapot-megőrzés),
        //    a váltás finoman csúszik; alul a lebegő üveg-dokk. ──
        ZStack {
            pane(0) {
                if let v = selected {
                    DashboardView(vehicle: v)
                } else {
                    NoVehicle { appState.selectedTab = 0 }
                }
            }
            pane(1) { RemindersView(vehicle: selected) }
            pane(2) { ServiceView(vehicle: selected) }
            pane(3) { StatsView(vehicle: selected) }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.85),
                   value: appState.selectedTab)
        // Alsó tartalommargó: a dokk (~70 pt) + a lebegő gomb (60 pt) + rés.
        // A korábbi 108 pt csak a dokkot hagyta szabadon, így a listák utolsó sorai
        // a lebegő gomb alatt ragadtak (a screenshotokon: „Battery replac…").
        .contentMargins(.bottom, 176, for: .scrollContent)
        .tint(Palette.accent)
        .overlay(alignment: .bottom) {
            GlassDock(selection: $appState.selectedTab)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
        }
        .overlay(alignment: .bottom) {
            if fabVisible {
                Button { fabAction() } label: {
                    Image(systemName: fabIcon)
                        .font(.scaled(24, .bold)).foregroundStyle(Palette.onAction)
                        .frame(width: 60, height: 60)
                        .background(Palette.action, in: Circle())
                        .shadow(color: .black.opacity(0.28), radius: 10, y: 5)
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(PressableStyle())
                .sensoryFeedback(.impact(weight: .medium),
                                 trigger: showNewFuel || showNewReminder || showNewService)
                .padding(.bottom, 100)
            }
        }
        .sheet(isPresented: $showNewFuel) {
            if let v = selected { FuelEntryForm(editing: nil, vehicle: v) }
        }
        .sheet(isPresented: $showNewReminder) {
            if let v = selected { ReminderForm(editing: nil, vehicle: v) }
        }
        .sheet(isPresented: $showNewService) {
            if let v = selected { ServiceForm(editing: nil, vehicle: v) }
        }
        .sheet(item: $gatedFeature) { UpgradeNudgeView(feature: $0) }

        // ── Siri / Shortcut / Spotlight: „Új tankolás" → űrlap megnyitása ──
        // initial: true → hideg indításnál is lefut (ha az intent már beállította
        // a jelzőt az appindulás közben), majd visszaállítjuk a flaget.
        .onChange(of: QuickActionCenter.shared.requestNewFuelEntry, initial: true) { _, requested in
            if requested, selected != nil {
                showNewFuel = true
                QuickActionCenter.shared.requestNewFuelEntry = false
            }
        }

        // ── Demóadat — KIZÁRÓLAG DEBUG buildben ─────────────────────────
        // Éles (TestFlight / App Store) buildben soha nem fut: valódi felhasználó
        // nem kaphat kitalált járműveket, és nem ütemeződhet értesítés kitalált
        // határidőkre (ami ráadásul az iCloudjába is szinkronizálódna).
        // Screenshotokhoz: lásd Scripts/screenshots.sh (DEBUG build, szimulátor).
        #if DEBUG
        .task {
            guard !UserDefaults.standard.bool(forKey: "didSeed_v2") else { return }
            // Rövid várakozás: a CloudKit első szinkronja előbb hozhat adatot.
            try? await Task.sleep(for: .milliseconds(1500))
            if vehicles.isEmpty {
                SeedData.insert(into: ctx)
                UserDefaults.standard.set(true, forKey: "didSeed_v2")
            }
        }
        #endif

        // ── Értesítések újraütemezése ────────────────────────────────────
        .task(id: allReminders.count) {
            await NotificationManager.shared.requestAndCheck()
            NotificationManager.shared.rescheduleAll(allReminders)
        }

        // ── Aktív jármű karbantartása ────────────────────────────────────
        .task(id: vehicles.map(\.id)) {
            if appState.selectedVehicleID == nil ||
               !vehicles.contains(where: { $0.id == appState.selectedVehicleID }) {
                appState.selectedVehicleID = vehicles.first?.id
            }
        }
        // ── Gumiszezon emlékeztető (appindításkor biztonsági reschedule) ──
        .task {
            TireSeasonScheduler.rescheduleIfNeeded(units: units)
        }
        // ── Widget snapshot frissítése ───────────────────────────────────
        // Ha a kiválasztott jármű, vagy bármely adata változik, frissítjük.
        .task(id: selected?.id) {
            WidgetDataManager.update(vehicle: selected)
        }
        .task(id: selected?.fuelEntries.count) {
            WidgetDataManager.update(vehicle: selected)
        }
        .task(id: selected?.reminders.count) {
            WidgetDataManager.update(vehicle: selected)
        }
    }

    /// Egy fül-panel: csak az aktív látható/kattintható, a többi élve marad.
    @ViewBuilder
    private func pane<C: View>(_ index: Int,
                               @ViewBuilder content: () -> C) -> some View {
        let sel = appState.selectedTab
        content()
            .opacity(sel == index ? 1 : 0)
            .offset(x: sel == index ? 0 : (index < sel ? -24 : 24))
            .allowsHitTesting(sel == index)
            .accessibilityHidden(sel != index)
    }
}
