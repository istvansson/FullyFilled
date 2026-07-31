import SwiftUI

// =====================================================================
// MARK: - Útköltség-kalkulátor
// =====================================================================

struct TripCalculatorView: View {
    let vehicle: Vehicle

    @Environment(UnitPreferences.self) private var units
    @Environment(\.dismiss) private var dismiss

    // ── Beviteli mezők ──────────────────────────────────────────────
    @State private var distanceStr = ""
    @State private var consumptionStr = ""   // l/100km-ben tárolva belülről
    @State private var fuelPriceStr = ""     // €/l belülről
    @State private var tollStr = ""
    @State private var parkingStr = ""
    @State private var otherStr = ""
    @State private var showExtras = false
    @State private var useAvgConsumption = true

    // ── Konverziós segédek ──────────────────────────────────────────
    private func n(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }

    // Beviteli értékek belső egységre konvertálva
    private var distanceKm: Double {
        units.distanceUnit.toKm(n(distanceStr))
    }
    private var consumptionL100: Double {
        // A beviteli mező már a ConversionUnit szerint értendő,
        // de belülről mindig l/100km-ben számolunk
        switch units.consumptionUnit {
        case .l100km: return n(consumptionStr)
        case .kmL:    return n(consumptionStr) > 0 ? 100.0 / n(consumptionStr) : 0
        case .mpgUS:  return n(consumptionStr) > 0 ? 235.215 / n(consumptionStr) : 0
        case .mpgUK:  return n(consumptionStr) > 0 ? 282.481 / n(consumptionStr) : 0
        }
    }
    private var fuelPriceEurPerLiter: Double {
        units.volumeUnit.pricePerLiter(fromPricePerUnit: n(fuelPriceStr))
    }

    // ── Eredmény ────────────────────────────────────────────────────
    private var fuelLiters: Double {
        guard distanceKm > 0, consumptionL100 > 0 else { return 0 }
        return distanceKm * consumptionL100 / 100
    }
    private var fuelCost: Double { fuelLiters * fuelPriceEurPerLiter }
    private var extrasCost: Double { n(tollStr) + n(parkingStr) + n(otherStr) }
    private var totalCost: Double { fuelCost + extrasCost }
    private var costPerKm: Double {
        guard distanceKm > 0 else { return 0 }
        return totalCost / distanceKm
    }
    private var hasResult: Bool { totalCost > 0 && distanceKm > 0 }

    // ── Prefill a jármű adataiból ───────────────────────────────────
    private var prefillConsumption: String {
        let val = useAvgConsumption
            ? (vehicle.averageConsumption ?? vehicle.lastConsumption)
            : vehicle.lastConsumption
        guard val > 0 else { return "" }
        return String(format: "%.1f",
                      units.consumptionUnit.fromL100(val))
    }
    private var prefillPrice: String {
        guard let last = vehicle.fuelEntriesSorted.first else { return "" }
        let unitPrice = units.volumeUnit.pricePerUnit(fromPricePerLiter: last.pricePerLiter)
        return String(format: "%.3f", unitPrice)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {

                        // ── Jármű fejléc ──────────────────────────
                        HStack(spacing: 10) {
                            Circle().fill(vehicle.color).frame(width: 12, height: 12)
                            Text(verbatim: vehicle.name)
                                .font(.subheadline).fontWeight(.semibold)
                                .foregroundStyle(Palette.ink)
                            Text(verbatim: "·")
                                .foregroundStyle(Palette.sub)
                            Text(verbatim: vehicle.subtitle)
                                .font(.subheadline).foregroundStyle(Palette.sub)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Palette.surface,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        // ── Útvonal távolság ──────────────────────
                        sectionHeader("trip.section.route", icon: "point.topleft.down.to.point.bottomright.curvepath.fill")

                        LabeledField(
                            title: "trip.distance",
                            text: $distanceStr,
                            placeholder: "300",
                            keyboard: .decimalPad,
                            suffix: units.distanceUnit.shortLabel,
                            bigNumber: true
                        )

                        // ── Fogyasztás + üzemanyagár ──────────────
                        sectionHeader("trip.section.fuel", icon: "fuelpump.fill")

                        // Fogyasztás forrása
                        Toggle(isOn: $useAvgConsumption) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("trip.use.avg").fontWeight(.medium).foregroundStyle(Palette.ink)
                                if vehicle.averageConsumption != nil {
                                    Text(verbatim: "\(String(format: "%.1f", units.consumptionUnit.fromL100(vehicle.averageConsumption ?? 0))) \(units.consumptionUnit.shortLabel)")
                                        .font(.caption).foregroundStyle(Palette.sub)
                                }
                            }
                        }
                        .tint(Palette.accent)
                        .onChange(of: useAvgConsumption) { _, _ in
                            consumptionStr = prefillConsumption
                        }

                        HStack(spacing: 12) {
                            LabeledField(
                                title: "trip.consumption",
                                text: $consumptionStr,
                                placeholder: "7.5",
                                keyboard: .decimalPad,
                                suffix: units.consumptionUnit.shortLabel,
                                bigNumber: true
                            )
                            LabeledField(
                                title: "trip.fuel.price",
                                text: $fuelPriceStr,
                                placeholder: "1.689",
                                keyboard: .decimalPad,
                                suffix: units.currencySymbol + "/" + units.volumeUnit.shortLabel,
                                bigNumber: true
                            )
                        }

                        // ── Egyéb költségek ───────────────────────
                        Button {
                            withAnimation(.spring(response: 0.35)) {
                                showExtras.toggle()
                            }
                        } label: {
                            HStack {
                                sectionHeader("trip.section.extras", icon: "plus.circle")
                                Spacer()
                                Image(systemName: showExtras ? "chevron.up" : "chevron.down")
                                    .font(.caption).foregroundStyle(Palette.sub)
                            }
                        }
                        .buttonStyle(.plain)

                        if showExtras {
                            VStack(spacing: 10) {
                                LabeledField(
                                    title: "trip.toll",
                                    text: $tollStr,
                                    placeholder: "0.00",
                                    keyboard: .decimalPad,
                                    suffix: units.currencySymbol
                                )
                                LabeledField(
                                    title: "trip.parking",
                                    text: $parkingStr,
                                    placeholder: "0.00",
                                    keyboard: .decimalPad,
                                    suffix: units.currencySymbol
                                )
                                LabeledField(
                                    title: "trip.other",
                                    text: $otherStr,
                                    placeholder: "0.00",
                                    keyboard: .decimalPad,
                                    suffix: units.currencySymbol
                                )
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }

                        // ── Eredmény ──────────────────────────────
                        if hasResult {
                            resultCard
                                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        } else {
                            // Placeholder üzenet
                            HStack(spacing: 12) {
                                Image(systemName: "arrow.right.circle")
                                    .font(.scaled(20)).foregroundStyle(Palette.line)
                                Text("trip.hint")
                                    .font(.subheadline).foregroundStyle(Palette.sub)
                            }
                            .frame(maxWidth: .infinity).padding(20)
                            .background(Palette.surface,
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }

                        // ── Reset gomb ────────────────────────────
                        if hasResult {
                            Button {
                                withAnimation {
                                    distanceStr = ""
                                    tollStr = ""; parkingStr = ""; otherStr = ""
                                }
                            } label: {
                                Label("trip.reset", systemImage: "arrow.counterclockwise")
                                    .font(.subheadline).foregroundStyle(Palette.sub)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                            }
                            .buttonStyle(PressableStyle())
                        }
                    }
                    .padding(20)
                    .animation(.spring(response: 0.4), value: hasResult)
                    .animation(.spring(response: 0.35), value: showExtras)
                }
            }
            .navigationTitle("trip.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { DismissButton() }
            }
            .onAppear {
                consumptionStr = prefillConsumption
                fuelPriceStr   = prefillPrice
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // ── Eredmény kártya ─────────────────────────────────────────────
    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Fejléc: távolság + végösszeg
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("trip.result.title")
                        .font(.caption).fontWeight(.semibold)
                        .foregroundStyle(Palette.sub)
                        .textCase(.uppercase).tracking(0.4)
                    Text(verbatim: Fmt.distance(Int(distanceKm), units))
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .foregroundStyle(Palette.ink)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("trip.result.total")
                        .font(.caption).fontWeight(.semibold)
                        .foregroundStyle(Palette.sub)
                        .textCase(.uppercase).tracking(0.4)
                    Text(verbatim: Fmt.currency(totalCost, units))
                        .font(.num(28, .heavy))
                        .foregroundStyle(Palette.accent)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
            }
            .padding(16)
            .background(Palette.accentSoft,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .path(in: .init(x: 0, y: 0, width: 1000, height: 1000)))

