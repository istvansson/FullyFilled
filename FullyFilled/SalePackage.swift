import SwiftUI

// =====================================================================
// MARK: - Adás-vételi csomag nézet
// =====================================================================

struct SalePackageView: View {
    let vehicle: Vehicle

    @Environment(UnitPreferences.self) private var units
    @Environment(\.dismiss) private var dismiss

    // Opcionális eladói adatok
    @State private var sellerName  = ""
    @State private var sellerPhone = ""
    @State private var sellerEmail = ""

    @State private var isGenerating = false
    @State private var pdfURL: URL? = nil
    @State private var errorMessage: String? = nil

    // ── Statisztikák ────────────────────────────────────────────────
    private var totalFuelEntries: Int  { vehicle.fuelEntriesSorted.count }
    private var totalLiters: Double    { vehicle.fuelEntries.reduce(0) { $0 + $1.liters } }
    private var totalFuelCost: Double  { vehicle.fuelEntries.reduce(0) { $0 + $1.total } }
    private var totalSvcCost: Double   { vehicle.totalServiceCost }
    private var totalExpenses: Double  { vehicle.expenses.reduce(0) { $0 + $1.amount } }
    private var grandTotal: Double     { totalFuelCost + totalSvcCost + totalExpenses }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {

                        // ── Jármű összefoglaló ─────────────────────
                        vehicleSummaryCard

                        // ── Statisztika előnézet ───────────────────
                        statsPreviewCard

                        // ── Eladói adatok (opcionális) ─────────────
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "person.fill")
                                    .font(.scaled(13, .semibold))
                                    .foregroundStyle(Palette.accent)
                                Text("sale.seller.section")
                                    .font(.subheadline).fontWeight(.semibold)
                                    .foregroundStyle(Palette.ink)
                                Text("sale.optional")
                                    .font(.caption).foregroundStyle(Palette.sub)
                            }
                            VStack(spacing: 10) {
                                LabeledField(title: "sale.seller.name",
                                             text: $sellerName,
                                             placeholder: "")
                                HStack(spacing: 12) {
                                    LabeledField(title: "sale.seller.phone",
                                                 text: $sellerPhone,
                                                 placeholder: "+43 …",
                                                 keyboard: .phonePad)
                                    LabeledField(title: "sale.seller.email",
                                                 text: $sellerEmail,
                                                 placeholder: "neve@email.com",
                                                 keyboard: .emailAddress)
                                }
                            }
                        }

                        if let err = errorMessage {
                            Text(verbatim: err).font(.caption).foregroundStyle(Palette.danger)
                                .padding(14).card(Palette.dangerSoft)
                        }

                        // ── Gombok ────────────────────────────────
                        if let url = pdfURL {
                            ShareLink(item: url,
                                      preview: SharePreview(url.lastPathComponent,
                                                            icon: Image(systemName: "doc.fill"))) {
                                Label("sale.share", systemImage: "square.and.arrow.up")
                                    .font(.headline).foregroundStyle(Palette.surface)
                                    .frame(maxWidth: .infinity).padding(.vertical, 17)
                                    .background(Palette.action,
                                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(PressableStyle())

                            Button { withAnimation { pdfURL = nil } } label: {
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
                                        Label("sale.generate", systemImage: "doc.badge.arrow.up")
                                    }
                                }
                                .font(.headline).foregroundStyle(Palette.surface)
                                .frame(maxWidth: .infinity).padding(.vertical, 17)
                                .background(Palette.ink,
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(PressableStyle()).disabled(isGenerating)
                        }
                    }
                    .padding(20)
                    .animation(.spring(response: 0.3), value: pdfURL != nil)
                }
            }
            .navigationTitle("sale.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { DismissButton() } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // ── Jármű összefoglaló kártya ───────────────────────────────────
    private var vehicleSummaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Circle().fill(vehicle.color).frame(width: 20, height: 20)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: vehicle.name)
                        .font(.system(.title2).weight(.bold))
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: vehicle.subtitle)
                        .font(.subheadline).foregroundStyle(Palette.sub)
                }
            }
            Divider()
            HStack(spacing: 20) {
                summaryItem(icon: "number", label: "veh.plate", value: vehicle.plate)
                summaryItem(icon: "gauge.with.needle", label: "veh.km",
                            value: Fmt.distance(vehicle.currentKm, units))
                if let avg = vehicle.averageConsumption {
                    summaryItem(icon: "fuelpump", label: "dash.avg.consumption",
                                value: Fmt.consumption(avg, units))
                }
            }
        }
        .padding(16).card()
    }

    private func summaryItem(icon: String, label: LocalizedStringKey, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.scaled(10)).foregroundStyle(Palette.accent)
                Text(label).font(.scaled(9, .semibold))
                    .foregroundStyle(Palette.sub).textCase(.uppercase).tracking(0.3)
            }
            Text(verbatim: value).font(.subheadline).fontWeight(.semibold).foregroundStyle(Palette.ink)
        }
    }

    // ── Statisztika előnézet ────────────────────────────────────────
    private var statsPreviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.scaled(13, .semibold)).foregroundStyle(Palette.accent)
                Text("sale.preview.section")
                    .font(.subheadline).fontWeight(.semibold).foregroundStyle(Palette.ink)
            }
            VStack(spacing: 0) {
                previewRow("sale.preview.refuels",
                           value: "\(totalFuelEntries) × \(Fmt.volume(totalLiters, units))")
                Divider().padding(.leading, 16)
                previewRow("sale.preview.service",
                           value: "\(vehicle.serviceRecordsSorted.count) " +
                                  String(localized: "sale.preview.records"))
                Divider().padding(.leading, 16)
                previewRow("sale.preview.fuel.cost",
                           value: Fmt.currency(totalFuelCost, units))
                Divider().padding(.leading, 16)
                previewRow("sale.preview.svc.cost",
                           value: Fmt.currency(totalSvcCost, units))
                if totalExpenses > 0 {
                    Divider().padding(.leading, 16)
                    previewRow("sale.preview.expenses",
                               value: Fmt.currency(totalExpenses, units))
                }
                Divider()
                HStack {
                    Text("sale.preview.grand.total")
                        .font(.subheadline).fontWeight(.bold).foregroundStyle(Palette.ink)
                    Spacer()
                    Text(verbatim: Fmt.currency(grandTotal, units))
                        .font(.num(16, .bold)).foregroundStyle(Palette.accent)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Palette.accentSoft)
            }
            .card()
        }
    }

    private func previewRow(_ title: LocalizedStringKey, value: String) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(Palette.ink)
            Spacer()
            Text(verbatim: value).font(.subheadline).fontWeight(.semibold).foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    // ── PDF generálás ───────────────────────────────────────────────
    private func generate() {
        isGenerating = true; errorMessage = nil
        let v = vehicle; let u = units
        let seller = (name: sellerName, phone: sellerPhone, email: sellerEmail)
        Task {
            let html = SalePackageHTML.generate(vehicle: v, units: u, seller: seller)
            let renderer = PDFRenderer()
            guard let data = await renderer.render(html: html) else {
                await MainActor.run { errorMessage = String(localized: "export.error")
                                     isGenerating = false }
                return
            }
            let fname = "\(v.name)-SalePackage.pdf"
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(fname)
            try? data.write(to: url)
            await MainActor.run { pdfURL = url; isGenerating = false }
        }
    }
}

