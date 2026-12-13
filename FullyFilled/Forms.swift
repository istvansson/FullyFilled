import SwiftUI
import SwiftData
import UIKit

// MARK: - Számszöveg → Double (vesszőt is elfogad)
private func num(_ s: String) -> Double? {
    Double(s.replacingOccurrences(of: ",", with: "."))
}

// MARK: - Siker-overlay
struct SuccessOverlay: View {
    let text: String
    // Peak–End: a koreográfia a VoltSaveBurst-ben él, így minden űrlap
    // ugyanazt a siker-pillanatot kapja (pipa-rajz + volt-gyűrű).
    var body: some View { VoltSaveBurst(text: text) }
}

// MARK: - Kitöltött szövegmező
struct LabeledField: View {
    let title: LocalizedStringKey
    @Binding var text: String
    var placeholder: String = ""
    var keyboard: UIKeyboardType = .default
    var suffix: String? = nil
    var suffixKey: LocalizedStringKey? = nil
    var bigNumber: Bool = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).fontWeight(.medium)
                .foregroundStyle(Palette.sub).padding(.leading, 2)
            HStack {
                TextField(placeholder, text: $text)
                    .keyboardType(keyboard)
                    .font(bigNumber ? .num(17) : .body)
                    .foregroundStyle(Palette.ink)
                    .focused($focused)
                if let s = suffix { Text(verbatim: s).font(.subheadline).foregroundStyle(Palette.sub) }
                else if let k = suffixKey { Text(k).font(.subheadline).foregroundStyle(Palette.sub) }
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 2)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Palette.line).frame(height: 1)
            }
            .overlay(alignment: .bottom) {
                // fókusz-aláhúzás: fjordban nő ki balról
                RoundedRectangle(cornerRadius: 1)
                    .fill(Palette.accent)
                    .frame(height: 1.5)
                    .scaleEffect(x: focused ? 1 : 0.001, anchor: .leading)
                    .opacity(focused ? 1 : 0)
            }
            .animation(.spring(response: 0.34, dampingFraction: 0.85), value: focused)
        }
    }
}

// MARK: - Mentés gomb
struct SaveButton: View {
    let title: LocalizedStringKey
    let valid: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline)
                .foregroundStyle(valid ? Palette.surface : Palette.sub)
                .frame(maxWidth: .infinity).padding(.vertical, 17)
                .background(valid ? Palette.ink : Palette.line,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableStyle()).disabled(!valid)
    }
}

struct SheetHeader: View {
    let title: LocalizedStringKey
    var body: some View {
        HStack {
            Text(title).font(.system(.title2).weight(.bold)).foregroundStyle(Palette.ink)
            Spacer()
            DismissButton()
        }
    }
}
struct DismissButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.scaled(15, .semibold)).foregroundStyle(Palette.sub)
                .frame(width: 32, height: 32)
                .background(Palette.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}

