import SwiftUI
import SwiftData

// =====================================================================
// MARK: - Kiadásnapló főnézet
// =====================================================================

struct ExpenseLogView: View {
    let vehicle: Vehicle

    @Environment(\.modelContext) private var ctx
    @Environment(UnitPreferences.self) private var units
    @Query(sort: \Expense.date, order: .reverse) private var allExpenses: [Expense]

    @State private var showNew    = false
    @State private var editing: Expense? = nil
    @State private var showExport = false
    @State private var filterCat: ExpenseCategory? = nil

    private var expenses: [Expense] {
        allExpenses.filter { $0.vehicle?.id == vehicle.id }
    }
    private var filtered: [Expense] {
        guard let cat = filterCat else { return expenses }
        return expenses.filter { $0.category == cat }
    }

    // ── Összesítők ──────────────────────────────────────────────────
    private var totalAll:   Double { expenses.reduce(0) { $0 + $1.amount } }
    private var thisYear:   Double {
        let y = Calendar.current.component(.year, from: Date())
        return expenses.filter {
            Calendar.current.component(.year, from: $0.date) == y
        }.reduce(0) { $0 + $1.amount }
    }
    private var thisMonth:  Double {
        let cal = Calendar.current
        let now = cal.dateComponents([.year, .month], from: Date())
        return expenses.filter {
            let c = cal.dateComponents([.year, .month], from: $0.date)
            return c.year == now.year && c.month == now.month
        }.reduce(0) { $0 + $1.amount }
    }
    /// Legtöbbet költött kategória idén
    private var topCategory: ExpenseCategory? {
        let byCat = Dictionary(grouping: expenses.filter {
            Calendar.current.component(.year, from: $0.date) ==
            Calendar.current.component(.year, from: Date())
        }, by: \.category)
        return byCat.max { a, b in
            a.value.reduce(0) { $0 + $1.amount } < b.value.reduce(0) { $0 + $1.amount }
        }?.key
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                if expenses.isEmpty {
                    emptyState
                } else {
                    List {
                        // Összesítő kártyák
                        Section {
                            summarySection
                                .listRowBackground(Color.clear)
                                .listRowInsets(.init())
                                .listRowSeparator(.hidden)
                        }

                        // Kategória szűrő
                        Section {
                            categoryFilter
                                .listRowBackground(Color.clear)
                                .listRowInsets(.init())
                                .listRowSeparator(.hidden)
                        }

                        // Kiadások
                        if filtered.isEmpty {
                            Text("exp.filter.empty")
                                .font(.subheadline).foregroundStyle(Palette.sub)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 24)
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        } else {
                            ForEach(filtered) { exp in
                                expenseRow(exp)
                                    .contentShape(Rectangle())
                                    .onTapGesture { editing = exp }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            withAnimation { ctx.delete(exp); try? ctx.save() }
                                        } label: { Label("action.delete", systemImage: "trash") }
                                        Button { editing = exp } label: {
                                            Label("action.edit", systemImage: "pencil")
                                        }.tint(Palette.accent)
                                    }
                                    .cardRow()
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Palette.paper)
                }
            }
            .navigationTitle("exp.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 4) {
                        if !expenses.isEmpty {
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
        .sheet(isPresented: $showNew)   { ExpenseForm(editing: nil,  vehicle: vehicle) }
        .sheet(item: $editing)          { ExpenseForm(editing: $0,   vehicle: vehicle) }
        .sheet(isPresented: $showExport){ ExpensePDFExportView(vehicle: vehicle, expenses: expenses) }
    }

    // ── Összesítő szekció ───────────────────────────────────────────
    private var summarySection: some View {
        VStack(spacing: 10) {
            // Fő kártya
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("exp.sum.year")
                        .font(.caption).fontWeight(.semibold)
                        .foregroundStyle(Palette.sub).textCase(.uppercase).tracking(0.3)
                    Text(verbatim: Fmt.currency(thisYear, units))
                        .font(.num(26, .heavy)).foregroundStyle(Palette.accent)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("exp.sum.month")
                        .font(.caption).fontWeight(.semibold)
                        .foregroundStyle(Palette.sub).textCase(.uppercase).tracking(0.3)
                    Text(verbatim: Fmt.currency(thisMonth, units))
                        .font(.num(18, .bold)).foregroundStyle(Palette.peak)
                }
            }
            .padding(14).card(Palette.surface)

            // Kategória bontás (top 4)
            let catTotals = topCategoryTotals()
            if !catTotals.isEmpty {
                VStack(spacing: 6) {
                    ForEach(catTotals.prefix(4), id: \.0) { cat, amt in
                        HStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(cat.soft).frame(width: 28, height: 28)
                                Image(systemName: cat.systemImage)
                                    .font(.scaled(12, .semibold))
                                    .foregroundStyle(cat.color)
                            }
                            Text(verbatim: cat.label)
                                .font(.subheadline).foregroundStyle(Palette.ink)
                            Spacer()
                            // Progressbar
                            if thisYear > 0 {
                                GeometryReader { g in
                                    ZStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 3).fill(Palette.line)
                                            .frame(height: 4)
                                        RoundedRectangle(cornerRadius: 3).fill(cat.color)
                                            .frame(width: g.size.width * (amt / thisYear), height: 4)
                                    }
                                }
                                .frame(width: 60, height: 4)
                            }
                            Text(verbatim: Fmt.currency(amt, units))
                                .font(.subheadline).fontWeight(.semibold)
                                .foregroundStyle(Palette.ink).frame(width: 70, alignment: .trailing)
                        }
                    }
                }
                .padding(14).card()
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func topCategoryTotals() -> [(ExpenseCategory, Double)] {
        let byCat = Dictionary(grouping: expenses.filter {
            Calendar.current.component(.year, from: $0.date) ==
            Calendar.current.component(.year, from: Date())
        }, by: \.category)
        return byCat.map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.1 > $1.1 }
    }

    // ── Kategória szűrő chipek ──────────────────────────────────────
    private var categoryFilter: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                // "Összes" chip
                filterChip(label: NSLocalizedString("exp.filter.all", comment: ""),
                           icon: "tray.2.fill",
                           color: Palette.accent,
                           active: filterCat == nil) {
                    withAnimation { filterCat = nil }
                }
                ForEach(ExpenseCategory.allCases) { cat in
                    let count = expenses.filter { $0.category == cat }.count
                    if count > 0 {
                        filterChip(label: cat.label,
                                   icon: cat.systemImage,
                                   color: cat.color,
                                   active: filterCat == cat) {
                            withAnimation { filterCat = filterCat == cat ? nil : cat }
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }

    private func filterChip(label: String, icon: String, color: Color,
                            active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.scaled(11, .semibold))
                Text(verbatim: label).font(.caption).fontWeight(.semibold)
            }
            .foregroundStyle(active ? Palette.surface : Palette.ink)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(active ? color : Palette.paper, in: Capsule())
            .overlay(Capsule().strokeBorder(active ? Color.clear : Palette.line, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
    }

    // ── Kiadás sor ──────────────────────────────────────────────────
    private func expenseRow(_ exp: Expense) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(exp.category.soft).frame(width: 44, height: 44)
                Image(systemName: exp.category.systemImage)
                    .font(.scaled(17, .semibold))
                    .foregroundStyle(exp.category.color)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: exp.title).fontWeight(.semibold).foregroundStyle(Palette.ink)
                Text(verbatim: DateFmt.shortDate.string(from: exp.date))
                    .font(.caption).foregroundStyle(Palette.sub)
                if !exp.note.isEmpty && exp.note != "—" {
                    Text(verbatim: exp.note).font(.caption).foregroundStyle(Palette.sub)
                        .lineLimit(1)
                }
            }
            Spacer()
            Text(verbatim: Fmt.currency(exp.amount, units))
                .fontWeight(.semibold).foregroundStyle(Palette.ink)
        }
        .padding(.vertical, 6)
    }

    // ── Üres állapot ────────────────────────────────────────────────
    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "creditcard").font(.scaled(44)).foregroundStyle(Palette.line)
            Text("exp.empty.title").font(.headline).foregroundStyle(Palette.ink)
            Text("exp.empty.body").font(.subheadline).foregroundStyle(Palette.sub)
                .multilineTextAlignment(.center).padding(.horizontal, 40)
            Button { showNew = true } label: {
                Label("exp.add", systemImage: "plus")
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
// MARK: - Kiadás beviteli form
// =====================================================================

struct ExpenseForm: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Environment(UnitPreferences.self) private var units

    let editing: Expense?
    let vehicle: Vehicle

    @State private var category: ExpenseCategory = .other
    @State private var title = ""
    @State private var amountStr = ""
    @State private var date = Date()
    @State private var note = ""
    @State private var didSave = false

    private func n(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0
    }
    private var valid: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && n(amountStr) > 0
    }

    var body: some View {
        ZStack {
            Palette.surface.ignoresSafeArea()
            if didSave {
                SuccessOverlay(text: String(format: NSLocalizedString("exp.saved", comment: ""),
                                           Fmt.currency(n(amountStr), units)))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        SheetHeader(title: editing == nil ? "exp.new" : "exp.edit")
                            .padding(.bottom, 6)

                        // Kategória választó (2×4 grid)
                        Text("exp.category")
                            .font(.caption).fontWeight(.medium)
                            .foregroundStyle(Palette.sub).padding(.leading, 2)

                        let cats = ExpenseCategory.allCases
                        let rows = stride(from: 0, to: cats.count, by: 4).map {
                            Array(cats[$0..<min($0 + 4, cats.count)])
                        }
                        VStack(spacing: 6) {
                            ForEach(rows, id: \.first?.id) { row in
                                HStack(spacing: 6) {
                                    ForEach(row) { cat in
                                        categoryButton(cat)
                                    }
                                }
                            }
                        }

                        // Megnevezés (auto-fill kategóriából)
                        LabeledField(title: "exp.title",
                                     text: $title,
                                     placeholder: category.label)

                        // Összeg + dátum
                        HStack(spacing: 12) {
                            LabeledField(title: "exp.amount",
                                         text: $amountStr,
                                         placeholder: "45.00",
                                         keyboard: .decimalPad,
                                         suffix: units.currencySymbol,
                                         bigNumber: true)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("fuel.date")
                                    .font(.caption).fontWeight(.medium)
                                    .foregroundStyle(Palette.sub).padding(.leading, 2)
                                DatePicker("", selection: $date, displayedComponents: .date)
                                    .datePickerStyle(.compact).tint(Palette.accent)
                                    .labelsHidden()
                                    .padding(14)
                                    .background(Palette.paper,
                                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }

                        LabeledField(title: "rem.note", text: $note, placeholder: "")

                        SaveButton(title: editing == nil ? "exp.save" : "exp.update",
                                   valid: valid, action: save).padding(.top, 4)
                    }
                    .padding(20)
                }
            }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: didSave)
        .onAppear(perform: prefill)
        .onChange(of: category) { _, newCat in
            // Ha a cím még üres vagy az előző kategória neve volt, frissítjük
            if title.isEmpty || ExpenseCategory.allCases.map(\.label).contains(title) {
                title = newCat.label
            }
        }
    }

    private func categoryButton(_ cat: ExpenseCategory) -> some View {
        let active = cat == category
        return Button {
            withAnimation(.spring(response: 0.3)) { category = cat }
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(active ? cat.color : cat.soft)
                        .frame(width: 36, height: 36)
                    Image(systemName: cat.systemImage)
                        .font(.scaled(15, .semibold))
                        .foregroundStyle(active ? .white : cat.color)
                }
                Text(verbatim: cat.label)
                    .font(.scaled(8)).fontWeight(active ? .bold : .medium)
                    .foregroundStyle(active ? Palette.ink : Palette.sub)
                    .multilineTextAlignment(.center).lineLimit(2)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressableStyle())
    }

    private func prefill() {
        if let e = editing {
            category  = e.category
            title     = e.title
            amountStr = String(format: "%.2f", e.amount)
            date      = e.date
            note      = e.note
        } else {
            title = category.label
        }
    }

    private func save() {
        guard valid else { return }
        if let e = editing {
            e.category = category; e.title = title
            e.amount = n(amountStr); e.date = date
            e.note = note.isEmpty ? "—" : note
        } else {
            let e = Expense(date: date, category: category,
                            title: title, amount: n(amountStr),
                            note: note.isEmpty ? "—" : note)
            ctx.insert(e); e.vehicle = vehicle
        }
        try? ctx.save()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { didSave = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { dismiss() }
    }
}

