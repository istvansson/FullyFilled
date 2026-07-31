import SwiftUI
import SwiftData
import Charts

// MARK: - CO2 színskála (megosztott)
fileprivate func co2Color(_ gPerKm: Double) -> Color {
    switch gPerKm {
    case ..<100:  return Color(hex: "2D7A2D")
    case ..<120:  return Palette.accent
    case ..<150:  return Palette.peak
    default:      return Palette.danger
    }
}

// MARK: - Avatar ikon
struct Avatar: View {
    let system: String
    var fg: Color = Palette.accent
    var bg: Color = Palette.accentSoft
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(bg).frame(width: 44, height: 44)
            Image(systemName: system).font(.scaled(17, .semibold)).foregroundStyle(fg)
        }
    }
}

// MARK: - Tankolás-sor
struct FuelRow: View {
    let entry: FuelEntry
    @Environment(UnitPreferences.self) private var units

    var body: some View {
        HStack(spacing: 14) {
            Avatar(system: "fuelpump.fill")
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entry.station)
                    .font(.scaled(15, .semibold)).foregroundStyle(Palette.ink)
                Text(verbatim: DateFmt.shortDate.string(from: entry.date))
                    .font(.scaled(12)).foregroundStyle(Palette.sub)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 6) {
                    if entry.receiptImageData != nil { ReceiptBadge() }
                    if entry.attachmentData != nil { AttachmentBadge() }
                    Text(verbatim: Fmt.currency(entry.totalCost, units))
                        .font(.num(15, .semibold)).foregroundStyle(Palette.ink)
                }
                if entry.consumption > 0 {
                    let isEV = entry.vehicle?.isElectric ?? false
                    Text(verbatim: isEV
                            ? Fmt.consumptionEV(entry.consumption, units)
                            : Fmt.consumption(entry.consumption, units))
                        .font(.num(12)).foregroundStyle(Palette.sub)
                }
                if entry.co2GPerKm > 0 {
                    Text(verbatim: Fmt.co2GPerKm(entry.co2GPerKm))
                        .font(.num(12)).foregroundStyle(co2Color(entry.co2GPerKm))
                }
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}

// =====================================================================
// MARK: - Dashboard (Áttekintés)
// =====================================================================
struct DashboardView: View {
    let vehicle: Vehicle
    @Environment(UnitPreferences.self) private var units
    @Environment(StoreManager.self) private var store
    @Environment(AppState.self) private var appState
    @Query(sort: \Vehicle.name) private var vehicles: [Vehicle]
    @State private var showFuelForm = false
    @State private var showVehicleSwitcher = false
    @State private var showSettings = false
    @State private var showTripCalc = false
    @State private var showMileageLog = false
    @State private var showExpenses = false
    @State private var gatedFeature: Feature? = nil
    @State private var editingEntry: FuelEntry? = nil
    @State private var editingReminder: Reminder? = nil