// =====================================================================
// MARK: - Tankolás űrlap
// =====================================================================
struct FuelEntryForm: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(UnitPreferences.self) private var units
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let editing: FuelEntry?
    var vehicle: Vehicle?

    @State private var km = ""
    @State private var volume = ""
    @State private var price = ""
    @State private var fullTank = true
    @State private var date = Date()
    @State private var station = ""
    @State private var receiptImageData: Data? = nil
    @State private var attachmentData: Data? = nil
    @State private var attachmentName: String = ""
    @State private var didSave = false
    @State private var showConverter = false

    private var totalEur: Double {
        // EV-nél a `volume` közvetlenül kWh és a `price` €/kWh — nincs literes konverzió.
        let qty: Double
        let unitPrice: Double
        if isElectric {
            qty = num(volume) ?? 0
            unitPrice = num(price) ?? 0
        } else {
            qty = units.volumeUnit.toLiters(num(volume) ?? 0)
            unitPrice = units.volumeUnit.pricePerLiter(fromPricePerUnit: num(price) ?? 0)
        }
        return qty * unitPrice
    }
    private var valid: Bool { num(km) != nil && num(volume) != nil && num(price) != nil }

    /// Az űrlap-fejléc lokalizációs kulcsa — elektromos járműnél a „töltés"
    /// változatot adjuk, hagyományosnál a „tankolás" változatot.
    private var sheetTitleKey: LocalizedStringKey {
        if editing == nil {
            return isElectric ? "fuel.new.ev" : "fuel.new"
        } else {
            return isElectric ? "fuel.edit.ev" : "fuel.edit"
        }
    }

    /// Igaz, ha az aktuális járműhöz tartozik (vagy hozzá fog tartozni) EV.
    private var isElectric: Bool { vehicle?.isElectric ?? false }

    /// Mértékegység-rövidítés a térfogat/energia mezőhöz.
    private var quantityUnitLabel: String {
        isElectric ? "kWh" : units.volumeUnit.shortLabel
    }
    /// Egységár utótag (pl. „€/l" vagy „€/kWh").
    private var unitPriceSuffix: String {
        units.currencySymbol + "/" + quantityUnitLabel
    }
    private var volumePlaceholder: String { isElectric ? "50.0" : "42.0" }
    private var pricePlaceholder: String  { isElectric ? "0.450" : "1.689" }

    var body: some View {
        ZStack {
            Palette.surface.ignoresSafeArea()
            if didSave {
                SuccessOverlay(text: String(format: NSLocalizedString("fuel.success", comment: ""),
                                           Fmt.currency(totalEur, units)))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeader(title: sheetTitleKey)
                            .padding(.bottom, 6)

                        LabeledField(title: "fuel.odometer", text: $km,
                                     placeholder: "184 870", keyboard: .numberPad,
                                     suffix: units.distanceUnit.shortLabel, bigNumber: true)
                        if let sugg = odometerSuggestion, km.isEmpty {
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                if reduceMotion { km = sugg; return }
                                // a becsült érték „begépelődik" a mezőbe
                                let target = sugg
                                Task { @MainActor in
                                    for i in 1...target.count {
                                        km = String(target.prefix(i))
                                        try? await Task.sleep(for: .milliseconds(26))
                                    }
                                }
                            } label: {
                                Label(String(format: NSLocalizedString("fuel.odometer.suggest", comment: ""),
                                             sugg + " " + units.distanceUnit.shortLabel),
                                      systemImage: "wand.and.stars")
                                    .font(.caption).fontWeight(.medium)
                                    .foregroundStyle(Palette.accent)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(Palette.accentSoft,
                                                in: Capsule())
                            }
                            .buttonStyle(PressableStyle())
                        }
                        HStack(spacing: 12) {
                            LabeledField(title: "fuel.quantity", text: $volume,
                                         placeholder: volumePlaceholder, keyboard: .decimalPad,
                                         suffix: quantityUnitLabel, bigNumber: true)
                            LabeledField(title: "fuel.unit.price", text: $price,
                                         placeholder: pricePlaceholder, keyboard: .decimalPad,
                                         suffix: unitPriceSuffix,
                                         bigNumber: true)
                        }

                        // Valutakonverter gomb (külföldi tankoláshoz)
                        Button {
                            showConverter = true
                        } label: {
                            Label("fuel.converter.title", systemImage: "arrow.left.arrow.right")
                                .font(.caption).fontWeight(.medium)
                                .foregroundStyle(Palette.accent)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Palette.accentSoft, in: Capsule())
                        }
                        .buttonStyle(PressableStyle())
                        DatePicker("fuel.date", selection: $date, displayedComponents: .date)
                            .datePickerStyle(.compact).tint(Palette.accent)
                            .padding(14)
                            .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        LabeledField(title: "fuel.station", text: $station, placeholder: "OMV")

                        ReceiptPhotoSection(imageData: $receiptImageData)

                        DocumentAttachmentSection(data: $attachmentData,
                                                  name: $attachmentName)

                        HStack {
                            Text("fuel.total").foregroundStyle(Palette.sub)
                            Spacer()
                            Text(verbatim: Fmt.currency(totalEur, units))
                                .font(.num(24, .heavy))
                                .foregroundStyle(totalEur > 0 ? Palette.accent : Palette.sub)
                        }
                        .padding(.horizontal, 18).padding(.vertical, 14)
                        .card(totalEur > 0 ? Palette.accentSoft : Palette.paper)
                        .animation(.easeInOut(duration: 0.25), value: totalEur > 0)

                        Toggle(isOn: $fullTank) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("fuel.full.tank").fontWeight(.semibold).foregroundStyle(Palette.ink)
                                Text("fuel.full.tank.sub").font(.caption).foregroundStyle(Palette.sub)
                            }
                        }
                        .tint(Palette.accent).padding(.vertical, 4)

                        SaveButton(title: "fuel.save", valid: valid, action: save).padding(.top, 4)
                    }
                    .padding(20)
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: didSave)
        .onAppear(perform: prefill)
        .sheet(isPresented: $showConverter) {
            CurrencyConverterSheet(
                // EV-nél a `liters` paraméter közvetlenül a kWh-érték (nincs liter-konverzió).
                liters: isElectric
                    ? (num(volume) ?? 0)
                    : units.volumeUnit.toLiters(num(volume) ?? 0)
            ) { unitPriceInUserCurrency in
                if isElectric {
                    // EV: a visszakapott érték már €/kWh — közvetlenül beillesztjük.
                    price = String(format: "%.3f", unitPriceInUserCurrency)
                } else {
                    // Az átszámított egységár a felhasználó pénznemében / liter.
                    // A `price` mező térfogat-egységben várja az értéket (pl. gallon),
                    // ezért átszámoljuk a választott egységre.
                    let perUnit = units.volumeUnit.pricePerUnit(fromPricePerLiter: unitPriceInUserCurrency)
                    price = String(format: "%.3f", perUnit)
                }
            }
        }
    }

    private func prefill() {
        guard let e = editing else {
            // Új bejegyzés: dátum ma. A kutat ÉS a kilométeróra állását is
            // előtöltjük az utolsó ismert értékből – kiindulási pont a
            // felhasználónak, ami biztosan szerkeszthető (új, nagyobb értékre).
            // Az árat szándékosan üresen hagyjuk: a becsült ár rontaná a
            // költség-kimutatást, ezért a tényleges árat kérjük be.
            date = Date()
            if let v = vehicle, let last = v.fuelEntriesSorted.first {
                km = String(format: "%.0f", units.distanceUnit.fromKm(last.km))
                let s = last.station
                if !s.isEmpty && s != NSLocalizedString("fuel.unknown", comment: "") { station = s }
            }
            return
        }
        km = String(format: "%.0f", units.distanceUnit.fromKm(e.km))
        if isElectric {
            volume = String(format: "%.2f", e.liters)              // kWh
            price  = String(format: "%.3f", e.pricePerLiter)       // €/kWh
        } else {
            volume = String(format: "%.2f", units.volumeUnit.fromLiters(e.liters))
            price  = String(format: "%.3f", units.volumeUnit.pricePerUnit(fromPricePerLiter: e.pricePerLiter))
        }
        fullTank = e.fullTank; date = e.date; station = e.station
        receiptImageData = e.receiptImageData
        attachmentData = e.attachmentData
        attachmentName = e.attachmentName
    }

    /// Kilométeróra-javaslat (csak új bejegyzésnél, ha van becslés).
    private var odometerSuggestion: String? {
        guard editing == nil, let v = vehicle, let est = v.estimatedCurrentKm else { return nil }
        return String(format: "%.0f", units.distanceUnit.fromKm(est))
    }

    private func save() {
        guard valid else { return }
        let storedKm   = Int(units.distanceUnit.toKm(num(km) ?? 0))
        let storedLiters: Double
        let storedPPL: Double
        if isElectric {
            // A `liters` mező kWh-t tárol, a `pricePerLiter` €/kWh-t — nincs konverzió.
            storedLiters = num(volume) ?? 0
            storedPPL    = num(price) ?? 0
        } else {
            storedLiters = units.volumeUnit.toLiters(num(volume) ?? 0)
            storedPPL    = units.volumeUnit.pricePerLiter(fromPricePerUnit: num(price) ?? 0)
        }
        let stationStr = station.isEmpty ? NSLocalizedString("fuel.unknown", comment: "") : station

        if let e = editing {
            e.km = storedKm; e.liters = storedLiters; e.pricePerLiter = storedPPL
            e.fullTank = fullTank; e.date = date; e.station = stationStr
            e.receiptImageData = receiptImageData
            e.attachmentData = attachmentData
            e.attachmentName = attachmentName
        } else {
            guard let vehicle else { dismiss(); return }
            let e = FuelEntry(date: date, km: storedKm, liters: storedLiters,
                              pricePerLiter: storedPPL, fullTank: fullTank, station: stationStr,
                              receiptImageData: receiptImageData,
                              attachmentData: attachmentData,
                              attachmentName: attachmentName)
            ctx.insert(e); e.vehicle = vehicle
            appState.lastSavedEntryID = e.id     // napló-sor felvillantása
        }
        try? ctx.save()

        // Km-alapú emlékeztetők ellenőrzése az új km-állással
        if let vehicle {
            NotificationManager.shared.checkOdometerReminders(
                vehicle.reminders, currentKm: storedKm)
            // Teli tank esetén: tankolás-előrejelzés értesítés ütemezése
            if fullTank {
                // Kis késleltetés, hogy a SwiftData mentés biztosan lefusson
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    NotificationManager.shared.scheduleRefuelPrediction(for: vehicle)
                }
            }
        }

        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { didSave = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { dismiss() }
    }
}