// =====================================================================
// MARK: - Kiadás PDF export
// =====================================================================

struct ExpensePDFExportView: View {
    let vehicle: Vehicle
    let expenses: [Expense]

    @Environment(UnitPreferences.self) private var units
    @Environment(\.dismiss) private var dismiss

    @State private var period: ExportPeriod = .yearly
    @State private var customStart = Calendar.current.date(
        byAdding: .year, value: -1, to: Date()) ?? Date()
    @State private var customEnd   = Date()
    @State private var isGenerating = false
    @State private var pdfURL: URL? = nil
    @State private var errorMessage: String? = nil

    private var filtered: [Expense] {
        let (s, e) = period.dateRange(customStart: customStart, customEnd: customEnd)
        return expenses.filter { $0.date >= s && $0.date <= e }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {

                        // Időszak választó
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

                        // Előnézet
                        HStack(spacing: 10) {
                            Image(systemName: "creditcard.fill").foregroundStyle(Palette.accent)
                            Text(verbatim: String(format: NSLocalizedString("exp.export.count", comment: ""),
                                                  filtered.count))
                                .font(.subheadline).foregroundStyle(Palette.ink)
                            Spacer()
                            Text(verbatim: Fmt.currency(filtered.reduce(0) { $0 + $1.amount }, units))
                                .font(.num(16, .bold)).foregroundStyle(Palette.accent)
                        }
                        .padding(14).card(Palette.accentSoft)

                        if let err = errorMessage {
                            Text(verbatim: err).font(.caption).foregroundStyle(Palette.danger)
                                .padding(14).card(Palette.dangerSoft)
                        }

                        if let url = pdfURL {
                            ShareLink(item: url,
                                      preview: SharePreview(url.lastPathComponent,
                                                            icon: Image(systemName: "doc.fill"))) {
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
                            .disabled(isGenerating || filtered.isEmpty)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("exp.export.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { DismissButton() } }
            .animation(.spring(response: 0.35), value: period)
        }
        .presentationDetents([.large])
    }

    private func generate() {
        isGenerating = true; errorMessage = nil
        let exps = filtered; let v = vehicle; let u = units
        let periodLabel = period.headerLabel(customStart: customStart, customEnd: customEnd)
        Task {
            let html = expenseHTML(expenses: exps, vehicle: v,
                                   periodLabel: periodLabel, units: u)
            let renderer = PDFRenderer()
            guard let data = await renderer.render(html: html) else {
                await MainActor.run { errorMessage = NSLocalizedString("export.error", comment: "")
                                     isGenerating = false }
                return
            }
            let fname = "\(v.name)-Expenses-\(periodLabel).pdf"
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fname)
            try? data.write(to: url)
            await MainActor.run { pdfURL = url; isGenerating = false }
        }
    }

    private func expenseHTML(expenses: [Expense], vehicle: Vehicle,
                             periodLabel: String, units: UnitPreferences) -> String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
             .replacingOccurrences(of: "<", with: "&lt;")
             .replacingOccurrences(of: ">", with: "&gt;")
        }

        // Kategória bontás
        let byCat = Dictionary(grouping: expenses, by: \.category)
        let catSummary = byCat.map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.1 > $1.1 }
        var catRows = ""
        for (cat, amt) in catSummary {
            catRows += "<tr><td>\(esc(cat.label))</td><td class='r'>\(esc(Fmt.currency(amt, units)))</td></tr>"
        }