    private var recent: [FuelEntry] { Array(vehicle.fuelEntriesSorted.prefix(3)) }
    private var nextReminder: Reminder? {
        vehicle.remindersSorted.first { r in
            let s = r.status(currentKm: vehicle.currentKm)
            return s == .overdue || s == .warning || r.daysUntil >= -7
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {

                    // Fejléc – jármű neve + üzemanyag
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: vehicle.name)
                                .font(.display(28, .bold)).foregroundStyle(Palette.ink)
                                .lineLimit(1).minimumScaleFactor(0.65)
                            Text(verbatim: vehicle.subtitle.uppercased())
                                .font(.caption).fontWeight(.semibold)
                                .foregroundStyle(Palette.sub).tracking(0.6)
                        }
                        Spacer()
                        if vehicles.count > 1 {
                            Button { showVehicleSwitcher = true } label: {
                                Circle().fill(vehicle.color.opacity(0.18)).frame(width: 38, height: 38)
                                    .overlay(Circle().fill(vehicle.color).frame(width: 26, height: 26))
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(.bottom, 4)

                    // Kettős-energia műszer – a fő mutató (ha van fogyasztás-adat)
                    if let avg = vehicle.averageConsumption, !vehicle.isElectric {
                        DaylightHero(
                            consumptionL100: avg,
                            consumptionText: Fmt.consumption(avg, units),
                            rangeText: vehicle.estimatedRangeKm.map {
                                Fmt.distance(Int($0), units)
                            },
                            statusOK: nextReminder == nil)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    } else if let range = vehicle.estimatedRangeKm,
                              let level = vehicle.estimatedTankLevel {
                        // Visszaesés: elektromos / kevés adat → hatótáv-kártya
                        rangeCard(vehicle: vehicle, rangeKm: range, level: level)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    }

                    // Sürgős emlékeztető kártya – kattintásra megnyitja a szerkesztőjét.
                    // A korábbi piros (danger) helyett halvány kékes-szürke kerettel
                    // jelzünk, ami nyugodtabb és illeszkedik a Daylight palettához.
                    if let r = nextReminder {
                        let overdue = r.status(currentKm: vehicle.currentKm) == .overdue
                        Button {
                            editingReminder = r
                        } label: {
                            HStack(spacing: 12) {
                                Avatar(system: r.type.systemImage,
                                       fg: overdue ? Palette.alert : Palette.peak,
                                       bg: overdue ? Palette.alertSoft : Palette.peakSoft)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: r.title).fontWeight(.semibold).foregroundStyle(Palette.ink)
                                    Text(verbatim: urgentText(for: r))
                                        .font(.caption).foregroundStyle(overdue ? Palette.alert : Palette.peak)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption).fontWeight(.semibold)
                                    .foregroundStyle(Palette.sub)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(overdue ? Palette.alertSoft : Palette.peakSoft,
                                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .strokeBorder(overdue ? Palette.alert.opacity(0.35)
                                                          : Palette.line,
                                                  lineWidth: overdue ? 1.5 : 1)
                            )
                            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
                        }
                        .buttonStyle(PressableStyle())
                    }

                    // Statisztikai kártyák – egyforma magas
                    HStack(alignment: .top, spacing: 10) {
                        statCard(
                            title: "dash.consumption.current",
                            value: vehicle.isElectric
                                ? Fmt.consumptionValueEV(vehicle.lastConsumption, units)
                                : Fmt.consumptionValue(vehicle.lastConsumption, units),
                            sub: vehicle.isElectric
                                ? Fmt.consumptionLabelEV(units)
                                : units.consumptionUnit.shortLabel,
                            accent: Palette.accentSoft, fg: Palette.accent
                        )
                        statCard(
                            title: vehicle.isElectric
                                ? "dash.monthly.charging"
                                : "dash.monthly.cost",
                            value: Fmt.currencyValue(vehicle.monthlyFuelCost),
                            sub: units.currencySymbol,
                            accent: Palette.peakSoft, fg: Palette.peak
                        )
                        if !vehicle.isElectric {
                            statCard(
                                title: "dash.monthly.co2",
                                value: vehicle.monthlyCO2Kg > 0
                                    ? Fmt.co2KgValue(vehicle.monthlyCO2Kg) : "—",
                                sub: vehicle.monthlyCO2Kg > 0
                                    ? Fmt.co2KgUnit(vehicle.monthlyCO2Kg) : "kg",
                                accent: Palette.accentSoft, fg: Palette.accent
                            )
                        }
                    }

                    // Legutóbbi tankolások
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Text("dash.recent").font(.subheadline).fontWeight(.semibold)
                                .foregroundStyle(Palette.ink)
                                .lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength: 8)
                            NavigationLink {
                                FuelLogView(vehicle: vehicle)
                            } label: {
                                Text("dash.all").font(.subheadline).foregroundStyle(Palette.accent)
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }
                        if recent.isEmpty {
                            Text("dash.empty")
                                .font(.subheadline).foregroundStyle(Palette.sub)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity).padding(.vertical, 28)
                        } else {
                            ForEach(recent) { e in
                                Button {
                                    editingEntry = e
                                } label: {
                                    FuelRow(entry: e).cardRow()
                                }
                                .buttonStyle(.plain)
                                if e.id != recent.last?.id {
                                    Rectangle().fill(Palette.line).frame(height: 1)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .card()
                }
                .padding(20)
            }
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("tab.overview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 4) {
                        // Másodlagos funkciók menüben
                        Menu {
                            Button {
                                store.has(.mileageLog) ? (showMileageLog = true)
                                                       : (gatedFeature = .mileageLog)
                            } label: {
                                Label("mileage.title", systemImage: "briefcase")
                            }
                            Button {
                                store.has(.tripCalculator) ? (showTripCalc = true)
                                                           : (gatedFeature = .tripCalculator)
                            } label: {
                                Label("trip.title", systemImage: "road.lanes")
                            }
                            Button {
                                store.has(.expenses) ? (showExpenses = true)
                                                     : (gatedFeature = .expenses)
                            } label: {
                                Label("exp.title", systemImage: "creditcard")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .font(.scaled(15, .medium))
                                .foregroundStyle(Palette.sub)
                        }
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape")
                                .font(.scaled(15, .medium))
                                .foregroundStyle(Palette.sub)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showFuelForm) { FuelEntryForm(editing: nil, vehicle: vehicle) }
        .sheet(item: $editingEntry) { FuelEntryForm(editing: $0, vehicle: vehicle) }
        .sheet(item: $editingReminder) { ReminderForm(editing: $0, vehicle: vehicle) }
        .sheet(isPresented: $showVehicleSwitcher) { VehicleSwitcherView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showTripCalc) { TripCalculatorView(vehicle: vehicle) }
        .sheet(isPresented: $showMileageLog) { MileageLogView(vehicle: vehicle) }
        .sheet(isPresented: $showExpenses)   { ExpenseLogView(vehicle: vehicle) }
        .sheet(item: $gatedFeature) { UpgradeNudgeView(feature: $0) }
    }

    private func urgentText(for r: Reminder) -> String {
        let currentKm = vehicle.currentKm
        let rStatus = r.status(currentKm: currentKm)
        if rStatus == .overdue {
            if r.triggerType != .date, r.isOverdue(currentKm: currentKm) {
                return String(format: NSLocalizedString("dash.urgent.km.overdue", comment: ""),
                              abs(r.kmUntilDue(currentKm: currentKm)))
            } else {
                return String(format: NSLocalizedString("dash.urgent.overdue", comment: ""),
                              abs(r.daysUntil))
            }
        } else {
            if r.triggerType != .date {
                return String(format: NSLocalizedString("dash.urgent.km.upcoming", comment: ""),
                              r.kmUntilDue(currentKm: currentKm))
            } else {
                return String(format: NSLocalizedString("dash.urgent.upcoming", comment: ""),
                              r.daysUntil, DateFmt.longDate.string(from: r.dueDate))
            }
        }
    }

    @ViewBuilder
    private func rangeCard(vehicle: Vehicle, rangeKm: Double, level: Double) -> some View {
        let isLow  = vehicle.isLowFuel
        let accent = isLow ? Palette.danger : Palette.accent
        let bg     = isLow ? Palette.dangerSoft : Palette.accentSoft

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                // Szöveg
                VStack(alignment: .leading, spacing: 3) {
                    Text("dash.range.title")
                        .font(.caption).fontWeight(.semibold)
                        .foregroundStyle(Palette.sub).textCase(.uppercase).tracking(0.3)
                    Text(verbatim: Fmt.distance(Int(rangeKm), units))
                        .font(.num(22, .bold)).foregroundStyle(accent)
                }
                Spacer()
                // Napok
                if let days = vehicle.estimatedDaysToRefuel {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("dash.range.days")
                            .font(.caption).fontWeight(.semibold)
                            .foregroundStyle(Palette.sub).textCase(.uppercase).tracking(0.3)
                        Text(verbatim: days < 1
                            ? NSLocalizedString("dash.range.today", comment: "")
                            : String(format: NSLocalizedString("dash.range.days.val", comment: ""),
                                     Int(ceil(days))))
                            .font(.num(16, .bold)).foregroundStyle(accent)
                    }
                }
            }