// =====================================================================
// MARK: - Emlékeztető űrlap (dátum + km alapú)
// =====================================================================
struct ReminderForm: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(UnitPreferences.self) private var units
    @Environment(StoreManager.self) private var store

    let editing: Reminder?
    var vehicle: Vehicle?

    @State private var type: ReminderType = .inspection
    @State private var title = ""
    @State private var dueDate = Date()
    @State private var note = ""
    @State private var triggerType: ReminderTriggerType = .date
    @State private var lastServiceKm = ""
    @State private var intervalKm = ""
    @State private var warningKm = ""
    @State private var didSave = false
    @State private var gatedFeature: Feature? = nil
    @State private var showPickerlCalc = false

    private var valid: Bool {
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        if triggerType == .odometer || triggerType == .both {
            return Int(lastServiceKm) != nil && Int(intervalKm) != nil
        }
        return true
    }
    private var daysUntil: Int {
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: Date()),
                                  to: cal.startOfDay(for: dueDate)).day ?? 0
    }
    private var currentVehicleKm: Int { vehicle?.currentKm ?? 0 }

    var body: some View {
        ZStack {
            Palette.surface.ignoresSafeArea()
            if didSave {
                SuccessOverlay(text: String(format: NSLocalizedString("rem.success", comment: ""), title))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeader(title: editing == nil ? "rem.new" : "rem.edit")
                            .padding(.bottom, 6)

                        // ── Típusválasztó ─────────────────────────────
                        Text("rem.type").font(.caption).fontWeight(.medium)
                            .foregroundStyle(Palette.sub).padding(.leading, 2)

                        // 1. sor: dátum-alapú típusok
                        typeSelectorRow(types: [.inspection, .service, .insurance, .vignette])
                        // 2. sor: km-alapú típusok
                        typeSelectorRow(types: [.oilChange, .tireChange, .airFilter, .brakes, .timing])

                        LabeledField(title: "rem.name", text: $title,
                                     placeholder: type.label)

                        // ── Trigger típus ─────────────────────────────
                        Text("rem.trigger").font(.caption).fontWeight(.medium)
                            .foregroundStyle(Palette.sub).padding(.leading, 2)
                        HStack(spacing: 6) {
                            triggerButton(.date,     icon: "calendar",           key: "rem.trigger.date")
                            triggerButton(.odometer, icon: "gauge.with.needle",  key: "rem.trigger.km")
                            triggerButton(.both,     icon: "arrow.triangle.merge", key: "rem.trigger.both")
                        }

                        // ── Dátum (ha date vagy both) ─────────────────
                        if triggerType == .date || triggerType == .both {
                            DatePicker("rem.due", selection: $dueDate, displayedComponents: .date)
                                .datePickerStyle(.compact).tint(Palette.accent)
                                .padding(14)
                                .background(Palette.paper,
                                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            // §57a: esedékesség kiszámítása az első forgalomba helyezésből
                            if type == .inspection {
                                Button { showPickerlCalc = true } label: {
                                    Label("pickerl.calc.button", systemImage: "checkmark.seal")
                                        .font(.subheadline).fontWeight(.medium)
                                        .foregroundStyle(Palette.accent)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 14).padding(.vertical, 10)
                                        .background(Palette.accentSoft,
                                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(PressableStyle())
                            }
                            if triggerType == .date {
                                infoRow(icon: "bell.fill",
                                        text: String(format: NSLocalizedString("rem.days.info", comment: ""),
                                                     daysUntil),
                                        color: Palette.accent, bg: Palette.accentSoft)
                            }
                        }

                        // ── Km-mezők (ha odometer vagy both) ──────────
                        if triggerType == .odometer || triggerType == .both {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 12) {
                                    LabeledField(title: "rem.km.last",
                                                 text: $lastServiceKm,
                                                 placeholder: "\(currentVehicleKm)",
                                                 keyboard: .numberPad,
                                                 suffix: units.distanceUnit.shortLabel,
                                                 bigNumber: true)
                                    LabeledField(title: "rem.km.interval",
                                                 text: $intervalKm,
                                                 placeholder: "\(type.defaultIntervalKm ?? 10000)",
                                                 keyboard: .numberPad,
                                                 suffix: units.distanceUnit.shortLabel,
                                                 bigNumber: true)
                                }
                                LabeledField(title: "rem.km.warning",
                                             text: $warningKm,
                                             placeholder: "\(type.defaultWarningKm)",
                                             keyboard: .numberPad,
                                             suffix: units.distanceUnit.shortLabel,
                                             bigNumber: false)

                                // Előnézet: következő km
                                if let last = Int(lastServiceKm), let interval = Int(intervalKm), interval > 0 {
                                    let nextKm = last + interval
                                    let remaining = nextKm - currentVehicleKm
                                    infoRow(
                                        icon: "gauge.with.needle",
                                        text: String(format: NSLocalizedString("rem.km.preview", comment: ""),
                                                     nextKm, max(0, remaining),
                                                     units.distanceUnit.shortLabel),
                                        color: remaining <= 0 ? Palette.danger : Palette.accent,
                                        bg: remaining <= 0 ? Palette.dangerSoft : Palette.accentSoft
                                    )
                                }
                            }
                        }

                        LabeledField(title: "rem.note", text: $note, placeholder: "")

                        SaveButton(title: "rem.save", valid: valid, action: save).padding(.top, 4)
                    }
                    .padding(20)
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: didSave)
        .onAppear(perform: prefill)
        .onChange(of: type) { _, newType in
            // Típusváltáskor automatikusan kitölti az ajánlott intervallumot
            if let def = newType.defaultIntervalKm, intervalKm.isEmpty {
                intervalKm = String(def)
                warningKm  = String(newType.defaultWarningKm)
            }
            // Km-alapú típusoknál alapból km triggert ajánl – de csak Pro-nál,
            // különben a free felhasználó észrevétlenül zárolt triggert kapna.
            if newType.supportsOdometer && triggerType == .date && store.has(.kmReminders) {
                withAnimation { triggerType = .odometer }
            }
        }
        .sheet(item: $gatedFeature) { UpgradeNudgeView(feature: $0) }
        .sheet(isPresented: $showPickerlCalc) {
            PickerlCalculatorSheet(vehicle: vehicle) { due in
                dueDate = due
                if title.trimmingCharacters(in: .whitespaces).isEmpty {
                    title = NSLocalizedString("pickerl.reminder.title", comment: "")
                }
            }
        }
    }

    // ── Típussor ────────────────────────────────────────────────────────
    private func typeSelectorRow(types: [ReminderType]) -> some View {
        HStack(spacing: 5) {
            ForEach(types) { t in
                let active = t == type
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { type = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.systemImage).font(.scaled(16))
                            .foregroundStyle(active ? t.color : Palette.sub)
                        Text(verbatim: t.label).font(.scaled(8)).fontWeight(active ? .bold : .medium)
                            .foregroundStyle(active ? Palette.ink : Palette.sub)
                            .multilineTextAlignment(.center).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(active ? Palette.surface : .clear,
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: active ? .black.opacity(0.08) : .clear, radius: 3, y: 1)
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(4)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // ── Trigger gomb ─────────────────────────────────────────────────────
    private func triggerButton(_ t: ReminderTriggerType,
                               icon: String, key: LocalizedStringKey) -> some View {
        let active = t == triggerType
        // A km és "mindkettő" trigger Pro funkció
        let needsPro = (t == .odometer || t == .both) && !store.has(.kmReminders)
        return Button {
            if needsPro {
                gatedFeature = .kmReminders
            } else {
                withAnimation(.spring(response: 0.3)) { triggerType = t }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.scaled(12))
                Text(key).font(.caption).fontWeight(active ? .bold : .medium)
                if needsPro {
                    Image(systemName: "lock.fill").font(.scaled(8))
                        .foregroundStyle(Palette.accent)
                }
            }
            .foregroundStyle(active ? Palette.surface : Palette.sub)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(active ? Palette.ink : Palette.paper,
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Palette.line, lineWidth: active ? 0 : 1))
        }
        .buttonStyle(PressableStyle())
        .frame(maxWidth: .infinity)
    }

    // ── Info sor ──────────────────────────────────────────────────────────
    private func infoRow(icon: String, text: String, color: Color, bg: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(color)
            Text(verbatim: text).font(.caption).fontWeight(.medium).foregroundStyle(color)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .card(bg)
    }

    private func prefill() {
        guard let r = editing else {
            dueDate = Date()
            // Km-mezők prefill a jármű aktuális km-állásával
            if let v = vehicle { lastServiceKm = String(v.currentKm) }
            return
        }
        type = r.type; title = r.title; dueDate = r.dueDate; note = r.note
        triggerType = r.triggerType
        lastServiceKm = String(r.lastServiceKm)
        intervalKm    = String(r.intervalKm)
        warningKm     = String(r.warningKm)
    }

    private func save() {
        guard valid else { return }

        // Km értékek konvertálása (megjelenítési egység → km)
        let storedLast     = Int(units.distanceUnit.toKm(Double(Int(lastServiceKm) ?? 0)))
        let storedInterval = Int(units.distanceUnit.toKm(Double(Int(intervalKm) ?? 10000)))
        let storedWarning  = Int(units.distanceUnit.toKm(Double(Int(warningKm) ?? 1000)))

        let saved: Reminder
        if let r = editing {
            r.type = type; r.title = title; r.dueDate = dueDate
            r.note = note.isEmpty ? "—" : note
            r.triggerType = triggerType
            r.lastServiceKm = storedLast
            r.intervalKm    = storedInterval
            r.warningKm     = storedWarning
            saved = r
        } else {
            guard let vehicle else { dismiss(); return }
            let r = Reminder(type: type, title: title, dueDate: dueDate,
                             note: note.isEmpty ? "—" : note,
                             triggerType: triggerType,
                             lastServiceKm: storedLast,
                             intervalKm: storedInterval,
                             warningKm: storedWarning)
            ctx.insert(r); r.vehicle = vehicle
            saved = r
        }
        try? ctx.save()

        if triggerType == .date || triggerType == .both {
            NotificationManager.shared.schedule(for: saved)
        }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { didSave = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { dismiss() }
    }
}

// =====================================================================
// MARK: - Szerviz űrlap
// =====================================================================
struct ServiceForm: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(UnitPreferences.self) private var units

    let editing: ServiceRecord?
    var vehicle: Vehicle?

    @State private var title = ""
    @State private var date = Date()
    @State private var km = ""
    @State private var cost = ""
    @State private var parts = ""
    @State private var shop = ""
    @State private var shopPhone = ""
    @State private var shopAddress = ""
    @State private var receiptImageData: Data? = nil
    @State private var attachmentData: Data? = nil
    @State private var attachmentName: String = ""
    @State private var didSave = false

    private var valid: Bool { !title.isEmpty && num(km) != nil && num(cost) != nil }

    var body: some View {
        ZStack {
            Palette.surface.ignoresSafeArea()
            if didSave {
                SuccessOverlay(text: String(format: NSLocalizedString("svc.success", comment: ""),
                                           Fmt.currency(num(cost) ?? 0, units)))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeader(title: editing == nil ? "svc.new" : "svc.edit")
                            .padding(.bottom, 6)

                        LabeledField(title: "svc.desc", text: $title, placeholder: "")
                        DatePicker("fuel.date", selection: $date, displayedComponents: .date)
                            .datePickerStyle(.compact).tint(Palette.accent)
                            .padding(14)
                            .background(Palette.paper,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        HStack(spacing: 12) {
                            LabeledField(title: "fuel.odometer", text: $km,
                                         placeholder: "187 000", keyboard: .numberPad,
                                         suffix: units.distanceUnit.shortLabel, bigNumber: true)
                            LabeledField(title: "svc.cost", text: $cost,
                                         placeholder: "320.00", keyboard: .decimalPad,
                                         suffix: units.currencySymbol, bigNumber: true)
                        }
                        LabeledField(title: "svc.parts", text: $parts, placeholder: "")
                        LabeledField(title: "svc.shop", text: $shop, placeholder: "")
                        LabeledField(title: "svc.phone", text: $shopPhone,
                                     placeholder: "+43 1 234 5678", keyboard: .phonePad)
                        LabeledField(title: "svc.address", text: $shopAddress,
                                     placeholder: "Schubertring 1-3, 1010 Wien")

                        // Számlafotó: kamera vagy fotótár
                        ReceiptPhotoSection(imageData: $receiptImageData)

                        // Dokumentum-melléklet: PDF, szöveg, táblázat, kép stb.
                        DocumentAttachmentSection(data: $attachmentData,
                                                  name: $attachmentName)

                        SaveButton(title: "svc.save", valid: valid, action: save).padding(.top, 4)
                    }
                    .padding(20)
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: didSave)
        .onAppear(perform: prefill)
    }

    private func prefill() {
        guard let s = editing else { date = Date(); return }
        title = s.title; date = s.date
        km   = String(format: "%.0f", units.distanceUnit.fromKm(Double(s.km)))
        cost = String(format: "%.2f", s.cost)
        parts = s.parts; shop = s.shop
        shopPhone = s.shopPhone; shopAddress = s.shopAddress
        receiptImageData = s.receiptImageData
        attachmentData = s.attachmentData
        attachmentName = s.attachmentName
    }

    private func save() {
        guard valid else { return }
        let storedKm = Int(units.distanceUnit.toKm(num(km) ?? 0))
        if let s = editing {
            s.title = title; s.date = date; s.km = storedKm; s.cost = num(cost) ?? 0
            s.parts = parts.isEmpty ? "—" : parts; s.shop = shop.isEmpty ? "—" : shop
            s.shopPhone = shopPhone; s.shopAddress = shopAddress
            s.receiptImageData = receiptImageData
            s.attachmentData = attachmentData
            s.attachmentName = attachmentName
        } else {
            guard let vehicle else { dismiss(); return }
            let s = ServiceRecord(date: date, title: title, km: storedKm, cost: num(cost) ?? 0,
                                  parts: parts.isEmpty ? "—" : parts,
                                  shop: shop.isEmpty ? "—" : shop,
                                  shopPhone: shopPhone, shopAddress: shopAddress,
                                  receiptImageData: receiptImageData,
                                  attachmentData: attachmentData,
                                  attachmentName: attachmentName)
            ctx.insert(s); s.vehicle = vehicle
        }
        try? ctx.save()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { didSave = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { dismiss() }
    }
}

// =====================================================================
// MARK: - Jármű űrlap
// =====================================================================
struct VehicleForm: View {
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Environment(UnitPreferences.self) private var units

    let editing: Vehicle?

    @State private var name = ""
    @State private var trim = ""
    @State private var fuelKind = "Petrol"
    @State private var plate = ""
    @State private var km = ""
    @State private var colorHex = "23445C"
    @State private var tankCap = ""
    @State private var didSave = false
    @State private var confirmDelete = false

    private let fuelKinds = ["Petrol", "Diesel", "Electric", "Hybrid"]
    private let swatches  = ["23445C","C77F2E","5E8B74","8A6FA8","4A7A96","B5482F","75808A","1C2226"]
    private var valid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }
    /// Igaz, ha a kiválasztott üzemanyag tisztán elektromos. Ennek alapján
    /// a kapacitás-mezőt kWh egységgel (akkumulátor) jelenítjük meg.
    private var isEVKind: Bool { fuelKind == "Electric" }

    var body: some View {
        ZStack {
            Palette.surface.ignoresSafeArea()
            if didSave {
                SuccessOverlay(text: String(format: NSLocalizedString("veh.success", comment: ""), name))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeader(title: editing == nil ? "veh.new" : "veh.edit")
                            .padding(.bottom, 6)

                        LabeledField(title: "veh.name", text: $name, placeholder: "Audi A4")
                        LabeledField(title: "veh.trim", text: $trim, placeholder: "2.0 TDI")

                        VStack(alignment: .leading, spacing: 6) {
                            Text("veh.fuel").font(.caption).fontWeight(.medium)
                                .foregroundStyle(Palette.sub).padding(.leading, 2)
                            Picker("veh.fuel", selection: $fuelKind) {
                                ForEach(fuelKinds, id: \.self) { kind in
                                    Text(LocalizedStringKey("fk.\(kind.lowercased())")).tag(kind)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        HStack(spacing: 12) {
                            LabeledField(title: "veh.plate", text: $plate, placeholder: "W-12345A")
                            LabeledField(title: "veh.km", text: $km,
                                         placeholder: "184 230", keyboard: .numberPad,
                                         suffix: units.distanceUnit.shortLabel, bigNumber: true)
                        }

                        // Tank/akku kapacitás: EV-nél kWh (pl. 58), egyébként liter (pl. 55)
                        LabeledField(title: isEVKind ? "veh.battery" : "veh.tank",
                                     text: $tankCap,
                                     placeholder: isEVKind ? "58" : "55",
                                     keyboard: .decimalPad,
                                     suffix: isEVKind ? "kWh" : "L")
                        Text(isEVKind ? "veh.battery.hint" : "veh.tank.hint")
                            .font(.caption2).foregroundStyle(Palette.sub.opacity(0.85))
                            .padding(.leading, 2).padding(.top, -4)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("veh.color").font(.caption).fontWeight(.medium)
                                .foregroundStyle(Palette.sub).padding(.leading, 2)
                            HStack(spacing: 10) {
                                ForEach(swatches, id: \.self) { hex in
                                    let on = hex == colorHex
                                    Circle().fill(Color(hex: hex)).frame(width: 30, height: 30)
                                        .overlay(Circle()
                                            .strokeBorder(Palette.ink.opacity(on ? 0.9 : 0),
                                                          lineWidth: 2).padding(-3))
                                        .onTapGesture {
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                                colorHex = hex
                                            }
                                        }
                                }
                            }
                        }
                        .padding(.vertical, 2)

                        SaveButton(title: editing == nil ? "veh.add" : "veh.save",
                                   valid: valid, action: save).padding(.top, 4)

                        if editing != nil {
                            Button(role: .destructive) { confirmDelete = true } label: {
                                Label("veh.delete", systemImage: "trash")
                                    .fontWeight(.semibold).foregroundStyle(Palette.danger)
                                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                            }
                            .buttonStyle(PressableStyle())
                            .confirmationDialog("veh.delete.confirm",
                                                isPresented: $confirmDelete,
                                                titleVisibility: .visible) {
                                Button("veh.delete.action", role: .destructive, action: deleteVehicle)
                                Button("cancel", role: .cancel) {}
                            } message: { Text(verbatim: deleteMessage) }
                        }
                    }
                    .padding(20)
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: didSave)
        .onAppear(perform: prefill)
    }

    private func prefill() {
        guard let v = editing else { return }
        name = v.name; trim = v.trim; fuelKind = v.fuelKind; plate = v.plate
        km = String(format: "%.0f", units.distanceUnit.fromKm(Double(v.km)))
        colorHex = v.colorHex
        if let cap = v.tankCapacityL, cap > 0 {
            // egész értéknél ne mutassunk tizedest (55, ne 55,0)
            tankCap = cap.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f", cap)
                : String(cap).replacingOccurrences(of: ".", with: Locale.current.decimalSeparator ?? ".")
        }
    }

    private func save() {
        guard valid else { return }
        let storedKm = Int(units.distanceUnit.toKm(num(km) ?? 0))
        // Üres mező vagy ≤ 0 → nil (marad a becslés). Egyébként a megadott liter.
        let cap: Double? = {
            guard let c = num(tankCap), c > 0 else { return nil }
            return c
        }()
        if let v = editing {
            v.name = name; v.trim = trim; v.fuelKind = fuelKind
            v.plate = plate; v.km = storedKm; v.colorHex = colorHex
            v.tankCapacityL = cap
        } else {
            let v = Vehicle(name: name, trim: trim, fuelKind: fuelKind,
                            plate: plate, km: storedKm, colorHex: colorHex,
                            tankCapacityL: cap)
            ctx.insert(v)
            appState.selectedVehicleID = v.id
        }
        try? ctx.save()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { didSave = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { dismiss() }
    }

    private func deleteVehicle() {
        guard let v = editing else { return }
        NotificationManager.shared.cancelAll(for: v.reminders)
        ctx.delete(v); try? ctx.save(); dismiss()
    }

    /// A cascade-törléssel elvesző összes rekord száma (a megerősítéshez).
    private var deleteRecordCount: Int {
        guard let v = editing else { return 0 }
        return v.fuelEntries.count + v.services.count + v.reminders.count
             + v.businessTrips.count + v.expenses.count
    }
    /// A jármű nevét és az elvesző rekordok számát megnevező figyelmeztetés.
    private var deleteMessage: String {
        guard let v = editing else { return NSLocalizedString("veh.delete.body", comment: "") }
        return String(format: NSLocalizedString("veh.delete.body.count", comment: ""),
                      v.name, deleteRecordCount)
    }
}

// =====================================================================
// MARK: - Valutakonverter (online ECB ráták + offline fallback)
// =====================================================================
// Forrás: https://www.frankfurter.app  (open source, ingyenes, kulcs nélküli)
// Az ECB napi referencia-árfolyamát szolgáltatja.
//
// A konverter a már KIFIZETETT TELJES összeget váltja át a felhasználó
// pénznemére, és a tankolás mennyisége alapján kiszámolja az egységárat
// is — így a űrlap `price` mezőjébe közvetlenül a számolt egységárat tudjuk
// beilleszteni.

/// FullyFilled pénznem-szimbólumok → ISO 4217 kódok (frankfurter.app-hoz)
private let fullyFilledCurrencyISO: [String: String] = [
    "€":   "EUR",
    "$":   "USD",
    "£":   "GBP",
    "Ft":  "HUF",
    "¥":   "JPY",
    "kr":  "SEK",
    "CHF": "CHF",
]

enum CurrencyRates {
    /// EUR-bázisú közelítő ráták (offline fallback). Frissül online lekéréskor.
    static var perEUR: [String: Double] = [
        "EUR": 1.0,
        "USD": 1.08,
        "GBP": 0.85,
        "HUF": 395.0,
        "JPY": 160.0,
        "SEK": 11.5,
        "CHF": 0.95,
    ]

    /// `amount` átszámítása `from` → `to` pénznem-szimbólumra.
    static func convert(_ amount: Double, fromSymbol: String, toSymbol: String) -> Double {
        guard let fromISO = fullyFilledCurrencyISO[fromSymbol],
              let toISO   = fullyFilledCurrencyISO[toSymbol],
              let rateFrom = perEUR[fromISO],
              let rateTo   = perEUR[toISO],
              rateFrom > 0 else {
            return amount
        }
        return amount * (rateTo / rateFrom)
    }
}

/// Online árfolyam-szolgáltatás (frankfurter.app).
/// Egyszerű async hívás; 7 mp-es timeout, és csendes fallback offline rátákra.
enum CurrencyService {
    struct FrankfurterResponse: Decodable {
        let amount: Double
        let base: String
        let date: String
        let rates: [String: Double]
    }

    /// Lekérdezi az EUR-bázisú rátákat a támogatott valutákra és frissíti
    /// a `CurrencyRates.perEUR` szótárt. Sikertelen kérés esetén megtartja
    /// az offline fallback értékeket.
    /// - Returns: a ráták forrásának dátuma (yyyy-MM-dd), vagy `nil` offline hiba esetén.
    static func refresh() async -> String? {
        let targets = fullyFilledCurrencyISO.values
            .filter { $0 != "EUR" }
            .sorted()
            .joined(separator: ",")
        guard let url = URL(string: "https://api.frankfurter.app/latest?from=EUR&to=\(targets)") else {
            return nil
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 7
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return nil
            }
            let decoded = try JSONDecoder().decode(FrankfurterResponse.self, from: data)
            await MainActor.run {
                CurrencyRates.perEUR["EUR"] = 1.0
                for (iso, rate) in decoded.rates {
                    CurrencyRates.perEUR[iso] = rate
                }
            }
            return decoded.date
        } catch {
            return nil
        }
    }
}

struct CurrencyConverterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(UnitPreferences.self) private var units

    /// A tankolt mennyiség (literben mért, a `units.volumeUnit.toLiters`
    /// átszámítva), hogy az egységár kiszámolható legyen.
    let liters: Double
    /// Visszahívás az átszámított egységárral (felhasználó pénznemében / liter).
    let onUseUnitPrice: (Double) -> Void

    @State private var amountStr: String = ""
    @State private var fromCurrency: String = "Ft"
    @State private var rateDate: String? = nil
    @State private var isLoading = true

    private var amount: Double { Double(amountStr.replacingOccurrences(of: ",", with: ".")) ?? 0 }
    private var convertedTotal: Double {
        CurrencyRates.convert(amount, fromSymbol: fromCurrency, toSymbol: units.currencySymbol)
    }
    private var unitPrice: Double {
        liters > 0 ? convertedTotal / liters : 0
    }
    private var oneUnitRate: Double {
        CurrencyRates.convert(1, fromSymbol: fromCurrency, toSymbol: units.currencySymbol)
    }
    private var canUse: Bool { amount > 0 && liters > 0 && unitPrice > 0 }

    var body: some View {
        ZStack {
            Palette.surface.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SheetHeader(title: "fuel.converter.title")
                        .padding(.bottom, 4)

                    // Forrás teljes összeg + pénznem
                    VStack(alignment: .leading, spacing: 8) {
                        Text("fuel.converter.total")
                            .font(.caption).fontWeight(.medium)
                            .foregroundStyle(Palette.sub).padding(.leading, 2)
                        HStack(spacing: 10) {
                            TextField("0", text: $amountStr)
                                .keyboardType(.decimalPad)
                                .font(.num(22, .bold))
                                .foregroundStyle(Palette.ink)
                                .padding(14)
                                .background(Palette.paper,
                                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            Picker("", selection: $fromCurrency) {
                                ForEach(UnitPreferences.currencies, id: \.self) { sym in
                                    Text(verbatim: sym).tag(sym)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(Palette.accent)
                            .padding(.horizontal, 14).padding(.vertical, 12)
                            .background(Palette.accentSoft,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }

                    // Eredmény: teljes ár célpénznemben + számolt egységár
                    VStack(alignment: .leading, spacing: 10) {
                        Text("fuel.converter.result")
                            .font(.caption).fontWeight(.medium)
                            .foregroundStyle(Palette.sub).padding(.leading, 2)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(verbatim: String(format: "%.2f", convertedTotal))
                                    .font(.num(28, .heavy)).foregroundStyle(Palette.accent)
                                    .lineLimit(1).minimumScaleFactor(0.6)
                                Text(verbatim: units.currencySymbol)
                                    .font(.num(20, .bold)).foregroundStyle(Palette.accent.opacity(0.7))
                                Spacer()
                            }
                            if liters > 0 {
                                HStack(spacing: 4) {
                                    Text("fuel.converter.unit.price")
                                        .font(.caption).foregroundStyle(Palette.sub)
                                    Spacer()
                                    Text(verbatim: String(format: "%.3f %@/%@",
                                                          unitPrice,
                                                          units.currencySymbol,
                                                          units.volumeUnit.shortLabel))
                                        .font(.subheadline).fontWeight(.semibold)
                                        .foregroundStyle(Palette.ink)
                                }
                            } else {
                                Text("fuel.converter.need.volume")
                                    .font(.caption).foregroundStyle(Palette.peak)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card(Palette.accentSoft)
                    }

                    // Ráta info + dátum + source
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            if isLoading { ProgressView().scaleEffect(0.7) }
                            Text(verbatim: String(format: "1 %@ ≈ %.4f %@",
                                                  fromCurrency, oneUnitRate, units.currencySymbol))
                                .font(.caption2).foregroundStyle(Palette.sub)
                        }
                        if let d = rateDate {
                            Text(verbatim: String(format: NSLocalizedString("fuel.converter.rate.date", comment: ""), d))
                                .font(.caption2).foregroundStyle(Palette.sub)
                        } else if !isLoading {
                            Text("fuel.converter.offline")
                                .font(.caption2).foregroundStyle(Palette.sub)
                        }
                        Text("fuel.converter.source")
                            .font(.caption2).foregroundStyle(Palette.sub.opacity(0.8))
                    }
                    .padding(.leading, 2)

                    // Beillesztés egységárként
                    Button {
                        onUseUnitPrice(unitPrice)
                        dismiss()
                    } label: {
                        Text("fuel.converter.use")
                            .font(.headline).foregroundStyle(Palette.onAction)
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                            .background(canUse ? Palette.action : Palette.sub,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(!canUse)
                    .padding(.top, 4)
                }
                .padding(20)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            rateDate = await CurrencyService.refresh()
            isLoading = false
        }
    }
}