// =====================================================================
// MARK: - HTML generátor
// =====================================================================

struct SalePackageHTML {
    static func generate(vehicle: Vehicle, units: UnitPreferences,
                         seller: (name: String, phone: String, email: String)) -> String {

        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
             .replacingOccurrences(of: "<", with: "&lt;")
             .replacingOccurrences(of: ">", with: "&gt;")
        }

        let gen = String(format: String(localized: "export.pdf.generated"),
                         DateFmt.longDate.string(from: Date()))
        let svcRecords   = vehicle.serviceRecordsSorted
        let fuelEntries  = vehicle.fuelEntriesSorted
        let expenses     = vehicle.expenses.sorted { $0.date > $1.date }

        let totalFuelCost = fuelEntries.reduce(0) { $0 + $1.total }
        let totalLiters   = fuelEntries.reduce(0) { $0 + $1.liters }
        let totalSvcCost  = svcRecords.reduce(0) { $0 + $1.cost }
        let totalExpCost  = expenses.reduce(0) { $0 + $1.amount }
        let grandTotal    = totalFuelCost + totalSvcCost + totalExpCost

        // ── Szerviz sorok ──
        var svcRows = ""
        for s in svcRecords {
            svcRows += """
            <tr>
              <td>\(esc(DateFmt.shortDate.string(from: s.date)))</td>
              <td style="font-weight:600">\(esc(s.title))</td>
              <td class="sub">\(esc(s.km == 0 ? "—" : Fmt.distance(s.km, units)))</td>
              <td class="sub">\(esc(s.shop == "—" ? "" : s.shop))</td>
              <td class="sub">\(esc(s.parts == "—" ? "" : s.parts))</td>
              <td class="r">\(esc(Fmt.currency(s.cost, units)))</td>
            </tr>
            """
        }