            // Tank szint progressbar
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: "fuelpump.fill")
                        .font(.scaled(10)).foregroundStyle(Palette.sub)
                    Text("dash.range.level")
                        .font(.caption2).foregroundStyle(Palette.sub)
                    Spacer()
                    Text(verbatim: String(format: "%.0f%%", level * 100))
                        .font(.caption2).fontWeight(.bold).foregroundStyle(accent)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4).fill(Palette.line).frame(height: 6)
                        RoundedRectangle(cornerRadius: 4).fill(accent)
                            .frame(width: geo.size.width * max(0.02, level), height: 6)
                    }
                }
                .frame(height: 6)
            }

            // Alacsony szint figyelmeztetés
            if isLow {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.scaled(11)).foregroundStyle(Palette.danger)
                    Text("dash.range.low")
                        .font(.caption).fontWeight(.semibold).foregroundStyle(Palette.danger)
                }
            }
        }
        .padding(14).card(bg)
    }

    @ViewBuilder
    private func statCard(title: LocalizedStringKey, value: String, sub: String,
                          accent: Color, fg: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).fontWeight(.medium).foregroundStyle(Palette.sub)
                .lineLimit(2, reservesSpace: true)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: value).font(.num(24, .bold)).foregroundStyle(fg)
                .lineLimit(1)
            // Üres sub esetén is fenntartjuk a helyet, hogy a kártyák azonos magasságúak legyenek
            Text(verbatim: sub.isEmpty ? " " : sub)
                .font(.caption2).foregroundStyle(Palette.sub)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14).card(accent)
    }
}

// =====================================================================
// MARK: - Tankolásnapló
// =====================================================================
struct FuelLogView: View {
    let vehicle: Vehicle
    @Environment(\.modelContext) private var ctx
    @Environment(StoreManager.self) private var store
    @Environment(AppState.self) private var appState
    @State private var editing: FuelEntry? = nil
    @State private var showNew = false
    @State private var showExport = false
    @State private var showCSVExport = false
    @State private var showCSVImport = false
    @State private var gatedFeature: Feature? = nil
    @State private var undoSnack: FuelSnapshot? = nil

    var body: some View {
        List {
            ForEach(vehicle.fuelEntriesSorted) { e in
                FuelRow(entry: e)
                    .contentShape(Rectangle())
                    .onTapGesture { editing = e }
                    .saveFlash(appState.lastSavedEntryID == e.id) {
                        appState.lastSavedEntryID = nil
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            let snap = FuelSnapshot(e)
                            withAnimation { ctx.delete(e); try? ctx.save() }
                            withAnimation { undoSnack = snap }
                        } label: { Label("action.delete", systemImage: "trash") }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.visible, edges: .bottom)
                    .listRowSeparatorTint(Palette.line)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden).background(Palette.paper)
        .overlay(alignment: .bottom) {
            if let snap = undoSnack {
                UndoSnackbar { undoDelete(snap) }
            }
        }
        .task(id: undoSnack?.id) {
            guard undoSnack != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            withAnimation { undoSnack = nil }
        }
        .overlay {
            if vehicle.fuelEntriesSorted.isEmpty {
                ContentUnavailableView("log.title", systemImage: "fuelpump",
                                       description: Text("log.empty"))
            }
        }
        .navigationTitle("log.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 4) {
                    Menu {
                        Button {
                            store.has(.pdfExport) ? (showExport = true)
                                                  : (gatedFeature = .pdfExport)
                        } label: { Label("csv.menu.pdf", systemImage: "doc.text") }
                        Button {
                            store.has(.csvExport) ? (showCSVExport = true)
                                                  : (gatedFeature = .csvExport)
                        } label: { Label("csv.menu.export", systemImage: "tablecells") }
                        Button {
                            showCSVImport = true
                        } label: { Label("csv.menu.import", systemImage: "square.and.arrow.down") }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    Button { showNew = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(item: $editing) { FuelEntryForm(editing: $0, vehicle: vehicle) }
        .sheet(isPresented: $showNew) { FuelEntryForm(editing: nil, vehicle: vehicle) }
        .sheet(isPresented: $showExport) { ExportView(vehicle: vehicle, initialType: .fuel) }
        .sheet(isPresented: $showCSVExport) { CSVExportView(vehicle: vehicle) }
        .sheet(isPresented: $showCSVImport) { CSVImportView(vehicle: vehicle) }
        .sheet(item: $gatedFeature) { UpgradeNudgeView(feature: $0) }
    }

    /// A törölt tankolás visszaállítása a pillanatfelvételből.
    private func undoDelete(_ snap: FuelSnapshot) {
        let e = FuelEntry(date: snap.date, km: snap.km, liters: snap.liters,
                          pricePerLiter: snap.pricePerLiter, fullTank: snap.fullTank,
                          station: snap.station,
                          receiptImageData: snap.receipt,
                          attachmentData: snap.attachment,
                          attachmentName: snap.attachmentName)
        ctx.insert(e); e.vehicle = vehicle
        try? ctx.save()
        withAnimation { undoSnack = nil }
    }
}

// Törölt tankolás pillanatfelvétele (visszavonáshoz).
private struct FuelSnapshot: Identifiable {
    let id = UUID()
    let date: Date
    let km: Int
    let liters: Double
    let pricePerLiter: Double
    let fullTank: Bool
    let station: String
    let receipt: Data?
    let attachment: Data?
    let attachmentName: String
    init(_ e: FuelEntry) {
        date = e.date; km = e.km; liters = e.liters; pricePerLiter = e.pricePerLiter
        fullTank = e.fullTank; station = e.station; receipt = e.receiptImageData
        attachment = e.attachmentData
        attachmentName = e.attachmentName
    }
}

// Visszavonás-sáv (a FAB fölött lebeg, ~4 mp után tűnik el).
private struct UndoSnackbar: View {
    let onUndo: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var countdown = false
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Palette.paper).frame(width: 28, height: 28)
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(Palette.line, lineWidth: 1))
                Image(systemName: "trash")
                    .font(.scaled(12, .semibold)).foregroundStyle(Palette.sub)
            }
            Text("undo.deleted")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
            Spacer(minLength: 8)
            Button(action: onUndo) {
                Text("undo.action")
                    .font(.subheadline.weight(.bold)).foregroundStyle(Palette.accent)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 13)
        .background(Palette.surface,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.line, lineWidth: 1))
        .overlay(alignment: .bottomLeading) {
            // visszaszámláló-csík: 4 mp alatt fogy el (szinkronban az auto-eltűnéssel)
            Rectangle().fill(Palette.accent).frame(height: 2)
                .scaleEffect(x: countdown ? 0.0001 : 1, anchor: .leading)
                .padding(.horizontal, 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        .padding(.leading, 20).padding(.trailing, 96).padding(.bottom, 96)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 4)) { countdown = true }
        }
    }
}

