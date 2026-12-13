import SwiftUI
import Foundation
import ObjectiveC

// =====================================================================
// MARK: - Nyelvi környezet (in-app nyelvváltó, restart nélkül)
// =====================================================================

private var fullyFilledLangBundleKey: UInt8 = 0

private final class FullyFilledLocalizedBundle: Bundle, @unchecked Sendable {
    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        if let b = objc_getAssociatedObject(self, &fullyFilledLangBundleKey) as? Bundle {
            return b.localizedString(forKey: key, value: value, table: tableName)
        }
        return super.localizedString(forKey: key, value: value, table: tableName)
    }
}

extension Bundle {
    static let fullyFilledLocalizedBundleSetup: Void = {
        object_setClass(Bundle.main, FullyFilledLocalizedBundle.self)
    }()

    fileprivate static func fullyFilledSetLanguage(_ code: String?) {
        _ = fullyFilledLocalizedBundleSetup
        let b: Bundle?
        if let code,
           let path = Bundle.main.path(forResource: code, ofType: "lproj") {
            b = Bundle(path: path)
        } else {
            b = nil
        }
        objc_setAssociatedObject(Bundle.main, &fullyFilledLangBundleKey, b, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}

@Observable
final class LanguageManager {
    static let storageKey = "app.lang"
    static let systemValue = "system"

    /// Megjelenítendő nyelvek (kód + natív címke).
    /// A "system" elem a rendszerbeállítást követi.
    static let supported: [(code: String, nativeName: String)] = [
        (systemValue,  ""),                  // a címkét lokalizáljuk a UI-ban
        ("cs",         "Čeština"),
        ("de",         "Deutsch"),
        ("en",         "English"),
        ("es",         "Español"),
        ("fr",         "Français"),
        ("hu",         "Magyar"),
        ("pl",         "Polski"),
        ("pt-BR",      "Português (Brasil)"),
        ("ro",         "Română"),
        ("ru",         "Русский"),
        ("sk",         "Slovenčina"),
        ("sl",         "Slovenščina"),
        ("sr",         "Српски / Srpski"),
        ("tr",         "Türkçe"),
        ("hi",         "हिन्दी"),
        ("ja",         "日本語"),
        ("ko",         "한국어"),
        ("zh-Hans",    "中文(简体)"),
        ("ar",         "العربية"),
    ]

    var code: String {
        didSet {
            UserDefaults.standard.set(code, forKey: Self.storageKey)
            applyLanguage()
        }
    }

    init() {
        code = UserDefaults.standard.string(forKey: Self.storageKey) ?? Self.systemValue
        applyLanguage()
    }

    /// SwiftUI `Locale` környezethez (`Text`, dátum/szám formázás).
    var locale: Locale {
        code == Self.systemValue ? .current : Locale(identifier: code)
    }

    private func applyLanguage() {
        Bundle.fullyFilledSetLanguage(code == Self.systemValue ? nil : code)
    }

    /// A megadott kódhoz tartozó Locale (a `systemValue` esetén `.current`).
    static func locale(forCode code: String) -> Locale {
        code == systemValue ? .current : Locale(identifier: code)
    }

    /// A megadott nyelvi kódhoz tartozó Bundle. `systemValue` vagy
    /// ismeretlen kód esetén `Bundle.main`-t ad vissza.
    /// Hasznos a `String(localized:bundle:)` explicit átadásához,
    /// ami megkerüli a `Bundle.main` swizzle-jét.
    static func bundle(forCode code: String) -> Bundle {
        guard code != systemValue,
              let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let b = Bundle(path: path)
        else { return .main }
        return b
    }
}

// =====================================================================
// MARK: - Mértékegység-enumok
// =====================================================================

enum DistanceUnit: String, CaseIterable, Identifiable {
    case km, mi
    var id: String { rawValue }
    var shortLabel: String { rawValue }                           // "km" / "mi"
    var longLabel: LocalizedStringKey {
        switch self {
        case .km: return "unit.km"
        case .mi: return "unit.mi"
        }
    }
    // Felhasználói bevitel (display) → tárolt egység (km)
    func toKm(_ v: Double) -> Double { self == .mi ? v * 1.60934 : v }
    // Tárolt (km) → megjelenítési egység
    func fromKm(_ v: Double) -> Double { self == .mi ? v / 1.60934 : v }
    func fromKm(_ v: Int) -> Double { fromKm(Double(v)) }
}

enum ConsumptionUnit: String, CaseIterable, Identifiable {
    case l100km, mpgUS, mpgUK, kmL
    var id: String { rawValue }
    var shortLabel: String {
        switch self {
        case .l100km: return "l/100km"
        case .mpgUS:  return "mpg (US)"
        case .mpgUK:  return "mpg (UK)"
        case .kmL:    return "km/l"
        }
    }
    var longLabel: LocalizedStringKey {
        switch self {
        case .l100km: return "unit.l100km"
        case .mpgUS:  return "unit.mpgus"
        case .mpgUK:  return "unit.mpguk"
        case .kmL:    return "unit.kml"
        }
    }
    // l/100km → megjelenítési egység
    func fromL100(_ v: Double) -> Double {
        guard v > 0 else { return 0 }
        switch self {
        case .l100km: return v
        case .mpgUS:  return 235.215 / v
        case .mpgUK:  return 282.481 / v
        case .kmL:    return 100.0 / v
        }
    }
    var higherIsBetter: Bool { self != .l100km }  // mpg és km/l esetén nagyobb = jobb
}

enum VolumeUnit: String, CaseIterable, Identifiable {
    case liter, galUS, galUK
    var id: String { rawValue }
    var shortLabel: String {
        switch self {
        case .liter: return "l"
        case .galUS: return "gal (US)"
        case .galUK: return "gal (UK)"
        }
    }
    var longLabel: LocalizedStringKey {
        switch self {
        case .liter: return "unit.liter"
        case .galUS: return "unit.galus"
        case .galUK: return "unit.galuk"
        }
    }
    var litersPerUnit: Double {
        switch self {
        case .liter: return 1.0
        case .galUS: return 3.78541
        case .galUK: return 4.54609
        }
    }
    // Bevitel (display egységben) → liter
    func toLiters(_ v: Double) -> Double { v * litersPerUnit }
    // Liter → megjelenítési egység
    func fromLiters(_ v: Double) -> Double { v / litersPerUnit }
    // Liter-ár → megjelenítési egységre vetített ár
    func pricePerUnit(fromPricePerLiter p: Double) -> Double { p * litersPerUnit }
    // Megjelenítési egység ára → liter ára
    func pricePerLiter(fromPricePerUnit p: Double) -> Double { p / litersPerUnit }
}

// =====================================================================
// MARK: - UnitPreferences (perzisztens, @Observable)
// =====================================================================

@Observable
final class UnitPreferences {
    var distanceUnit: DistanceUnit   { didSet { save("unit.dist", distanceUnit.rawValue) } }
    var consumptionUnit: ConsumptionUnit { didSet { save("unit.cons", consumptionUnit.rawValue) } }
    var volumeUnit: VolumeUnit       { didSet { save("unit.vol",  volumeUnit.rawValue) } }
    var currencySymbol: String       { didSet { save("unit.cur",  currencySymbol) } }
    /// Km-pénz ráta a felhasználó pénznemében / km-ben (alapértelmezett: AT 0,50 €/km).
    /// Bármilyen közvetlen módosítás "egyedi" rátaként számít, és kikapcsolja a preset-követést.
    var mileageRatePerKm: Double     {
        didSet {
            save("unit.mrate", String(mileageRatePerKm))
            UserDefaults.standard.set(Self.customPresetID, forKey: "unit.mpreset")
        }
    }
    var tireSeasonEnabled: Bool      {
        didSet {
            save("tire.enabled", tireSeasonEnabled ? "1" : "0")
            if tireSeasonEnabled {
                TireSeasonScheduler.schedule(winter: (tireWinterMonth, tireWinterDay),
                                             summer: (tireSummerMonth, tireSummerDay))
            } else {
                TireSeasonScheduler.cancel()
            }
        }
    }
    var tireWinterMonth: Int { didSet { save("tire.wm", String(tireWinterMonth)); reschedule() } }
    var tireWinterDay: Int   { didSet { save("tire.wd", String(tireWinterDay));   reschedule() } }
    var tireSummerMonth: Int { didSet { save("tire.sm", String(tireSummerMonth)); reschedule() } }
    var tireSummerDay: Int   { didSet { save("tire.sd", String(tireSummerDay));   reschedule() } }

    private func reschedule() {
        guard tireSeasonEnabled else { return }
        TireSeasonScheduler.schedule(winter: (tireWinterMonth, tireWinterDay),
                                     summer: (tireSummerMonth, tireSummerDay))
    }

    static let currencies = ["€", "$", "£", "Ft", "¥", "kr", "CHF"]
    /// Egyedi (kézzel megadott) preset jelölő – ilyenkor nincs auto-frissítés
    static let customPresetID = "custom"
    /// Ismert km-pénz ráták ország szerint (pénznem/km).
    /// Az `id` stabil ISO-szerű kulcs – ezzel követjük a felhasználó választását
    /// akkor is, ha a ráta értéke később frissül (pl. új app-verzióban).
    static let mileagePresets: [(id: String, flag: String, rate: Double, currency: String)] = [
        // Ellenőrizve: 2026. november. Csak egyetlen €/km-tétellel leírható szabályok
        // szerepelnek; a teljes indoklás a VALTOZASOK_HU.md-ben.
        ("AT", "🇦🇹", 0.50, "€"),     // amtliches Kilometergeld, 2025-01-01 óta (2024-ig 0,42)
        ("DE", "🇩🇪", 0.30, "€"),     // Dienstreise-Pauschale, privát PKW
        ("CH", "🇨🇭", 0.75, "CHF"),   // ESTV, 2026-01-01 óta (korábban 0,70)
        ("NL", "🇳🇱", 0.25, "€"),     // onbelaste reiskostenvergoeding, 2026-01-01 óta
        ("GB", "🇬🇧", 0.28, "£"),     // HMRC 45p/mérföld (első 10 000 mérföld) km-re átváltva
        ("SE", "🇸🇪", 2.50, "kr"),    // Skatteverket 25 kr/mil (1 mil = 10 km)
    ]

    /// Ország neve a megadott nyelven (a felhasználó app-nyelve szerint),
    /// a rendszer lokalizációjából — nincs hardkódolt fordítás.
    static func presetCountryName(_ id: String, locale: Locale) -> String {
        locale.localizedString(forRegionCode: id) ?? id
    }

    /// Beállítja a preset rátát ÉS elmenti a preset id-ját az auto-frissítéshez.
    func selectMileagePreset(id: String) {
        guard let p = Self.mileagePresets.first(where: { $0.id == id }) else { return }
        // didSet itt "custom"-ra állítja az mpreset-et, ezért utána felülírjuk
        mileageRatePerKm = p.rate
        currencySymbol   = p.currency
        UserDefaults.standard.set(id, forKey: "unit.mpreset")
    }

    /// Az adott rátához tartozó preset id-ja (UI checkmark-hoz, vagy `nil` ha custom)
    var selectedMileagePresetID: String? {
        let id = UserDefaults.standard.string(forKey: "unit.mpreset") ?? ""
        return (id.isEmpty || id == Self.customPresetID) ? nil : id
    }

    init() {
        let ud = UserDefaults.standard
        distanceUnit   = DistanceUnit(rawValue:   ud.string(forKey: "unit.dist") ?? "") ?? .km
        consumptionUnit = ConsumptionUnit(rawValue: ud.string(forKey: "unit.cons") ?? "") ?? .l100km
        volumeUnit     = VolumeUnit(rawValue:     ud.string(forKey: "unit.vol")  ?? "") ?? .liter
        currencySymbol = ud.string(forKey: "unit.cur") ?? "€"
        mileageRatePerKm = Double(ud.string(forKey: "unit.mrate") ?? "") ?? MileageRules.defaultRateAT
        // Friss telepítés: az osztrák presetet követjük, így tételváltozáskor
        // (új app-verzióval) a ráta magától frissül.
        if ud.string(forKey: "unit.mpreset") == nil && ud.string(forKey: "unit.mrate") == nil {
            ud.set("AT", forKey: "unit.mpreset")
        }
        tireSeasonEnabled = ud.string(forKey: "tire.enabled") == "1"
        tireWinterMonth   = Int(ud.string(forKey: "tire.wm") ?? "") ?? 10  // október
        tireWinterDay     = Int(ud.string(forKey: "tire.wd") ?? "") ?? 1
        tireSummerMonth   = Int(ud.string(forKey: "tire.sm") ?? "") ?? 4   // április
        tireSummerDay     = Int(ud.string(forKey: "tire.sd") ?? "") ?? 1

        // Auto-frissítés: ha a felhasználó országpreset alapján választott rátát,
        // induláskor mindig a presetlista AKTUÁLIS értékét vesszük át. Így ha valamikor
        // árváltozás van (akár új app-verzióval, akár későbbi remote frissítéssel),
        // a beállítás magától naprakésszé válik.
        let savedPreset = ud.string(forKey: "unit.mpreset") ?? ""
        if !savedPreset.isEmpty, savedPreset != Self.customPresetID,
           let preset = Self.mileagePresets.first(where: { $0.id == savedPreset }) {
            // A didSet most "custom"-ra állítja az mpreset-et, ezért visszaírjuk
            mileageRatePerKm = preset.rate
            currencySymbol   = preset.currency
            ud.set(savedPreset, forKey: "unit.mpreset")
        }
    }

    private func save(_ key: String, _ value: String) {
        UserDefaults.standard.set(value, forKey: key)
    }
}

// =====================================================================
// MARK: - SettingsView
// =====================================================================

struct SettingsView: View {
    @Environment(UnitPreferences.self) private var units
    @Environment(StoreManager.self) private var store
    @Environment(LanguageManager.self) private var langMgr
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var showPaywall = false
    @State private var gatedFeature: Feature? = nil

    var body: some View {
        NavigationStack {
            List {
                // ── Előfizetés állapot (hero) ────────────────────
                Section {
                    Button { showPaywall = true } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(store.isBusiness ? Palette.peakSoft
                                          : (store.isPro ? Palette.accentSoft : Palette.line))
                                    .frame(width: 44, height: 44)
                                Image(systemName: store.isPro ? "checkmark.seal.fill" : "sparkles")
                                    .font(.scaled(19, .semibold))
                                    .foregroundStyle(store.isBusiness ? Palette.peak
                                                     : (store.isPro ? Palette.accent : Palette.sub))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.currentTier.label)
                                    .font(.headline).foregroundStyle(Palette.ink)
                                Text(store.currentTier == .free
                                     ? "settings.plan.upgrade"
                                     : "settings.plan.active")
                                    .font(.caption).foregroundStyle(Palette.sub)
                            }
                            Spacer()
                            if store.currentTier != .business {
                                Image(systemName: "chevron.right")
                                    .font(.scaled(13, .semibold))
                                    .foregroundStyle(Palette.sub)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                // ── Mértékegységek ──────────────────────────────
                Section {
                    // Fogyasztás
                    NavigationLink {
                        unitPicker(
                            title: "settings.consumption",
                            items: ConsumptionUnit.allCases,
                            label: { $0.longLabel },
                            badge: { $0.shortLabel },
                            selected: units.consumptionUnit
                        ) { units.consumptionUnit = $0 }
                    } label: {
                        settingsRow("gauge",
                                    title: "settings.consumption",
                                    detail: units.consumptionUnit.shortLabel)
                    }

                    // Távolság
                    NavigationLink {
                        unitPicker(
                            title: "settings.distance",
                            items: DistanceUnit.allCases,
                            label: { $0.longLabel },
                            badge: { $0.shortLabel },
                            selected: units.distanceUnit
                        ) { units.distanceUnit = $0 }
                    } label: {
                        settingsRow("arrow.left.and.right",
                                    title: "settings.distance",
                                    detail: units.distanceUnit.shortLabel)
                    }

                    // Térfogat
                    NavigationLink {
                        unitPicker(
                            title: "settings.volume",
                            items: VolumeUnit.allCases,
                            label: { $0.longLabel },
                            badge: { $0.shortLabel },
                            selected: units.volumeUnit
                        ) { units.volumeUnit = $0 }
                    } label: {
                        settingsRow("drop",
                                    title: "settings.volume",
                                    detail: units.volumeUnit.shortLabel)
                    }

                    // Pénznem szimbólum
                    NavigationLink {
                        currencyPicker
                    } label: {
                        settingsRow("banknote",
                                    title: "settings.currency",
                                    detail: units.currencySymbol)
                    }

                } header: {
                    Text("settings.units").font(.caption).foregroundStyle(Palette.sub)
                }

                // ── Az appról ───────────────────────────────────
                Section {
                    // Gumiszezon emlékeztető toggle
                    Toggle(isOn: Binding(
                        get: { units.tireSeasonEnabled },
                        set: { newValue in
                            if newValue && !store.has(.tireReminder) {
                                gatedFeature = .tireReminder
                            } else {
                                units.tireSeasonEnabled = newValue
                            }
                        }
                    )) {
                        HStack {
                            settingsRow("circle.dashed",
                                        title: "settings.tire.title",
                                        detail: "")
                            if !store.has(.tireReminder) {
                                TierBadge(tier: .pro)
                            }
                        }
                    }
                    .tint(Palette.accent)

                    if units.tireSeasonEnabled {
                        NavigationLink {
                            tireSeasonPicker
                        } label: {
                            let wLabel = monthName(units.tireWinterMonth) + " \(units.tireWinterDay)."
                            let sLabel = monthName(units.tireSummerMonth) + " \(units.tireSummerDay)."
                            settingsRow("snowflake",
                                        title: "settings.tire.dates",
                                        detail: "\(wLabel) / \(sLabel)")
                        }
                    }
                } header: {
                    Text("settings.tire").font(.caption).foregroundStyle(Palette.sub)
                } footer: {
                    if units.tireSeasonEnabled {
                        Text("settings.tire.footer").font(.caption).foregroundStyle(Palette.sub)
                    }
                }

                Section {
                    NavigationLink {
                        mileageRatePicker
                    } label: {
                        settingsRow("briefcase",
                                    title: "settings.mileage.rate",
                                    detail: String(format: "%.2f %@/km",
                                                   units.mileageRatePerKm,
                                                   units.currencySymbol))
                    }
                } header: {
                    Text("settings.mileage").font(.caption).foregroundStyle(Palette.sub)
                }

                // ── Nyelv (in-app nyelvváltó) ────────────────────
                Section {
                    NavigationLink {
                        languagePicker
                    } label: {
                        settingsRow("globe",
                                    title: "settings.language",
                                    detail: currentLanguageLabel)
                    }
                } header: {
                    Text("settings.language").font(.caption).foregroundStyle(Palette.sub)
                }

                // ── Jogi (App Review 5.1.1: adatvédelmi link az appon belül is) ──
                Section {
                    Link(destination: LegalLinks.privacyPolicy) {
                        settingsRow("hand.raised", title: "settings.legal.privacy", detail: "")
                    }
                    Link(destination: LegalLinks.termsOfUse) {
                        settingsRow("doc.text", title: "settings.legal.terms", detail: "")
                    }
                    Link(destination: LegalLinks.imprint) {
                        settingsRow("building.2", title: "settings.legal.imprint", detail: "")
                    }
                } header: {
                    Text("settings.legal").font(.caption).foregroundStyle(Palette.sub)
                }

                Section {
                    HStack {
                        settingsRow("info.circle", title: "settings.version", detail: "")
                        Spacer()
                        Text(verbatim: appVersion).foregroundStyle(Palette.sub).font(.subheadline)
                    }
                } header: {
                    Text("settings.about").font(.caption).foregroundStyle(Palette.sub)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("settings.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { DismissButton() }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(item: $gatedFeature) { UpgradeNudgeView(feature: $0) }
        }
    }

    // ── Sor: ikon + cím + érték ─────────────────────────────────
    private func settingsRow(_ icon: String, title: LocalizedStringKey, detail: String) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Palette.accentSoft).frame(width: 32, height: 32)
                Image(systemName: icon).font(.scaled(14, .semibold))
                    .foregroundStyle(Palette.accent)
            }
            Text(title).foregroundStyle(Palette.ink)
            Spacer()
            if !detail.isEmpty {
                Text(verbatim: detail).foregroundStyle(Palette.sub)
            }
        }
        .contentShape(Rectangle())
    }

    // ── Generikus egység-választó ────────────────────────────────
    private func unitPicker<T: Identifiable & Equatable>(
        title: LocalizedStringKey,
        items: [T],
        label: @escaping (T) -> LocalizedStringKey,
        badge: @escaping (T) -> String,
        selected: T,
        onSelect: @escaping (T) -> Void
    ) -> some View {
        List(items) { item in
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { onSelect(item) }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label(item)).foregroundStyle(Palette.ink)
                        Text(verbatim: badge(item)).font(.caption).foregroundStyle(Palette.sub)
                    }
                    Spacer()
                    if item == selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Palette.accent).font(.scaled(20))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    // ── Pénznem-választó ─────────────────────────────────────────
    private var currencyPicker: some View {
        List(UnitPreferences.currencies, id: \.self) { sym in
            Button {
                withAnimation { units.currencySymbol = sym }
            } label: {
                HStack {
                    Text(verbatim: sym).font(.system(.title3, design: .rounded).weight(.semibold))
                        .foregroundStyle(Palette.ink).frame(width: 36)
                    Spacer()
                    if sym == units.currencySymbol {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Palette.accent).font(.scaled(20))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle("settings.currency")
        .navigationBarTitleDisplayMode(.inline)
    }

    // ── Km-pénz ráta választó ────────────────────────────────────────
    private var mileageRatePicker: some View {
        @Bindable var units = units
        return List {
            // Presets
            Section {
                ForEach(UnitPreferences.mileagePresets, id: \.id) { preset in
                    Button {
                        withAnimation { units.selectMileagePreset(id: preset.id) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: preset.flag + "  " + UnitPreferences.presetCountryName(preset.id, locale: locale))
                                    .foregroundStyle(Palette.ink)
                                Text(verbatim: String(format: "%.2f %@/km",
                                                      preset.rate, preset.currency))
                                    .font(.caption).foregroundStyle(Palette.sub)
                            }
                            Spacer()
                            if units.selectedMileagePresetID == preset.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Palette.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("settings.mileage.presets").font(.caption).foregroundStyle(Palette.sub)
            }

            // Egyedi ráta
            Section {
                HStack {
                    Text("settings.mileage.custom").foregroundStyle(Palette.ink)
                    Spacer()
                    TextField("0.50", value: $units.mileageRatePerKm,
                              format: .number.precision(.fractionLength(2...4)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(Palette.accent)
                        .frame(width: 80)
                    Text(verbatim: units.currencySymbol + "/km")
                        .foregroundStyle(Palette.sub)
                }
            } header: {
                Text("settings.mileage.custom.header").font(.caption).foregroundStyle(Palette.sub)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle("settings.mileage.rate")
        .navigationBarTitleDisplayMode(.inline)
    }

    // ── Gumiszezon dátum-választó ────────────────────────────────────
    private var tireSeasonPicker: some View {
        List {
            Section {
                monthDayRow(
                    icon: "snowflake",
                    title: "settings.tire.winter",
                    month: Binding(get: { units.tireWinterMonth },
                                   set: { units.tireWinterMonth = $0 }),
                    day:   Binding(get: { units.tireWinterDay },
                                   set: { units.tireWinterDay = $0 })
                )
            } header: {
                Text("settings.tire.winter").font(.caption).foregroundStyle(Palette.sub)
            }
            Section {
                monthDayRow(
                    icon: "sun.max.fill",
                    title: "settings.tire.summer",
                    month: Binding(get: { units.tireSummerMonth },
                                   set: { units.tireSummerMonth = $0 }),
                    day:   Binding(get: { units.tireSummerDay },
                                   set: { units.tireSummerDay = $0 })
                )
            } header: {
                Text("settings.tire.summer").font(.caption).foregroundStyle(Palette.sub)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle("settings.tire.dates")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func monthDayRow(icon: String, title: LocalizedStringKey,
                             month: Binding<Int>, day: Binding<Int>) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Palette.accentSoft).frame(width: 32, height: 32)
                Image(systemName: icon)
                    .font(.scaled(14, .semibold))
                    .foregroundStyle(Palette.accent)
            }
            Text(title).foregroundStyle(Palette.ink)
            Spacer()
            Picker("", selection: month) {
                ForEach(1...12, id: \.self) { m in
                    Text(verbatim: monthName(m)).tag(m)
                }
            }
            .labelsHidden().frame(width: 100)
            Picker("", selection: day) {
                ForEach(1...28, id: \.self) { d in
                    Text(verbatim: "\(d).").tag(d)
                }
            }
            .labelsHidden().frame(width: 60)
        }
        .padding(.vertical, 4)
    }

    private func monthName(_ m: Int) -> String {
        let df = DateFormatter()
        df.locale = langMgr.locale
        return df.monthSymbols[m - 1]
    }

    // ── Nyelvválasztó ────────────────────────────────────────────────
    private var currentLanguageLabel: String {
        if langMgr.code == LanguageManager.systemValue {
            return NSLocalizedString("settings.lang.system", comment: "")
        }
        return LanguageManager.supported.first { $0.code == langMgr.code }?.nativeName ?? langMgr.code
    }

    private var languagePicker: some View {
        List {
            ForEach(LanguageManager.supported, id: \.code) { item in
                Button {
                    withAnimation { langMgr.code = item.code }
                } label: {
                    HStack {
                        if item.code == LanguageManager.systemValue {
                            Text("settings.lang.system").foregroundStyle(Palette.ink)
                        } else {
                            Text(verbatim: item.nativeName).foregroundStyle(Palette.ink)
                        }
                        Spacer()
                        if item.code == langMgr.code {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Palette.accent).font(.scaled(20))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.paper.ignoresSafeArea())
        .navigationTitle("settings.language")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}