        // ── Üzemanyag összesítő (utolsó 12 bejegyzés táblában) ──
        let recentFuel = Array(fuelEntries.prefix(12))
        var fuelRows = ""
        for e in recentFuel {
            fuelRows += """
            <tr>
              <td>\(esc(DateFmt.shortDate.string(from: e.date)))</td>
              <td class="sub">\(esc(e.station))</td>
              <td class="r">\(esc(Fmt.distance(e.km, units)))</td>
              <td class="r">\(esc(Fmt.volume(e.liters, units)))</td>
              <td class="r">\(e.consumption > 0 ? esc(Fmt.consumption(e.consumption, units)) : "—")</td>
              <td class="r">\(esc(Fmt.currency(e.total, units)))</td>
            </tr>
            """
        }

        // ── Eladói szekció ──
        let hasSeller = !seller.name.isEmpty || !seller.phone.isEmpty || !seller.email.isEmpty
        let sellerHTML: String
        if hasSeller {
            sellerHTML = """
            <div class="section-title">\(esc(String(localized: "sale.seller.section")))</div>
            <table>
              <tbody>
                \(!seller.name.isEmpty  ? "<tr><td style='width:120px;font-weight:600'>\(esc(String(localized: "sale.seller.name")))</td><td>\(esc(seller.name))</td></tr>" : "")
                \(!seller.phone.isEmpty ? "<tr><td style='width:120px;font-weight:600'>\(esc(String(localized: "sale.seller.phone")))</td><td>\(esc(seller.phone))</td></tr>" : "")
                \(!seller.email.isEmpty ? "<tr><td style='width:120px;font-weight:600'>\(esc(String(localized: "sale.seller.email")))</td><td>\(esc(seller.email))</td></tr>" : "")
              </tbody>
            </table>
            """
        } else { sellerHTML = "" }