// =====================================================================
// MARK: - Emlékeztetők
// =====================================================================
struct RemindersView: View {
    let vehicle: Vehicle?
    @Environment(\.modelContext) private var ctx
    @State private var editing: Reminder? = nil
    @State private var showNew = false
    @State private var completing: Reminder? = nil

    var body: some View {
        NavigationStack {
            Group {
                if let vehicle {
                    List {
                        ForEach(vehicle.remindersSorted) { r in
                            reminderRow(r)
                                .contentShape(Rectangle())
                                .onTapGesture { editing = r }
                                .contextMenu {
                                    Button { editing = r } label: {
                                        Label("action.edit", systemImage: "pencil")
                                    }
                                    Button(role: .destructive) {
                                        withAnimation {
                                            NotificationManager.shared.cancel(for: r)
                                            ctx.delete(r); try? ctx.save()
                                        }
                                    } label: { Label("action.delete", systemImage: "trash") }
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        withAnimation {
                                            NotificationManager.shared.cancel(for: r)
                                            ctx.delete(r); try? ctx.save()
                                        }
                                    } label: { Label("action.delete", systemImage: "trash") }
                                    Button { editing = r } label: { Label("action.edit", systemImage: "pencil") }
                                        .tint(Palette.accent)
                                }
                                .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.visible, edges: .bottom)
                                .listRowSeparatorTint(Palette.line)
                        }
                    }
                    .listStyle(.plain).scrollContentBackground(.hidden).background(Palette.paper)
                    .overlay {
                        if vehicle.remindersSorted.isEmpty {
                            ContentUnavailableView("rs.title", systemImage: "bell",
                                                   description: Text("rs.empty"))
                        }
                    }
                } else {
                    NoVehicleInline()
                }
            }
            .navigationTitle("rs.title")
            .safeAreaInset(edge: .top, spacing: 0) {
                if !NotificationManager.shared.isAuthorized {
                    notifDeniedBanner
                }
            }
        }
        .sheet(item: $editing) { ReminderForm(editing: $0, vehicle: vehicle) }
        .sheet(isPresented: $showNew) { if let v = vehicle { ReminderForm(editing: nil, vehicle: v) } }
        .confirmationDialog(
            String(format: NSLocalizedString("rs.done.confirm", comment: ""), completing?.title ?? ""),
            isPresented: Binding(
                get: { completing != nil },
                set: { if !$0 { completing = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("rs.done.confirm.action") {
                if let r = completing {
                    withAnimation {
                        NotificationManager.shared.cancel(for: r)
                        ctx.delete(r); try? ctx.save()
                    }
                    completing = nil
                }
            }
            Button("cancel", role: .cancel) { completing = nil }
        }
    }

    private var notifDeniedBanner: some View {
        Button {
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "bell.slash.fill").foregroundStyle(Palette.peak)
                VStack(alignment: .leading, spacing: 1) {
                    Text("rs.notif.title").font(.subheadline).fontWeight(.semibold).foregroundStyle(Palette.ink)
                    Text("rs.notif.body").font(.caption).foregroundStyle(Palette.sub)
                }
                Spacer()
                Image(systemName: "arrow.up.right.square").foregroundStyle(Palette.sub)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Palette.peakSoft)
            .overlay(Rectangle().frame(height: 1).foregroundStyle(Palette.line), alignment: .bottom)
        }
        .buttonStyle(PressableStyle())
    }

    private func reminderRow(_ r: Reminder) -> some View {
        let currentKm = vehicle?.currentKm ?? 0
        let status    = r.status(currentKm: currentKm)
        let isOverdue = status == .overdue
        let isWarning = status == .warning
        let accent    = isOverdue ? Palette.danger : (isWarning ? Palette.peak : Palette.sub)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 14) {
                // "Kész" checkbox – kipipálva megerősítést kér és törli az emlékeztetőt
                Button {
                    completing = r
                } label: {
                    Image(systemName: "circle")
                        .font(.scaled(22, .regular))
                        .foregroundStyle(Palette.sub)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ReminderRing(
                    progress: (r.triggerType == .odometer || r.triggerType == .both)
                        ? r.progress(currentKm: currentKm) : nil,
                    color: isOverdue ? Palette.danger
                         : (isWarning ? Palette.peak : Palette.accent),
                    systemImage: r.type.systemImage)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: r.title)
                        .font(.scaled(15, .semibold)).foregroundStyle(Palette.ink)
                    if r.triggerType == .date || r.triggerType == .both {
                        Text(verbatim: DateFmt.shortDate.string(from: r.dueDate))
                            .font(.scaled(12)).foregroundStyle(Palette.sub)
                    }
                    if r.triggerType == .odometer || r.triggerType == .both {
                        let km = r.kmUntilDue(currentKm: currentKm)
                        let txt = km <= 0
                            ? String(format: NSLocalizedString("rs.km.overdue", comment: ""), abs(km))
                            : String(format: NSLocalizedString("rs.km.remaining", comment: ""), km)
                        Text(verbatim: txt).font(.num(12)).foregroundStyle(accent)
                    }
                }
                Spacer()
                // Jobb oldali badge
                VStack(alignment: .trailing, spacing: 2) {
                    if r.triggerType != .odometer {
                        let dBadge = r.daysUntil < 0
                            ? String(format: NSLocalizedString("rs.overdue", comment: ""), abs(r.daysUntil))
                            : String(format: NSLocalizedString("rs.days", comment: ""), r.daysUntil)
                        Text(verbatim: dBadge)
                            .font(.num(11, .bold)).foregroundStyle(accent)
                    }
                    if r.triggerType != .date {
                        let nextKm = r.nextDueKm
                        Text(verbatim: "\(nextKm) km")
                            .font(.num(11, .semibold)).foregroundStyle(Palette.sub)
                    }
                }
            }
        }
    }
}