            // Bontás
            VStack(spacing: 0) {
                resultRow(
                    icon: "fuelpump.fill",
                    label: String(format: String(localized: "trip.result.fuel.detail"),
                                  Fmt.volume(fuelLiters, units),
                                  Fmt.unitPrice(fuelPriceEurPerLiter, units)),
                    value: Fmt.currency(fuelCost, units),
                    color: Palette.accent
                )

                if n(tollStr) > 0 {
                    Divider().padding(.leading, 44)
                    resultRow(icon: "road.lanes", label: String(localized: "trip.toll"),
                              value: Fmt.currency(n(tollStr), units), color: Palette.peak)
                }
                if n(parkingStr) > 0 {
                    Divider().padding(.leading, 44)
                    resultRow(icon: "parkingsign", label: String(localized: "trip.parking"),
                              value: Fmt.currency(n(parkingStr), units), color: Palette.peak)
                }
                if n(otherStr) > 0 {
                    Divider().padding(.leading, 44)
                    resultRow(icon: "ellipsis.circle", label: String(localized: "trip.other"),
                              value: Fmt.currency(n(otherStr), units), color: Palette.peak)
                }

                // Km-ár
                Divider()
                HStack {
                    Image(systemName: "gauge.with.needle")
                        .font(.scaled(13)).foregroundStyle(Palette.sub)
                        .frame(width: 28)
                    Text("trip.result.per.km")
                        .font(.subheadline).foregroundStyle(Palette.sub)
                    Spacer()
                    Text(verbatim: String(format: "%.2f %@/%@",
                                         costPerKm * units.distanceUnit.fromKm(1),
                                         units.currencySymbol,
                                         units.distanceUnit.shortLabel))
                        .font(.subheadline).fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
            }
            .background(Palette.surface)
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 16,
                    bottomTrailingRadius: 16,
                    topTrailingRadius: 0,
                    style: .continuous
                )
            )
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.line, lineWidth: 1)
        )
    }

    private func resultRow(icon: String, label: String,
                           value: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.scaled(13, .semibold))
                .foregroundStyle(color).frame(width: 28)
            Text(label)
                .font(.subheadline).foregroundStyle(Palette.ink)
            Spacer()
            Text(value)
                .font(.subheadline).fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }

    @ViewBuilder
    private func sectionHeader(_ title: LocalizedStringKey, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.scaled(12, .semibold))
                .foregroundStyle(Palette.accent)
            Text(title)
                .font(.subheadline).fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
        }
    }
}