        return """
        <!DOCTYPE html><html><head><meta charset="UTF-8"><style>
        *{box-sizing:border-box;margin:0;padding:0;}
        @page{size:A4;margin:14mm 15mm 12mm 15mm;}
        body{font-family:-apple-system,'Helvetica Neue',Arial,sans-serif;
             font-size:10px;color:#1B1A16;background:white;}

        /* Fejléc */
        .hdr{display:flex;justify-content:space-between;align-items:flex-start;
             padding-bottom:14px;border-bottom:3px solid #1A2026;margin-bottom:18px;}
        .hdr-badge{background:#1A2026;color:white;font-size:9px;font-weight:700;
                   letter-spacing:.8px;text-transform:uppercase;padding:3px 8px;
                   border-radius:4px;margin-bottom:6px;display:inline-block;}
        .hdr-name{font-size:22px;font-weight:800;margin-bottom:3px;}
        .hdr-sub{font-size:10px;color:#5C6670;}
        .hdr-r{text-align:right;}

        /* Összesítő kártyák */
        .summary{display:flex;gap:8px;margin-bottom:18px;}
        .sc{flex:1;background:#F4F5F2;border-radius:7px;padding:9px 12px;}
        .sc-label{font-size:8px;font-weight:700;color:#5C6670;text-transform:uppercase;
                  letter-spacing:.5px;margin-bottom:4px;}
        .sc-value{font-size:14px;font-weight:800;color:#1A2026;}
        .sc-peak{color:#E8843C;}
        .sc-ink{color:#1B1A16;}

        /* Grand total */
        .grand{display:flex;justify-content:space-between;align-items:center;
               background:#1B1A16;color:white;border-radius:8px;
               padding:10px 14px;margin-bottom:18px;}
        .grand-label{font-size:10px;font-weight:700;letter-spacing:.5px;text-transform:uppercase;}
        .grand-value{font-size:18px;font-weight:800;color:#FFFFFF;}

        /* Szekció cím */
        .section-title{font-size:9px;font-weight:700;color:#1B1A16;text-transform:uppercase;
                       letter-spacing:.6px;margin:16px 0 7px;border-left:3px solid #1A2026;
                       padding-left:7px;}

        /* Táblák */
        table{width:100%;border-collapse:collapse;}
        thead tr{background:#1B1A16;}
        thead th{color:white;padding:6px 8px;text-align:left;font-weight:700;font-size:8.5px;}
        thead th.r{text-align:right;}
        tbody tr:nth-child(even) td{background:#F9F8F4;}
        tbody td{padding:5px 8px;border-bottom:1px solid #E3E6E9;font-size:9px;vertical-align:middle;}
        tbody td.r{text-align:right;font-weight:600;}
        tbody td.sub{font-size:8px;color:#5C6670;}
        tfoot td{background:#F4F5F2;font-weight:700;padding:5px 8px;font-size:9px;}
        tfoot td.r{text-align:right;}

        /* Eladói szekció */
        .seller-box{background:#F4F5F2;border-radius:7px;padding:12px 14px;margin-top:16px;}

        /* Lábléc */
        .footer{margin-top:20px;padding-top:8px;border-top:1px solid #E3E6E9;
                display:flex;justify-content:space-between;font-size:8px;color:#5C6670;}
        </style></head><body>

        <div class="hdr">
          <div>
            <div class="hdr-badge">FullyFilled · \(esc(String(localized: "sale.title")))</div>
            <div class="hdr-name">\(esc(vehicle.name))</div>
            <div class="hdr-sub">\(esc(vehicle.subtitle)) · \(esc(vehicle.plate))</div>
          </div>
          <div class="hdr-r">
            <div style="font-size:11px;font-weight:700;margin-bottom:3px">
              \(esc(Fmt.distance(vehicle.currentKm, units)))</div>
            <div class="hdr-sub">\(esc(String(localized: "veh.km")))</div>
          </div>
        </div>

        <!-- Összesítő kártyák -->
        <div class="summary">
          <div class="sc">
            <div class="sc-label">\(esc(String(localized: "sale.sum.refuels")))</div>
            <div class="sc-value">\(fuelEntries.count) × \(esc(Fmt.volume(totalLiters, units)))</div>
          </div>
          <div class="sc">
            <div class="sc-label">\(esc(String(localized: "ss.title")))</div>
            <div class="sc-value sc-ink">\(svcRecords.count) \(esc(String(localized: "sale.preview.records")))</div>
          </div>
          \(vehicle.averageConsumption.map { avg in
            "<div class='sc'><div class='sc-label'>\(esc(String(localized: "dash.avg.consumption")))</div><div class='sc-value'>\(esc(Fmt.consumption(avg, units)))</div></div>"
          } ?? "")
          <div class="sc">
            <div class="sc-label">\(esc(String(localized: "sale.sum.fuel.cost")))</div>
            <div class="sc-value sc-peak">\(esc(Fmt.currency(totalFuelCost, units)))</div>
          </div>
        </div>

        <!-- Grand total -->
        <div class="grand">
          <span class="grand-label">\(esc(String(localized: "sale.preview.grand.total")))</span>
          <span class="grand-value">\(esc(Fmt.currency(grandTotal, units)))</span>
        </div>

        <!-- Szerviznapló -->
        <div class="section-title">\(esc(String(localized: "ss.title")))</div>
        \(svcRecords.isEmpty
            ? "<p style='color:#5C6670;font-size:9px;padding:6px 0'>\(esc(String(localized: "export.empty")))</p>"
            : """
              <table>
                <thead><tr>
                  <th>\(esc(String(localized: "fuel.date")))</th>
                  <th>\(esc(String(localized: "svc.desc")))</th>
                  <th>\(esc(String(localized: "fuel.odometer")))</th>
                  <th>\(esc(String(localized: "svc.shop")))</th>
                  <th>\(esc(String(localized: "svc.parts")))</th>
                  <th class="r">\(esc(String(localized: "svc.cost")))</th>
                </tr></thead>
                <tbody>\(svcRows)</tbody>
                <tfoot><tr>
                  <td colspan="5">\(esc(String(localized: "export.total")))</td>
                  <td class="r">\(esc(Fmt.currency(totalSvcCost, units)))</td>
                </tr></tfoot>
              </table>
              """)

        <!-- Üzemanyag összesítő (utolsó 12) -->
        <div class="section-title">\(esc(String(localized: "log.title"))) (\(esc(String(localized: "sale.last.12"))))</div>
        \(fuelEntries.isEmpty
            ? "<p style='color:#5C6670;font-size:9px;padding:6px 0'>\(esc(String(localized: "export.empty")))</p>"
            : """
              <table>
                <thead><tr>
                  <th>\(esc(String(localized: "fuel.date")))</th>
                  <th>\(esc(String(localized: "fuel.station")))</th>
                  <th class="r">\(esc(String(localized: "fuel.odometer")))</th>
                  <th class="r">\(esc(String(localized: "fuel.quantity")))</th>
                  <th class="r">\(esc(String(localized: "dash.consumption.current")))</th>
                  <th class="r">\(esc(String(localized: "fuel.total")))</th>
                </tr></thead>
                <tbody>\(fuelRows)</tbody>
                \(fuelEntries.count > 12
                  ? "<tfoot><tr><td colspan='5' style='font-size:8px;color:#5C6670'>\(esc(String(format: String(localized: "sale.more.entries"), fuelEntries.count - 12)))</td><td class='r'>\(esc(Fmt.currency(totalFuelCost, units)))</td></tr></tfoot>"
                  : "<tfoot><tr><td colspan='5'>\(esc(String(localized: "export.total")))</td><td class='r'>\(esc(Fmt.currency(totalFuelCost, units)))</td></tr></tfoot>")
              </table>
              """)

        <!-- Eladói adatok -->
        \(hasSeller ? "<div class='seller-box'>\(sellerHTML)</div>" : "")

        <div class="footer">
          <span>FullyFilled · iOS</span>
          <span>\(esc(gen))</span>
        </div>
        </body></html>
        """
    }
}