// =====================================================================
// MARK: - Szerviznapló
// =====================================================================
struct ServiceView: View {
    let vehicle: Vehicle?
    @Environment(\.modelContext) private var ctx
    @Environment(UnitPreferences.self) private var units
    @Environment(StoreManager.self) private var store
    @State private var editing: ServiceRecord? = nil
    @State private var selectedRecord: ServiceRecord? = nil
    @State private var showNew = false
    @State private var showExport = false
    @State private var gatedFeature: Feature? = nil

    var body: some View {
        NavigationStack {
            Group {
                if !store.has(.serviceLog) {
                    FeatureLockedView(feature: .serviceLog)
                } else if let vehicle {
                    List {
                        Section {
                            ForEach(vehicle.serviceRecordsSorted) { s in
                                serviceRow(s)
                                    .contentShape(Rectangle())
                                    .onTapGesture { selectedRecord = s }
                                    .contextMenu {
                                        Button { editing = s } label: {
                                            Label("action.edit", systemImage: "pencil")
                                        }
                                        Button(role: .destructive) {
                                            withAnimation { ctx.delete(s); try? ctx.save() }
                                        } label: { Label("action.delete", systemImage: "trash") }
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            withAnimation { ctx.delete(s); try? ctx.save() }
                                        } label: { Label("action.delete", systemImage: "trash") }
                                        Button { editing = s } label: { Label("action.edit", systemImage: "pencil") }
                                            .tint(Palette.accent)
                                    }
                                    .listRowInsets(EdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.visible, edges: .bottom)
                                    .listRowSeparatorTint(Palette.line)
                            }
                        } header: {
                            HStack {
                                Text("ss.total").font(.caption).foregroundStyle(Palette.sub)
                                Spacer()
                                Text(verbatim: Fmt.currency(vehicle.totalServiceCost, units))
                                    .font(.caption).fontWeight(.bold).foregroundStyle(Palette.ink)
                            }
                            .padding(.bottom, 4)
                        }
                    }
                    .listStyle(.plain).scrollContentBackground(.hidden).background(Palette.paper)
                    .overlay {
                        if vehicle.serviceRecordsSorted.isEmpty {
                            ContentUnavailableView("ss.title", systemImage: "wrench.and.screwdriver",
                                                   description: Text("svc.new"))
                        }
                    }
                } else {
                    NoVehicleInline()
                }
            }
            .navigationTitle("ss.title")
            .toolbar {
                if vehicle != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            store.has(.pdfExport) ? (showExport = true)
                                                  : (gatedFeature = .pdfExport)
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .sheet(item: $selectedRecord) { rec in
            ServiceDetailView(record: rec) { editing = rec }
        }
        .sheet(item: $editing) { ServiceForm(editing: $0, vehicle: vehicle) }
        .sheet(isPresented: $showNew) { if let v = vehicle { ServiceForm(editing: nil, vehicle: v) } }
        .sheet(isPresented: $showExport) { if let v = vehicle { ExportView(vehicle: v, initialType: .service) } }
        .sheet(item: $gatedFeature) { UpgradeNudgeView(feature: $0) }
    }

    private func serviceRow(_ s: ServiceRecord) -> some View {
        HStack(spacing: 14) {
            Avatar(system: "wrench.fill", fg: Palette.sub, bg: Palette.line)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: s.title)
                    .font(.scaled(15, .semibold)).foregroundStyle(Palette.ink)
                Text(verbatim: s.shop).font(.scaled(12)).foregroundStyle(Palette.sub)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 6) {
                    if s.receiptImageData != nil { ReceiptBadge() }
                    if s.attachmentData != nil { AttachmentBadge() }
                    Text(verbatim: Fmt.currency(s.cost, units))
                        .font(.num(15, .semibold)).foregroundStyle(Palette.ink)
                }
                Text(verbatim: DateFmt.shortDate.string(from: s.date))
                    .font(.scaled(12)).foregroundStyle(Palette.sub)
            }
        }
    }
}

// =====================================================================
// MARK: - Statisztika
// =====================================================================
struct StatsView: View {
    let vehicle: Vehicle?
    @Environment(UnitPreferences.self) private var units
    @State private var granularity: StatGranularity = .monthly