        var expRows = ""
        for e in expenses {
            expRows += """
            <tr>
              <td>\(esc(DateFmt.shortDate.string(from: e.date)))</td>
              <td>\(esc(e.category.label))</td>
              <td style="font-weight:600">\(esc(e.title))</td>
              <td class="sub">\(esc(e.note == "—" ? "" : e.note))</td>
              <td class="r">\(esc(Fmt.currency(e.amount, units)))</td>
            </tr>
            """
        }

        let total = expenses.reduce(0) { $0 + $1.amount }
        let gen = String(format: NSLocalizedString("export.pdf.generated", comment: ""),
                         DateFmt.longDate.string(from: Date()))

        return """
        <!DOCTYPE html><html><head><meta charset="UTF-8"><style>
        *{box-sizing:border-box;margin:0;padding:0;}
        @page{size:A4;margin:14mm 15mm 12mm 15mm;}
        body{font-family:-apple-system,'Helvetica Neue',Arial,sans-serif;font-size:10px;color:#1B1A16;}
        .hdr{display:flex;justify-content:space-between;padding-bottom:14px;
             border-bottom:2.5px solid #1A2026;margin-bottom:18px;}
        .hdr-app{font-size:10px;font-weight:700;color:#1A2026;letter-spacing:1.2px;
                 text-transform:uppercase;margin-bottom:5px;}
        .hdr-name{font-size:20px;font-weight:800;margin-bottom:2px;}
        .hdr-sub{font-size:10px;color:#5C6670;}
        .hdr-r{text-align:right;}
        .hdr-period{font-size:12px;font-weight:700;margin-bottom:3px;}
        .cols{display:flex;gap:16px;margin-bottom:18px;}
        .sum{flex:0 0 180px;}
        .sum table{width:100%;}
        .sum th{background:#1B1A16;color:white;padding:5px 8px;font-size:8.5px;text-align:left;}
        .sum td{padding:4px 8px;border-bottom:1px solid #E3E6E9;font-size:9px;}
        .sum td.r{text-align:right;font-weight:600;}
        .sum tfoot td{background:#F4F5F2;font-weight:700;padding:5px 8px;font-size:9px;}
        .main{flex:1;}
        table{width:100%;border-collapse:collapse;}
        thead tr{background:#1B1A16;}
        thead th{color:white;padding:6px 8px;text-align:left;font-weight:700;font-size:8.5px;}
        thead th.r{text-align:right;}
        tbody tr:nth-child(even) td{background:#F9F8F4;}
        tbody td{padding:5px 8px;border-bottom:1px solid #E3E6E9;font-size:9px;}
        tbody td.r{text-align:right;font-weight:600;}
        tbody td.sub{font-size:8px;color:#5C6670;}
        tfoot td{background:#F4F5F2;font-weight:700;padding:5px 8px;font-size:9px;}
        .footer{margin-top:20px;padding-top:8px;border-top:1px solid #E3E6E9;
                display:flex;justify-content:space-between;font-size:8.5px;color:#5C6670;}
        </style></head><body>

        <div class="hdr">
          <div>
            <div class="hdr-app">FullyFilled · \(esc(NSLocalizedString("exp.title", comment: "")))</div>
            <div class="hdr-name">\(esc(vehicle.name))</div>
            <div class="hdr-sub">\(esc(vehicle.subtitle)) · \(esc(vehicle.plate))</div>
          </div>
          <div class="hdr-r">
            <div class="hdr-period">\(esc(periodLabel))</div>
          </div>
        </div>

        <div class="cols">
          <div class="sum">
            <table>
              <thead><tr><th>\(esc(NSLocalizedString("exp.category", comment: "")))</th><th class="r">\(esc(NSLocalizedString("exp.amount", comment: "")))</th></tr></thead>
              <tbody>\(catRows)</tbody>
              <tfoot><tr><td>\(esc(NSLocalizedString("export.total", comment: "")))</td>
                <td class="r">\(esc(Fmt.currency(total, units)))</td></tr></tfoot>
            </table>
          </div>
          <div class="main">
            <table>
              <thead><tr>
                <th>\(esc(NSLocalizedString("fuel.date", comment: "")))</th>
                <th>\(esc(NSLocalizedString("exp.category", comment: "")))</th>
                <th>\(esc(NSLocalizedString("exp.title", comment: "")))</th>
                <th>\(esc(NSLocalizedString("rem.note", comment: "")))</th>
                <th class="r">\(esc(NSLocalizedString("exp.amount", comment: "")))</th>
              </tr></thead>
              <tbody>\(expRows)</tbody>
              <tfoot><tr><td colspan="4">\(esc(NSLocalizedString("export.total", comment: "")))</td>
                <td class="r">\(esc(Fmt.currency(total, units)))</td></tr></tfoot>
            </table>
          </div>
        </div>

        <div class="footer"><span>FullyFilled · iOS</span><span>\(esc(gen))</span></div>
        </body></html>
        """
    }
}
