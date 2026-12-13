import SwiftUI
import SwiftData
import WebKit

// =====================================================================
// MARK: - Kilométernapló főnézet
// =====================================================================

struct MileageLogView: View {
    let vehicle: Vehicle

    @Environment(\.modelContext) private var ctx
    @Environment(UnitPreferences.self) private var units
    @Query(sort: \BusinessTrip.date, order: .reverse) private var allTrips: [BusinessTrip]

    @State private var showNew   = false
    @State private var editing: BusinessTrip? = nil
    @State private var showExport = false

    private var trips: [BusinessTrip] {
        allTrips.filter { $0.vehicle?.id == vehicle.id }
    }

    // ── Összesítők ──────────────────────────────────────────────────
    private var totalKm: Double     { trips.reduce(0) { $0 + $1.billableDistanceKm } }
    private var totalAmount: Double { trips.reduce(0) { $0 + $1.deductibleAmount } }
    private var thisMonthKm: Double {
        let cal = Calendar.current
        let now = cal.dateComponents([.year, .month], from: Date())
        return trips.filter {
            let c = cal.dateComponents([.year, .month], from: $0.date)
            return c.year == now.year && c.month == now.month
        }.reduce(0) { $0 + $1.billableDistanceKm }
    }

    /// Az évi 30 000 km-es adómentes plafon (AT) a felhasználóra vonatkozik, nem a
    /// járműre — ezért az összes jármű útjait számoljuk az aktuális naptári évben.
    private var kmOverCapThisYear: Double {
        guard units.selectedMileagePresetID == "AT" else { return 0 }
        let year = Calendar.current.component(.year, from: Date())
        return MileageRules.kmOverCap(in: year, trips: allTrips)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                if trips.isEmpty {
                    emptyState
                } else {
                    List {
                        // Összesítő kártyák
                        Section {
                            summaryCards
                                .listRowBackground(Color.clear)
                                .listRowInsets(.init())
                                .listRowSeparator(.hidden)
                            if kmOverCapThisYear > 0 {
                                capWarning
                                    .listRowBackground(Color.clear)
                                    .listRowInsets(.init(top: 0, leading: 16, bottom: 8, trailing: 16))
                                    .listRowSeparator(.hidden)
                            }
                        }

                        // Utak listája
                        ForEach(trips) { trip in
                            tripRow(trip)
                                .contentShape(Rectangle())
                                .onTapGesture { editing = trip }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        withAnimation { ctx.delete(trip); try? ctx.save() }
                                    } label: { Label("action.delete", systemImage: "trash") }
                                    Button { editing = trip } label: {
                                        Label("action.edit", systemImage: "pencil")
                                    }.tint(Palette.accent)
                                }
                                .cardRow()
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Palette.paper)
                }
            }
            .navigationTitle("mileage.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 4) {
                        if !trips.isEmpty {
                            Button { showExport = true } label: {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                        Button { showNew = true } label: {
                            Image(systemName: "plus")
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showNew) {
            BusinessTripForm(editing: nil, vehicle: vehicle)
        }
        .sheet(item: $editing) {
            BusinessTripForm(editing: $0, vehicle: vehicle)
        }
        .sheet(isPresented: $showExport) {
            MileageExportView(vehicle: vehicle, trips: trips)
        }
    }

    // ── Összesítő kártyák ───────────────────────────────────────────
    private var summaryCards: some View {
        HStack(spacing: 10) {
            mileageCard(
                title: NSLocalizedString("mileage.total.km", comment: ""),
                value: Fmt.distance(Int(totalKm), units),
                bg: Palette.accentSoft, fg: Palette.accent
            )
            mileageCard(
                title: NSLocalizedString("mileage.total.amount", comment: ""),
                value: Fmt.currency(totalAmount, units),
                bg: Palette.peakSoft, fg: Palette.peak
            )
            mileageCard(
                title: NSLocalizedString("mileage.this.month", comment: ""),
                value: Fmt.distance(Int(thisMonthKm), units),
                bg: Palette.surface, fg: Palette.sub
            )
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private var capWarning: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Palette.danger)
            Text(verbatim: String(format: NSLocalizedString("mileage.cap.warning", comment: ""),
                                  Fmt.distance(Int(kmOverCapThisYear), units)))
                .font(.caption).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.dangerSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func mileageCard(title: String, value: String,
                             bg: Color, fg: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: title)
                .font(.scaled(9, .semibold))
                .foregroundStyle(Palette.sub)
                .textCase(.uppercase).tracking(0.3).lineLimit(1)
            Text(verbatim: value)
                .font(.num(14, .bold)).foregroundStyle(fg).lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10).background(bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // ── Út sor ──────────────────────────────────────────────────────
    private func tripRow(_ trip: BusinessTrip) -> some View {
        HStack(spacing: 14) {
            // Dátum oszlop
            VStack(spacing: 2) {
                Text(verbatim: DateFmt.monthAbbrev.string(from: trip.date).uppercased())
                    .font(.scaled(9, .bold))
                    .foregroundStyle(Palette.accent)
                Text(verbatim: Calendar.current.component(.day, from: trip.date)
                        .formatted())
                    .font(.system(.title3).weight(.heavy))
                    .foregroundStyle(Palette.ink)
            }
            .frame(width: 34)

            // Tartalom
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: trip.partner.isEmpty ? trip.purpose
                                                    : trip.purpose + " · " + trip.partner)
                    .fontWeight(.semibold).foregroundStyle(Palette.ink).lineLimit(1)
                if !trip.from.isEmpty || !trip.to.isEmpty {
                    let route = [trip.from, trip.to]
                        .filter { !$0.isEmpty }.joined(separator: " → ")
                    Text(verbatim: route)
                        .font(.caption).foregroundStyle(Palette.sub).lineLimit(1)
                }
                HStack(spacing: 4) {
                    if trip.isReturn {
                        Text("mileage.return")
                            .font(.caption2).fontWeight(.semibold)
                            .foregroundStyle(Palette.surface)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Palette.sub, in: Capsule())
                    }
                    if trip.isLateEntry {
                        Label("trip.flag.late", systemImage: "clock.arrow.circlepath")
                            .font(.caption2).foregroundStyle(Palette.sub)
                    }
                    if trip.wasEdited {
                        Label("trip.flag.edited", systemImage: "pencil")
                            .font(.caption2).foregroundStyle(Palette.sub)
                    }
                }
            }

            Spacer()

            // Összeg
            VStack(alignment: .trailing, spacing: 3) {
                Text(verbatim: Fmt.currency(trip.deductibleAmount, units))
                    .fontWeight(.semibold).foregroundStyle(Palette.ink)
                Text(verbatim: Fmt.distance(Int(trip.billableDistanceKm), units))
                    .font(.caption).foregroundStyle(Palette.sub)
            }
        }
        .padding(.vertical, 6)
    }

    // ── Üres állapot ────────────────────────────────────────────────
    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "briefcase")
                .font(.scaled(44)).foregroundStyle(Palette.line)
            Text("mileage.empty.title")
                .font(.headline).foregroundStyle(Palette.ink)
            Text("mileage.empty.body")
                .font(.subheadline).foregroundStyle(Palette.sub)
                .multilineTextAlignment(.center).padding(.horizontal, 40)
            Button { showNew = true } label: {
                Label("mileage.add", systemImage: "plus")
                    .font(.headline).foregroundStyle(Palette.surface)
                    .padding(.horizontal, 24).padding(.vertical, 13)
                    .background(Palette.action,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PressableStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// =====================================================================
// MARK: - Üzleti út beviteli form
// =====================================================================

struct BusinessTripForm: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(UnitPreferences.self) private var units

    let editing: BusinessTrip?
    let vehicle: Vehicle

    @State private var date = Date()
    @State private var purpose = ""
    @State private var from = ""
    @State private var to = ""
    @State private var distanceStr = ""
    @State private var isReturn = false
    @State private var rateStr = ""
    @State private var didSave = false
    // Fahrtenbuch
    @State private var partner = ""
    @State private var odoStartStr = ""
    @State private var odoEndStr = ""

    // Előre definiált célok (lokalizálható lenne, de ezek általánosak)
    private let purposePresets = [
        NSLocalizedString("mileage.preset.client", comment: ""),
        NSLocalizedString("mileage.preset.office", comment: ""),
        NSLocalizedString("mileage.preset.meeting", comment: ""),
        NSLocalizedString("mileage.preset.training", comment: ""),
        NSLocalizedString("mileage.preset.delivery", comment: ""),
    ]

    private func n(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }
    /// Km-óraállás a felhasználó egységében beírva → km-ben tárolva (nil, ha üres).
    private func odoKm(_ s: String) -> Int? {
        let v = n(s)
        return v > 0 ? Int(units.distanceUnit.toKm(v).rounded()) : nil
    }
    /// Hibás, ha mindkét állás meg van adva, de az érkezési nem nagyobb.
    private var odoInvalid: Bool {
        if let s = odoKm(odoStartStr), let e = odoKm(odoEndStr) { return e <= s }
        return false
    }
    private var odoMissing: Bool { odoKm(odoStartStr) == nil || odoKm(odoEndStr) == nil }

    private var valid: Bool {
        !purpose.trimmingCharacters(in: .whitespaces).isEmpty && n(distanceStr) > 0 && !odoInvalid
    }

    /// Ha mindkét km-óraállás megvan, a távolság abból számolódik
    /// (oda-vissza útnál a megtett táv fele az egy irányú távolság).
    private func recomputeDistanceFromOdometer() {
        let s = n(odoStartStr), e = n(odoEndStr)
        guard s > 0, e > s else { return }
        let oneWay = isReturn ? (e - s) / 2 : (e - s)
        distanceStr = oneWay.rounded() == oneWay
            ? String(format: "%.0f", oneWay) : String(format: "%.1f", oneWay)
    }
    private var displayDistance: Double { n(distanceStr) * (isReturn ? 2 : 1) }
    private var billableKm: Double { units.distanceUnit.toKm(displayDistance) }
    private var amount: Double { billableKm * n(rateStr) }

    var body: some View {
        ZStack {
            Palette.surface.ignoresSafeArea()
            if didSave {
                SuccessOverlay(
                    text: String(format: NSLocalizedString("mileage.saved", comment: ""),
                                 Fmt.currency(amount, units))
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeader(title: editing == nil ? "mileage.new" : "mileage.edit")
                            .padding(.bottom, 6)

                        // Dátum
                        DatePicker("fuel.date", selection: $date,
                                   displayedComponents: .date)
                            .datePickerStyle(.compact).tint(Palette.accent)
                            .padding(14)
                            .background(Palette.paper,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        // Cél (szabad szöveg + gyors presets)
                        VStack(alignment: .leading, spacing: 6) {
                            LabeledField(title: "mileage.purpose",
                                         text: $purpose,
                                         placeholder: NSLocalizedString("mileage.preset.client", comment: ""))
                            // Preset chipek
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(purposePresets, id: \.self) { preset in
                                        Button { purpose = preset } label: {
                                            Text(verbatim: preset)
                                                .font(.caption).fontWeight(.medium)
                                                .foregroundStyle(purpose == preset
                                                    ? Palette.surface : Palette.ink)
                                                .padding(.horizontal, 10).padding(.vertical, 6)
                                                .background(purpose == preset
                                                    ? Palette.ink : Palette.paper,
                                                    in: Capsule())
                                        }
                                        .buttonStyle(PressableStyle())
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }

                        // Helyszínek (opcionális)
                        HStack(spacing: 12) {
                            LabeledField(title: "mileage.from", text: $from,
                                         placeholder: NSLocalizedString("mileage.from.hint", comment: ""))
                            LabeledField(title: "mileage.to", text: $to,
                                         placeholder: NSLocalizedString("mileage.to.hint", comment: ""))
                        }

                        // Üzleti partner (a Finanzamt konkrét célt vár, nem csak „ügyféllátogatás")
                        LabeledField(title: "trip.partner", text: $partner,
                                     placeholder: NSLocalizedString("trip.partner.hint", comment: ""))

                        // Km-óraállás az út elején és végén (Fahrtenbuch)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 12) {
                                LabeledField(title: "trip.odo.start", text: $odoStartStr,
                                             placeholder: "184 230", keyboard: .numberPad,
                                             suffix: units.distanceUnit.shortLabel)
                                LabeledField(title: "trip.odo.end", text: $odoEndStr,
                                             placeholder: "184 320", keyboard: .numberPad,
                                             suffix: units.distanceUnit.shortLabel)
                            }
                            if odoInvalid {
                                Text("trip.odo.invalid")
                                    .font(.caption).foregroundStyle(Palette.danger)
                            } else if odoMissing {
                                Text("trip.odo.hint")
                                    .font(.caption).foregroundStyle(Palette.sub)
                            }
                        }

                        // Távolság + oda-vissza
                        HStack(spacing: 12) {
                            LabeledField(
                                title: "mileage.distance",
                                text: $distanceStr,
                                placeholder: "45",
                                keyboard: .decimalPad,
                                suffix: units.distanceUnit.shortLabel,
                                bigNumber: true
                            )
                            VStack(alignment: .leading, spacing: 6) {
                                Text("mileage.return.label")
                                    .font(.caption).fontWeight(.medium)
                                    .foregroundStyle(Palette.sub)
                                Toggle("", isOn: $isReturn)
                                    .labelsHidden().tint(Palette.accent)
                                    .padding(.top, 4)
                            }
                        }

                        // Km-pénz ráta
                        LabeledField(
                            title: "mileage.rate",
                            text: $rateStr,
                            placeholder: String(format: "%.2f", MileageRules.defaultRateAT),
                            keyboard: .decimalPad,
                            suffix: units.currencySymbol + "/km"
                        )

                        // Előnézet kártya
                        if valid && n(rateStr) > 0 {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("mileage.preview.km")
                                        .font(.caption).foregroundStyle(Palette.sub)
                                    Text(verbatim: Fmt.distance(Int(billableKm), units))
                                        .font(.num(15, .bold)).foregroundStyle(Palette.ink)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("mileage.preview.amount")
                                        .font(.caption).foregroundStyle(Palette.sub)
                                    Text(verbatim: Fmt.currency(amount, units))
                                        .font(.num(20, .heavy)).foregroundStyle(Palette.accent)
                                }
                            }
                            .padding(14)
                            .card(Palette.accentSoft)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        }

                        SaveButton(title: editing == nil ? "mileage.save" : "mileage.update",
                                   valid: valid, action: save).padding(.top, 4)
                    }
                    .padding(20)
                    .animation(.spring(response: 0.35), value: valid && n(rateStr) > 0)
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: didSave)
        .onAppear(perform: prefill)
        .onChange(of: odoStartStr) { _, _ in recomputeDistanceFromOdometer() }
        .onChange(of: odoEndStr)   { _, _ in recomputeDistanceFromOdometer() }
        .onChange(of: isReturn)    { _, _ in recomputeDistanceFromOdometer() }
    }

    private func prefill() {
        if let t = editing {
            date        = t.date
            purpose     = t.purpose
            from        = t.from
            to          = t.to
            distanceStr = String(format: "%.1f",
                                 units.distanceUnit.fromKm(t.distanceKm))
            isReturn    = t.isReturn
            rateStr     = String(format: "%.2f", t.ratePerKm)
            partner     = t.partner
            odoStartStr = t.odometerStart.map { odoDisplay($0) } ?? ""
            odoEndStr   = t.odometerEnd.map { odoDisplay($0) } ?? ""
        } else {
            rateStr = String(format: "%.2f", units.mileageRatePerKm)
            // Indulási km-óraállás: a legutóbbi ismert állás (utolsó tankolás vagy
            // utolsó út vége) — a felhasználó javíthatja.
            let lastTripEnd = vehicle.businessTrips.compactMap(\.odometerEnd).max() ?? 0
            let start = max(vehicle.currentKm, lastTripEnd)
            if start > 0 { odoStartStr = odoDisplay(start) }
        }
    }

    private func odoDisplay(_ km: Int) -> String {
        String(format: "%.0f", units.distanceUnit.fromKm(Double(km)))
    }

    private func save() {
        guard valid else { return }
        let storedKm   = units.distanceUnit.toKm(n(distanceStr))
        let storedRate = n(rateStr)

        let newStart = odoKm(odoStartStr), newEnd = odoKm(odoEndStr)
        let cleanPartner = partner.trimmingCharacters(in: .whitespaces)

        if let t = editing {
            // Változásnapló: a Finanzamt az utólag módosított, nyom nélküli
            // bejegyzést elutasíthatja — minden mentett eltérést rögzítünk.
            var log = TripChangeLog(trip: t)
            log.track("date",    DateFmt.shortDate.string(from: t.date), DateFmt.shortDate.string(from: date))
            log.track("purpose", t.purpose, purpose)
            log.track("partner", t.partner, cleanPartner)
            log.track("from",    t.from, from)
            log.track("to",      t.to, to)
            log.track("distance", String(format: "%.1f", t.distanceKm), String(format: "%.1f", storedKm))
            log.track("return",  t.isReturn ? "1" : "0", isReturn ? "1" : "0")
            log.track("rate",    String(format: "%.2f", t.ratePerKm), String(format: "%.2f", storedRate))
            log.track("odoStart", t.odometerStart.map { String($0) } ?? "", newStart.map { String($0) } ?? "")
            log.track("odoEnd",   t.odometerEnd.map { String($0) } ?? "", newEnd.map { String($0) } ?? "")
            log.commit()

            t.date = date; t.purpose = purpose; t.from = from; t.to = to
            t.distanceKm = storedKm; t.isReturn = isReturn; t.ratePerKm = storedRate
            t.partner = cleanPartner; t.odometerStart = newStart; t.odometerEnd = newEnd
        } else {
            let t = BusinessTrip(date: date, purpose: purpose,
                                 from: from, to: to,
                                 distanceKm: storedKm,
                                 isReturn: isReturn,
                                 ratePerKm: storedRate,
                                 odometerStart: newStart, odometerEnd: newEnd,
                                 partner: cleanPartner)
            ctx.insert(t); t.vehicle = vehicle
        }
        try? ctx.save()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { didSave = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { dismiss() }
    }
}

// =====================================================================
// MARK: - Kilométernapló PDF export
// =====================================================================

struct MileageExportView: View {
    let vehicle: Vehicle
    let trips: [BusinessTrip]

    @Environment(UnitPreferences.self) private var units
    @Environment(\.dismiss) private var dismiss

    @State private var period: ExportPeriod = .monthly
    @State private var customStart = Calendar.current.date(
        byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var customEnd   = Date()
    @State private var isGenerating = false
    @State private var pdfURL: URL? = nil
    @State private var errorMessage: String? = nil

    private var filteredTrips: [BusinessTrip] {
        let (start, end) = period.dateRange(customStart: customStart, customEnd: customEnd)
        return trips.filter { $0.date >= start && $0.date <= end }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {

                        // Időszak
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "calendar")
                                    .font(.scaled(13, .semibold))
                                    .foregroundStyle(Palette.accent)
                                Text("export.period")
                                    .font(.subheadline).fontWeight(.semibold)
                                    .foregroundStyle(Palette.ink)
                            }
                            VStack(spacing: 0) {
                                ForEach(ExportPeriod.allCases) { p in
                                    Button {
                                        withAnimation(.spring(response: 0.3)) { period = p }
                                    } label: {
                                        HStack {
                                            Text(p.localizedLabel).foregroundStyle(Palette.ink)
                                            Spacer()
                                            if p == period {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(Palette.accent)
                                            }
                                        }
                                        .padding(.horizontal, 16).padding(.vertical, 13)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    if p != ExportPeriod.allCases.last {
                                        Divider().padding(.leading, 16)
                                    }
                                }
                            }
                            .card()

                            if period == .custom {
                                VStack(spacing: 10) {
                                    DatePicker("export.custom.from", selection: $customStart,
                                               displayedComponents: .date)
                                        .datePickerStyle(.compact).tint(Palette.accent)
                                        .padding(14)
                                        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    DatePicker("export.custom.to", selection: $customEnd,
                                               in: customStart..., displayedComponents: .date)
                                        .datePickerStyle(.compact).tint(Palette.accent)
                                        .padding(14)
                                        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                            }
                        }

                        // Előnézet: utak száma
                        HStack(spacing: 10) {
                            Image(systemName: "list.bullet")
                                .foregroundStyle(Palette.accent)
                            Text(verbatim: String(format: NSLocalizedString("mileage.export.count", comment: ""),
                                                  filteredTrips.count))
                                .font(.subheadline).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(verbatim: Fmt.currency(
                                filteredTrips.reduce(0) { $0 + $1.deductibleAmount }, units))
                                .font(.num(16, .bold)).foregroundStyle(Palette.accent)
                        }
                        .padding(14).card(Palette.accentSoft)

                        if let err = errorMessage {
                            Text(verbatim: err).font(.caption).foregroundStyle(Palette.danger)
                                .padding(14).card(Palette.dangerSoft)
                        }

                        if let url = pdfURL {
                            ShareLink(
                                item: url,
                                preview: SharePreview(url.lastPathComponent,
                                                      icon: Image(systemName: "doc.fill"))
                            ) {
                                Label("export.share", systemImage: "square.and.arrow.up")
                                    .font(.headline).foregroundStyle(Palette.surface)
                                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                                    .background(Palette.action,
                                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())

                            Button {
                                withAnimation { pdfURL = nil }
                            } label: {
                                Label("export.regenerate", systemImage: "arrow.clockwise")
                                    .font(.subheadline).foregroundStyle(Palette.accent)
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                            }
                            .buttonStyle(PressableStyle())
                        } else {
                            Button(action: generate) {
                                Group {
                                    if isGenerating {
                                        HStack(spacing: 10) {
                                            ProgressView().tint(Palette.surface)
                                            Text("export.generating")
                                        }
                                    } else {
                                        Label("export.generate", systemImage: "doc.badge.arrow.up")
                                    }
                                }
                                .font(.headline).foregroundStyle(Palette.surface)
                                .frame(maxWidth: .infinity).padding(.vertical, 17)
                                .background(Palette.ink,
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())
                            .disabled(isGenerating || filteredTrips.isEmpty)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("mileage.export.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { DismissButton() }
            }
            .animation(.spring(response: 0.35), value: period)
        }
        .presentationDetents([.large])
    }

    private func generate() {
        isGenerating = true; errorMessage = nil
        let tripsToExport = filteredTrips
        let periodLabel   = period.headerLabel(customStart: customStart, customEnd: customEnd)
        let v = vehicle; let u = units
        Task {
            let html = mileageHTML(trips: tripsToExport, vehicle: v,
                                   periodLabel: periodLabel, units: u)
            let renderer = PDFRenderer()
            guard let data = await renderer.render(html: html) else {
                await MainActor.run { errorMessage = NSLocalizedString("export.error", comment: "")
                                     isGenerating = false }
                return
            }
            let fname = "\(v.name)-Mileage-\(periodLabel).pdf"
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "")
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(fname)
            try? data.write(to: url)
            await MainActor.run { pdfURL = url; isGenerating = false }
        }
    }

    // ── HTML generálás ──────────────────────────────────────────────
    private func mileageHTML(trips: [BusinessTrip], vehicle: Vehicle,
                             periodLabel: String, units: UnitPreferences) -> String {
        let totalKm     = trips.reduce(0) { $0 + $1.billableDistanceKm }
        let totalAmount = trips.reduce(0) { $0 + $1.deductibleAmount }
        // Vegyes tételek (pl. 2024: 0,42 és 2025-től 0,50 €/km) esetén tartományt mutatunk.
        let rates = Set(trips.map { ($0.ratePerKm * 100).rounded() / 100 })
        let rateText: String = {
            guard let lo = rates.min(), let hi = rates.max() else {
                return String(format: "%.2f %@/km", units.mileageRatePerKm, units.currencySymbol)
            }
            return lo == hi ? String(format: "%.2f %@/km", lo, units.currencySymbol)
                            : String(format: "%.2f–%.2f %@/km", lo, hi, units.currencySymbol)
        }()
        let gen = String(format: NSLocalizedString("export.pdf.generated", comment: ""),
                         DateFmt.longDate.string(from: Date()))
        func odo(_ km: Int?) -> String {
            guard let km else { return "—" }
            return String(format: "%.0f", units.distanceUnit.fromKm(Double(km)))
        }

        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
             .replacingOccurrences(of: "<", with: "&lt;")
             .replacingOccurrences(of: ">", with: "&gt;")
        }

        var rows = ""
        var logRows = ""
        for t in trips {
            let route = [t.from, t.to].filter { !$0.isEmpty }.joined(separator: " → ")
            var flags: [String] = []
            if t.isLateEntry { flags.append(NSLocalizedString("trip.flag.late", comment: "")) }
            if t.wasEdited   { flags.append(NSLocalizedString("trip.flag.edited", comment: "")) }
            let partnerLine = t.partner.isEmpty ? "" : "<div class=\"sub\">\(esc(t.partner))</div>"
            let flagLine = flags.isEmpty ? "" : "<div class=\"flag\">\(esc(flags.joined(separator: " · ")))</div>"
            rows += """
            <tr>
              <td>\(esc(DateFmt.shortDate.string(from: t.date)))</td>
              <td><div style="font-weight:600">\(esc(t.purpose))</div>\(partnerLine)\(flagLine)</td>
              <td class="sub">\(esc(route))</td>
              <td class="r">\(esc(odo(t.odometerStart)))</td>
              <td class="r">\(esc(odo(t.odometerEnd)))</td>
              <td class="r">\(esc(Fmt.distance(Int(t.distanceKm), units)))\(t.isReturn ? " ×2" : "")</td>
              <td class="r">\(esc(Fmt.distance(Int(t.billableDistanceKm), units)))</td>
              <td class="r">\(esc(Fmt.currency(t.deductibleAmount, units)))</td>
            </tr>
            """
            for line in t.changeLog {
                guard let e = TripChangeLog.parse(line) else { continue }
                let when = e.date.map { DateFmt.shortDate.string(from: $0) } ?? "—"
                logRows += """
                <tr><td>\(esc(DateFmt.shortDate.string(from: t.date)))</td>
                <td>\(esc(when))</td><td>\(esc(TripChangeLog.fieldLabel(e.field)))</td>
                <td class="sub">\(esc(e.old.isEmpty ? "—" : e.old))</td>
                <td>\(esc(e.new.isEmpty ? "—" : e.new))</td></tr>
                """
            }
        }
        let logSection = logRows.isEmpty ? "" : """
        <div class="log-title">\(esc(NSLocalizedString("trip.changelog.title", comment: "")))</div>
        <table class="log"><thead><tr>
          <th>\(esc(NSLocalizedString("fuel.date", comment: "")))</th>
          <th>\(esc(NSLocalizedString("trip.changelog.when", comment: "")))</th>
          <th>\(esc(NSLocalizedString("trip.changelog.field", comment: "")))</th>
          <th>\(esc(NSLocalizedString("trip.changelog.old", comment: "")))</th>
          <th>\(esc(NSLocalizedString("trip.changelog.new", comment: "")))</th>
        </tr></thead><tbody>\(logRows)</tbody></table>
        """

        return """
        <!DOCTYPE html><html><head><meta charset="UTF-8"><style>
        *{box-sizing:border-box;margin:0;padding:0;}
        @page{size:A4;margin:14mm 15mm 12mm 15mm;}
        body{font-family:-apple-system,'Helvetica Neue',Arial,sans-serif;
             font-size:10px;color:#1B1A16;}
        .hdr{display:flex;justify-content:space-between;align-items:flex-start;
             padding-bottom:14px;border-bottom:2.5px solid #1A2026;margin-bottom:18px;}
        .hdr-app{font-size:10px;font-weight:700;color:#1A2026;letter-spacing:1.2px;
                 text-transform:uppercase;margin-bottom:5px;}
        .hdr-name{font-size:20px;font-weight:800;margin-bottom:2px;}
        .hdr-sub{font-size:10px;color:#5C6670;}
        .hdr-r{text-align:right;}
        .hdr-period{font-size:12px;font-weight:700;margin-bottom:3px;}
        .summary{display:flex;gap:8px;margin-bottom:18px;}
        .sc{flex:1;background:#F4F5F2;border-radius:7px;padding:10px 12px;}
        .sc-label{font-size:8px;font-weight:700;color:#5C6670;text-transform:uppercase;
                  letter-spacing:.5px;margin-bottom:4px;}
        .sc-value{font-size:15px;font-weight:800;color:#1A2026;}
        table{width:100%;border-collapse:collapse;}
        thead tr{background:#1B1A16;}
        thead th{color:white;padding:6px 8px;text-align:left;font-weight:700;font-size:8.5px;}
        thead th.r{text-align:right;}
        tbody tr:nth-child(even) td{background:#F9F8F4;}
        tbody td{padding:5px 8px;border-bottom:1px solid #E3E6E9;font-size:9px;}
        tbody td.r{text-align:right;font-weight:600;}
        tbody td.sub{font-size:8px;color:#5C6670;}
        tfoot tr td{background:#F4F5F2;font-weight:700;padding:5px 8px;font-size:9px;}
        div.sub{font-size:8px;color:#5C6670;margin-top:1px;}
        .flag{font-size:7.5px;color:#B5482F;margin-top:2px;}
        .log-title{margin:18px 0 6px;font-size:10px;font-weight:800;text-transform:uppercase;letter-spacing:.6px;}
        table.log thead tr{background:#5C6670;}
        .note{margin-top:14px;font-size:8px;color:#5C6670;line-height:1.5;}
        .footer{margin-top:20px;padding-top:8px;border-top:1px solid #E3E6E9;
                display:flex;justify-content:space-between;font-size:8.5px;color:#5C6670;}
        </style></head><body>

        <div class="hdr">
          <div>
            <div class="hdr-app">FullyFilled · \(esc(NSLocalizedString("mileage.title", comment: "")))</div>
            <div class="hdr-name">\(esc(vehicle.name))</div>
            <div class="hdr-sub">\(esc(vehicle.subtitle)) · \(esc(vehicle.plate))</div>
          </div>
          <div class="hdr-r">
            <div class="hdr-period">\(esc(NSLocalizedString("mileage.export.title", comment: "")))</div>
            <div class="hdr-sub">\(esc(periodLabel))</div>
          </div>
        </div>

        <div class="summary">
          <div class="sc">
            <div class="sc-label">\(esc(NSLocalizedString("mileage.total.km", comment: "")))</div>
            <div class="sc-value">\(esc(Fmt.distance(Int(totalKm), units)))</div>
          </div>
          <div class="sc">
            <div class="sc-label">\(esc(NSLocalizedString("mileage.rate.label", comment: ""))) (\(esc(rateText)))</div>
            <div class="sc-value" style="color:#E8843C">\(esc(Fmt.currency(totalAmount, units)))</div>
          </div>
          <div class="sc">
            <div class="sc-label">\(esc(NSLocalizedString("mileage.export.count.label", comment: "")))</div>
            <div class="sc-value" style="color:#1B1A16">\(trips.count)</div>
          </div>
        </div>

        <table>
          <thead><tr>
            <th>\(esc(NSLocalizedString("fuel.date", comment: "")))</th>
            <th>\(esc(NSLocalizedString("mileage.purpose", comment: "")))</th>
            <th>\(esc(NSLocalizedString("mileage.route", comment: "")))</th>
            <th class="r">\(esc(NSLocalizedString("trip.odo.start", comment: "")))</th>
            <th class="r">\(esc(NSLocalizedString("trip.odo.end", comment: "")))</th>
            <th class="r">\(esc(NSLocalizedString("mileage.distance", comment: "")))</th>
            <th class="r">\(esc(NSLocalizedString("mileage.billable", comment: "")))</th>
            <th class="r">\(esc(NSLocalizedString("mileage.amount", comment: "")))</th>
          </tr></thead>
          <tbody>\(rows)</tbody>
          <tfoot><tr>
            <td colspan="6">\(esc(NSLocalizedString("export.total", comment: "")))</td>
            <td class="r">\(esc(Fmt.distance(Int(totalKm), units)))</td>
            <td class="r">\(esc(Fmt.currency(totalAmount, units)))</td>
          </tr></tfoot>
        </table>
        \(logSection)
        <div class="note">\(esc(NSLocalizedString("mileage.export.disclaimer", comment: "")))</div>

        <div class="footer">
          <span>FullyFilled · iOS</span>
          <span>\(esc(gen))</span>
        </div>
        </body></html>
        """
    }
}