    var body: some View {
        NavigationStack {
            Group {
                if let vehicle, vehicle.fuelEntriesSorted.count >= 2 {
                    ScrollView {
                        VStack(spacing: 20) {
                            // Üzemeltetési költség (szintézis: üzemanyag + szerviz + egyéb)
                            CostOfOwnershipCard(vehicle: vehicle)

                            // Bontás-választó (heti / havi / éves)
                            Picker("st.gran", selection: $granularity) {
                                ForEach(StatGranularity.allCases) { g in
                                    Text(g.labelKey).tag(g)
                                }
                            }
                            .pickerStyle(.segmented)

                            // Fogyasztás diagram
                            let consData = vehicle.consumptionSeries(granularity).map { pt in
                                ChartPoint(label: pt.label,
                                           value: units.consumptionUnit.fromL100(pt.value))
                            }
                            StatChartCard(
                                title: "\(NSLocalizedString("st.consumption.label", comment: "")) (\(units.consumptionUnit.shortLabel))",
                                data: consData,
                                color: Palette.accentBright,
                                unitLabel: units.consumptionUnit.shortLabel,
                                format: { String(format: "%.1f", $0) }
                            )

                            // Költség diagram
                            StatChartCard(
                                title: "\(NSLocalizedString("st.cost.label", comment: "")) (\(units.currencySymbol))",
                                data: vehicle.costSeries(granularity),
                                color: Palette.accent,
                                unitLabel: units.currencySymbol,
                                format: { Fmt.currency($0, units) }
                            )

                            // CO₂ diagram (elektromos kivételével)
                            if !vehicle.isElectric && !vehicle.co2Series(granularity).isEmpty {
                                co2Section(vehicle: vehicle)
                            }
                        }
                        .padding(20)
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: granularity)
                    }
                    .background(Palette.paper.ignoresSafeArea())
                } else {
                    VStack(spacing: 16) {
                        Image(systemName: "chart.xyaxis.line")
                            .font(.scaled(48)).foregroundStyle(Palette.line)
                        Text("st.empty").foregroundStyle(Palette.sub).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.paper.ignoresSafeArea())
                }
            }
            .navigationTitle("st.title")
        }
    }

    @ViewBuilder
    private func co2Section(vehicle: Vehicle) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // CO₂/km badge + átlag
            HStack(spacing: 12) {
                if let avgCO2 = vehicle.averageCO2GPerKm {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("st.co2.avg")
                            .font(.caption).fontWeight(.medium).foregroundStyle(Palette.sub)
                        Text(verbatim: Fmt.co2GPerKm(avgCO2))
                            .font(.num(20, .bold)).foregroundStyle(co2Color(avgCO2))
                        // EU-s referenciaértékhez képest
                        let diff = avgCO2 - 120
                        let badge = diff > 0
                            ? String(format: NSLocalizedString("st.co2.above", comment: ""), Int(diff))
                            : String(format: NSLocalizedString("st.co2.below", comment: ""), Int(abs(diff)))
                        Text(verbatim: badge)
                            .font(.caption2).fontWeight(.semibold)
                            .foregroundStyle(diff > 0 ? Palette.danger : Palette.accent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .trailing, spacing: 3) {
                    Text("st.co2.total.year")
                        .font(.caption).fontWeight(.medium).foregroundStyle(Palette.sub)
                    Text(verbatim: Fmt.co2Kg(vehicle.totalCO2Kg))
                        .font(.num(20, .bold)).foregroundStyle(Palette.ink)
                }
            }
            .padding(14).card(Palette.accentSoft)

            // CO₂ oszlopdiagram (a kiválasztott bontásban)
            StatChartCard(
                title: NSLocalizedString("st.co2.monthly", comment: ""),
                data: vehicle.co2Series(granularity),
                color: Palette.accentBright,
                unitLabel: "kg",
                format: { Fmt.co2Kg($0) }
            )
        }
    }
}

// =====================================================================
// MARK: - Interaktív statisztikai oszlopdiagram-kártya
// =====================================================================
// Koppintásra / húzásra kiemeli a kiválasztott oszlopot, és a kártya
// fejlécében megmutatja a periódus pontos értékét + címkéjét.
private struct StatChartCard: View {
    let title: String
    let data: [ChartPoint]
    let color: Color
    let unitLabel: String
    /// Az érték formázása az olvasáshoz (pl. pénznem / fix tizedes).
    let format: (Double) -> String

    @State private var selectedLabel: String?

    private var selectedPoint: ChartPoint? {
        guard let l = selectedLabel else { return nil }
        return data.first { $0.label == l }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title)
                    .font(.subheadline).fontWeight(.semibold).foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                if let p = selectedPoint {
                    // Kiválasztott periódus értéke
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(verbatim: format(p.value))
                            .font(.num(15, .bold)).foregroundStyle(color)
                        Text(verbatim: p.label)
                            .font(.caption2).foregroundStyle(Palette.sub)
                    }
                    .transition(.opacity)
                }
            }

            Chart(data) { pt in
                BarMark(
                    x: .value("x", pt.label),
                    y: .value("y", pt.value),
                    width: .ratio(0.62)
                )
                .foregroundStyle(
                    (selectedLabel == nil || selectedLabel == pt.label
                        ? color : color.opacity(0.28)).gradient
                )
                .cornerRadius(5)
            }
            .chartXSelection(value: $selectedLabel)
            .frame(height: 150)
            .animation(.easeOut(duration: 0.18), value: selectedLabel)
        }
        .padding(16).card()
    }
}

// =====================================================================
// MARK: - Üzemeltetési költség kártya (TCO szintézis)
// =====================================================================
struct CostOfOwnershipCard: View {
    let vehicle: Vehicle
    @Environment(UnitPreferences.self) private var units

    private var fuel: Double    { vehicle.totalFuelCost }
    private var service: Double { vehicle.totalServiceCost }
    private var other: Double   { vehicle.totalExpenseCost }
    private var total: Double   { vehicle.totalCostOfOwnership }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("st.tco.title")
                .font(.subheadline).fontWeight(.semibold).foregroundStyle(Palette.ink)

            // Fő mutató: fajlagos költség (a megjelenítési távegységre vetítve)
            let dist = units.distanceUnit.fromKm(vehicle.trackedDistanceKm)
            if dist > 0 {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Fmt.currency(total / dist, units) + "/" + units.distanceUnit.shortLabel)
                        .font(.num(34, .bold)).foregroundStyle(Palette.accent)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text("st.tco.perkm").font(.caption).foregroundStyle(Palette.sub)
                }
            }

            // Összesen + havi átlag
            HStack(spacing: 12) {
                statBox(label: "st.tco.total", value: Fmt.currency(total, units))
                if let monthly = vehicle.averageMonthlyCost {
                    statBox(label: "st.tco.permonth", value: Fmt.currency(monthly, units))
                }
            }

            // Megoszlás: üzemanyag / szerviz / egyéb
            if total > 0 {
                GeometryReader { geo in
                    let w = geo.size.width
                    let t = max(total, 0.0001)
                    HStack(spacing: 0) {
                        Rectangle().fill(Palette.accentBright).frame(width: w * fuel / t)
                        Rectangle().fill(Color(hex: "7A93A5")).frame(width: w * service / t)
                        Rectangle().fill(Color(hex: "C7CFD6")).frame(width: w * other / t)
                    }
                }
                .frame(height: 10)
                .clipShape(Capsule())

                VStack(alignment: .leading, spacing: 6) {
                    legendRow(color: Palette.accentBright, label: "st.tco.fuel", value: fuel)
                    legendRow(color: Color(hex: "7A93A5"), label: "st.tco.service", value: service)
                    legendRow(color: Color(hex: "C7CFD6"), label: "st.tco.other", value: other)
                }
            }
        }
        .padding(16).card()
    }

    @ViewBuilder
    private func statBox(label: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.caption).foregroundStyle(Palette.sub)
            Text(verbatim: value).font(.num(20, .bold)).foregroundStyle(Palette.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10).padding(.horizontal, 12)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func legendRow(color: Color, label: LocalizedStringKey, value: Double) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.caption).foregroundStyle(Palette.sub)
            Spacer()
            Text(verbatim: Fmt.currency(value, units))
                .font(.caption).fontWeight(.medium).foregroundStyle(Palette.ink)
        }
    }
}

// =====================================================================
// MARK: - Jármű nélküli állapot
// =====================================================================
struct NoVehicle: View {
    let action: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            ContentUnavailableView {
                Label("nv.title", systemImage: "car")
            } description: {
                Text("nv.body")
            } actions: {
                Button("nv.button", action: action)
                    .buttonStyle(.borderedProminent).tint(Palette.accent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.paper.ignoresSafeArea())
    }
}

struct NoVehicleInline: View {
    var body: some View {
        VStack {
            Spacer()
            Text("nv.inline").foregroundStyle(Palette.sub).multilineTextAlignment(.center).padding()
            Spacer()
        }
    }
}

// =====================================================================
// MARK: - Járműváltó + CRUD
// =====================================================================
struct VehicleSwitcherView: View {
    @Query(sort: \Vehicle.name) private var vehicles: [Vehicle]
    @Environment(\.modelContext) private var ctx
    @Environment(AppState.self) private var appState
    @Environment(StoreManager.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var editingVehicle: Vehicle? = nil
    @State private var saleVehicle: Vehicle? = nil
    @State private var showNew = false
    @State private var pendingDelete: Vehicle? = nil
    @State private var gatedFeature: Feature? = nil

    var body: some View {
        NavigationStack {
            List {
                ForEach(vehicles) { v in
                    HStack(spacing: 14) {
                        // Sor-tartalom: kattintásra kiválasztás
                        HStack(spacing: 14) {
                            Circle().fill(v.color).frame(width: 28, height: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: v.name)
                                    .font(.scaled(15, .semibold)).foregroundStyle(Palette.ink)
                                Text(verbatim: v.subtitle)
                                    .font(.scaled(12)).foregroundStyle(Palette.sub)
                            }
                            Spacer()
                            if v.id == appState.selectedVehicleID {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Palette.accent).fontWeight(.semibold)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { appState.selectedVehicleID = v.id; dismiss() }

                        // Dedikált, jól látható szerkesztés-gomb
                        Button {
                            editingVehicle = v
                        } label: {
                            Image(systemName: "pencil.circle")
                                .font(.scaled(22))
                                .foregroundStyle(Palette.accent)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("action.edit"))
                    }
                    .contextMenu {
                        Button { editingVehicle = v } label: { Label("action.edit", systemImage: "pencil") }
                        Button {
                            store.has(.pdfExport) ? (saleVehicle = v)
                                                  : (gatedFeature = .pdfExport)
                        } label: {
                            Label("sale.context", systemImage: "doc.text.magnifyingglass")
                        }
                        Divider()
                        Button(role: .destructive) { pendingDelete = v } label: {
                            Label("action.delete", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDelete = v
                        } label: { Label("action.delete", systemImage: "trash") }
                        Button {
                            editingVehicle = v
                        } label: {
                            Label("action.edit", systemImage: "pencil")
                        }
                        .tint(Palette.accent)
                    }
                    .cardRow()
                }
                Button { showNew = true } label: {
                    Label("sw.add", systemImage: "plus.circle.fill").foregroundStyle(Palette.accent)
                }
                .cardRow()
            }
            .listStyle(.plain).scrollContentBackground(.hidden).background(Palette.paper)
            .navigationTitle("sw.title")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(item: $editingVehicle) { VehicleForm(editing: $0) }
        .sheet(item: $saleVehicle)    { SalePackageView(vehicle: $0) }
        .sheet(item: $gatedFeature)   { UpgradeNudgeView(feature: $0) }
        .sheet(isPresented: $showNew) { VehicleForm(editing: nil) }
        .confirmationDialog(
            "veh.delete.confirm",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { v in
            Button("veh.delete.action", role: .destructive) {
                NotificationManager.shared.cancelAll(for: v.reminders)
                ctx.delete(v); try? ctx.save(); pendingDelete = nil
            }
            Button("cancel", role: .cancel) { pendingDelete = nil }
        } message: { v in
            Text(verbatim: String(format: NSLocalizedString("veh.delete.msg", comment: ""), v.name))
        }
    }
}

// =====================================================================
// MARK: - Szerviz részletes nézet (hívás + térkép)
// =====================================================================

struct ServiceDetailView: View {
    let record: ServiceRecord
    let onEdit: () -> Void

    @Environment(UnitPreferences.self) private var units
    @Environment(\.dismiss) private var dismiss

    private var hasWorkshopContact: Bool {
        !record.shopPhone.isEmpty || !record.shopAddress.isEmpty
    }
    private var hasShopName: Bool {
        !record.shop.isEmpty && record.shop != "—"
    }
    private var hasParts: Bool {
        !record.parts.isEmpty && record.parts != "—"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {

                        // ── Fejléc: cím + dátum + km + ár ───────────────
                        VStack(alignment: .leading, spacing: 8) {
                            Text(verbatim: record.title)
                                .font(.system(.title2).weight(.bold))
                                .foregroundStyle(Palette.ink)

                            HStack(spacing: 16) {
                                Label {
                                    Text(verbatim: DateFmt.longDate.string(from: record.date))
                                        .foregroundStyle(Palette.sub)
                                } icon: {
                                    Image(systemName: "calendar")
                                        .foregroundStyle(Palette.accent)
                                }
                                Label {
                                    Text(verbatim: Fmt.distance(record.km, units))
                                        .foregroundStyle(Palette.sub)
                                } icon: {
                                    Image(systemName: "gauge.with.needle")
                                        .foregroundStyle(Palette.accent)
                                }
                            }
                            .font(.subheadline)

                            // Költség kiemelve
                            HStack {
                                Text("svc.cost").foregroundStyle(Palette.sub)
                                Spacer()
                                Text(verbatim: Fmt.currency(record.cost, units))
                                    .font(.num(24, .bold)).foregroundStyle(Palette.accent)
                            }
                            .padding(14).card(Palette.accentSoft)
                        }

                        // ── Alkatrészek / részletek ───────────────────────
                        if hasParts {
                            detailSection(icon: "gearshape.fill", title: "svc.parts") {
                                Text(verbatim: record.parts)
                                    .font(.subheadline).foregroundStyle(Palette.ink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(14)
                                    .background(Palette.surface,
                                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }

                        // ── Műhely kártya ─────────────────────────────────
                        if hasShopName || hasWorkshopContact {
                            detailSection(icon: "building.2.fill", title: "svc.shop") {
                                VStack(alignment: .leading, spacing: 0) {

                                    // Műhely neve
                                    if hasShopName {
                                        HStack {
                                            Text(verbatim: record.shop)
                                                .fontWeight(.semibold).foregroundStyle(Palette.ink)
                                            Spacer()
                                        }
                                        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
                                    }

                                    // Telefonszám
                                    if !record.shopPhone.isEmpty {
                                        Divider().padding(.leading, 16)
                                        Button(action: { callPhone(record.shopPhone) }) {
                                            HStack(spacing: 12) {
                                                Image(systemName: "phone.fill")
                                                    .font(.scaled(14))
                                                    .foregroundStyle(Palette.accent)
                                                    .frame(width: 20)
                                                Text(verbatim: record.shopPhone)
                                                    .foregroundStyle(Palette.ink)
                                                Spacer()
                                                Text("svc.call")
                                                    .font(.caption).fontWeight(.semibold)
                                                    .foregroundStyle(Palette.surface)
                                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                                    .background(Palette.action, in: Capsule())
                                            }
                                            .padding(.horizontal, 16).padding(.vertical, 12)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(PressableStyle())
                                    }

                                    // Cím + térkép
                                    if !record.shopAddress.isEmpty {
                                        Divider().padding(.leading, 16)
                                        Button(action: {
                                            openMaps(address: record.shopAddress, name: record.shop)
                                        }) {
                                            HStack(spacing: 12) {
                                                Image(systemName: "mappin.and.ellipse")
                                                    .font(.scaled(14))
                                                    .foregroundStyle(Palette.peak)
                                                    .frame(width: 20)
                                                Text(verbatim: record.shopAddress)
                                                    .foregroundStyle(Palette.ink)
                                                    .multilineTextAlignment(.leading)
                                                Spacer()
                                                Text("svc.map")
                                                    .font(.caption).fontWeight(.semibold)
                                                    .foregroundStyle(Palette.surface)
                                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                                    .background(Palette.peak, in: Capsule())
                                            }
                                            .padding(.horizontal, 16).padding(.vertical, 12)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(PressableStyle())
                                    }
                                }
                                .background(Palette.surface,
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(Palette.line, lineWidth: 1))
                            }
                        }

                        // ── Szerkesztés gomb ───────────────────────────────
                        Button {
                            dismiss()
                            // Rövid delay: a dismiss animáció befejezése után nyitja a ServiceForm-ot
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onEdit() }
                        } label: {
                            Label("action.edit", systemImage: "pencil")
                                .font(.headline)
                                .foregroundStyle(Palette.ink)
                                .frame(maxWidth: .infinity).padding(.vertical, 17)
                                .background(Palette.line,
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(PressableStyle())
                    }
                    .padding(20)
                }
            }
            .navigationTitle("svc.detail.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { DismissButton() }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // ── Szekció wrapper ───────────────────────────────────────────────
    @ViewBuilder
    private func detailSection<Content: View>(icon: String = "",
                                              title: LocalizedStringKey,
                                              @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if !icon.isEmpty {
                    Image(systemName: icon)
                        .font(.scaled(12, .semibold))
                        .foregroundStyle(Palette.accent)
                }
                Text(title)
                    .font(.caption).fontWeight(.semibold)
                    .foregroundStyle(Palette.sub)
                    .textCase(.uppercase)
                    .tracking(0.5)
            }
            content()
        }
    }

    // ── Térkép megnyitása ─────────────────────────────────────────────
    private func openMaps(address: String, name: String) {
        // Kombinált lekérdezés: "Műhely neve, Cím" – a Maps pontosabban talál
        let query = [name, address]
            .filter { !$0.isEmpty && $0 != "—" }
            .joined(separator: ", ")
        guard let encoded = query.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed) else { return }

        // Apple Maps URL scheme
        if let url = URL(string: "maps://?q=\(encoded)") {
            UIApplication.shared.open(url)
        }
    }

    // ── Hívás kezdeményezése ──────────────────────────────────────────
    private func callPhone(_ phone: String) {
        // Csak a számokat és a + jelet tartjuk meg
        let cleaned = phone.filter { $0.isNumber || $0 == "+" }
        if let url = URL(string: "tel:\(cleaned)") {
            UIApplication.shared.open(url)
        }
    }
}
