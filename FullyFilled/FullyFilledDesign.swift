import SwiftUI
import UIKit

// =====================================================================
// MARK: - Daylight design-komponensek
// =====================================================================
// Skandináv műszer-nyugalom: tipográfia-vezérelt hero hajszál-skálával,
// vékony gyűrűk, tejüveg-dokk, csendes mentés-pillanat. Minden komponens
// tiszteli a Csökkentett mozgás beállítást.

// ─────────────────────────────────────────────────────────────────────
// MARK: Hero – óriás számjegy + hajszál-skála
// ─────────────────────────────────────────────────────────────────────
struct DaylightHero: View {
    /// Átlagfogyasztás l/100km-ben (a skála-jelölő pozíciójához).
    let consumptionL100: Double
    /// Megjelenítendő érték a beállított egységben (pl. "6,2 l/100 km").
    let consumptionText: String
    /// Hatótáv-szöveg (pl. "540 km"), ha van becslés.
    let rangeText: String?
    /// Nincs sürgős teendő → csendes állapot-jelvény.
    let statusOK: Bool

    private let lo = 3.0, hi = 12.0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("hero.consumption")
                    .font(.scaled(10.5, .semibold)).tracking(2)
                    .textCase(.uppercase)
                    .foregroundStyle(Palette.sub)
                Spacer()
                if statusOK { StatusPill() }
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                CountUpText(target: numericTarget,
                            decimals: decimals,
                            separator: separator,
                            font: .num(64))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: unitText)
                    .font(.scaled(13, .medium))
                    .foregroundStyle(Palette.sub)
            }
            .padding(.top, 10)

            if let range = rangeText {
                Text(String(format: NSLocalizedString("hero.range", comment: ""), range))
                    .font(.scaled(13, .medium))
                    .foregroundStyle(Palette.sub)
                    .padding(.top, 6)
            }

            HairlineScale(t: min(max((consumptionL100 - lo) / (hi - lo), 0), 1),
                          loLabel: "3", hiLabel: "12")
                .padding(.top, 22)
        }
        .padding(.horizontal, 2)
        .padding(.top, 18)
        .padding(.bottom, 6)
    }

    // A formázott szövegből bontjuk ki a számot, hogy a felszámolás
    // egység-helyesen (l/100km VAGY mpg) történjen.
    private var numberToken: String {
        consumptionText.split(separator: " ").first.map(String.init) ?? consumptionText
    }
    private var unitText: String {
        consumptionText.split(separator: " ").dropFirst().joined(separator: " ")
    }
    private var separator: String { numberToken.contains(",") ? "," : "." }
    private var decimals: Int {
        numberToken.split(separator: Character(separator)).count == 2
            ? numberToken.split(separator: Character(separator))[1].count : 1
    }
    private var numericTarget: Double {
        Double(numberToken.replacingOccurrences(of: ",", with: "."))
            ?? consumptionL100
    }
}

/// Csendes állapot-jelvény: fjord pont, egyetlen finom kör-hullámmal.
private struct StatusPill: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ripple = false
    var body: some View {
        HStack(spacing: 7) {
            Circle().fill(Palette.accent)
                .frame(width: 7, height: 7)
                .overlay(
                    Circle()
                        .stroke(Palette.accent, lineWidth: 1.5)
                        .scaleEffect(ripple ? 2.6 : 1)
                        .opacity(ripple ? 0 : 0.5)
                )
            Text("hero.status.ok")
                .font(.scaled(11.5, .semibold))
                .foregroundStyle(Palette.accent)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.9).delay(1.3)) { ripple = true }
        }
    }
}

// ─────────────────────────────────────────────────────────────────────
// MARK: Lágy felszámolás
// ─────────────────────────────────────────────────────────────────────
// A szám 0-ról a célértékre úszik (easeOut), tabuláris számjegyekkel,
// így a szélesség nem ugrál. Csökkentett mozgásnál azonnal a célérték.
struct CountUpText: View {
    let target: Double
    let decimals: Int
    let separator: String
    var font: Font = .num(64)
    var duration: Double = 1.15
    var delay: Double = 0.15

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start: Date?
    @State private var done = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 45.0,
                                paused: done || reduceMotion)) { tl in
            Text(verbatim: formatted(at: tl.date))
                .font(font)
        }
        .onAppear { if start == nil { start = Date() } }
        .accessibilityLabel(Text(verbatim: formatted(at: .distantFuture)))
    }

    private func formatted(at now: Date) -> String {
        let v: Double
        if reduceMotion || done {
            v = target
        } else if let s = start {
            let raw = (now.timeIntervalSince(s) - delay) / duration
            let c = min(1, max(0, raw))
            v = target * (1 - pow(1 - c, 3))
            if c >= 1 { DispatchQueue.main.async { done = true } }
        } else {
            v = 0
        }
        return String(format: "%.\(decimals)f", v)
            .replacingOccurrences(of: ".", with: separator)
    }
}

// ─────────────────────────────────────────────────────────────────────
// MARK: Hajszál-skála
// ─────────────────────────────────────────────────────────────────────
// 1,5 pontos sín, fjord kitöltés, fehér jelölő fjord kerettel —
// a jelölő betöltéskor a helyére siklik.
struct HairlineScale: View {
    let t: Double                 // 0…1
    var loLabel: String = "3"
    var hiLabel: String = "12"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false

    var body: some View {
        VStack(spacing: 9) {
            GeometryReader { geo in
                let w = geo.size.width
                let x = w * (appear ? t : 0)
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.line).frame(height: 1.5)
                    Capsule().fill(Palette.accent)
                        .frame(width: max(0, x), height: 1.5)
                    ForEach(0...18, id: \.self) { i in
                        Rectangle()
                            .fill(i % 6 == 0 ? Palette.sub.opacity(0.55)
                                             : Palette.line)
                            .frame(width: 1, height: i % 6 == 0 ? 5 : 4)
                            .offset(x: w * Double(i) / 18.0 - 0.5, y: 6)
                    }
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().strokeBorder(Palette.accent,
                                                       lineWidth: 2))
                        .frame(width: 11, height: 11)
                        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                        .offset(x: x - 5.5)
                }
            }
            .frame(height: 15)
            HStack {
                Text(verbatim: loLabel)
                Spacer()
                Text(verbatim: hiLabel)
            }
            .font(.num(10))
            .foregroundStyle(Palette.sub.opacity(0.8))
        }
        .onAppear {
            if reduceMotion { appear = true; return }
            withAnimation(.easeInOut(duration: 1.15).delay(0.25)) {
                appear = true
            }
        }
    }
}

// ─────────────────────────────────────────────────────────────────────
// MARK: Emlékeztető-gyűrű
// ─────────────────────────────────────────────────────────────────────
// Vékony (1,5 pt) haladás-gyűrű a kategória színében, középen az ikonnal.
// Dátum-alapú emlékeztetőnél (nincs km-haladás) csak a hajszál-keret látszik.
struct ReminderRing: View {
    let progress: Double?
    let color: Color
    let systemImage: String

    var body: some View {
        ZStack {
            Circle().strokeBorder(Palette.line, lineWidth: 1.5)
            if let p = progress {
                Circle()
                    .trim(from: 0, to: min(max(p, 0.02), 1))
                    .stroke(color, style: StrokeStyle(lineWidth: 1.5,
                                                      lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(0.75)
            }
            Image(systemName: systemImage)
                .font(.scaled(14, .medium))
                .foregroundStyle(color)
        }
        .frame(width: 40, height: 40)
    }
}

// ─────────────────────────────────────────────────────────────────────
// MARK: Tejüveg-dokk
// ─────────────────────────────────────────────────────────────────────
// Világos, elmosott tabsáv; az aktív fül mögött felhő-pasztilla rugózik
// (matchedGeometryEffect), váltáskor szelekciós haptika.
struct GlassDock: View {
    @Binding var selection: Int
    @Namespace private var ns

    private let items: [(label: LocalizedStringKey, icon: String)] = [
        ("tab.overview",  "house"),
        ("tab.reminders", "bell"),
        ("tab.service",   "wrench.adjustable"),
        ("tab.stats",     "chart.bar")
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items.indices, id: \.self) { i in
                let on = selection == i
                Button {
                    guard !on else { return }
                    UISelectionFeedbackGenerator().selectionChanged()
                    withAnimation(.spring(response: 0.45,
                                          dampingFraction: 0.8)) {
                        selection = i
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: on ? items[i].icon + ".fill"
                                             : items[i].icon)
                            .font(.scaled(18, .medium))
                        Text(items[i].label)
                            .font(.scaled(9, .semibold))
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(on ? Palette.ink
                                        : Palette.sub.opacity(0.85))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 16,
                                             style: .continuous)
                                .fill(Color(hex: "ECEBE7"))   // felhő
                                .matchedGeometryEffect(id: "dockSel",
                                                       in: ns)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial,
                    in: RoundedRectangle(cornerRadius: 24,
                                         style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Palette.ink.opacity(0.08), lineWidth: 1))
        .shadow(color: .black.opacity(0.16), radius: 14, y: 6)
    }
}

// ─────────────────────────────────────────────────────────────────────
// MARK: Mentés-pillanat (Peak–End)
// ─────────────────────────────────────────────────────────────────────
// Fjord-korong lágyan bepattan, a pipa fehérben megrajzolja magát,
// egyetlen visszafogott gyűrű fut szét. Minden űrlap közös pillanata.
struct VoltSaveBurst: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ring = false
    @State private var pop = false
    @State private var draw = false

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Palette.accent, lineWidth: 2.5)
                    .frame(width: 84, height: 84)
                    .scaleEffect(ring ? 1.9 : 1)
                    .opacity(ring ? 0 : 0.55)
                Circle()
                    .fill(Palette.accent)
                    .frame(width: 84, height: 84)
                    .scaleEffect(pop ? 1 : 0.6)
                    .shadow(color: Palette.accent.opacity(0.35),
                            radius: 14, y: 6)
                CheckShape()
                    .trim(from: 0, to: draw ? 1 : 0)
                    .stroke(Palette.onAction,
                            style: StrokeStyle(lineWidth: 5,
                                               lineCap: .round,
                                               lineJoin: .round))
                    .frame(width: 32, height: 24)
            }
            Text("saved")
                .font(.scaled(18, .semibold))
                .foregroundStyle(Palette.ink)
                .padding(.top, 14)
                .opacity(pop ? 1 : 0)
            Text(verbatim: text)
                .font(.subheadline).foregroundStyle(Palette.sub)
                .opacity(pop ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if reduceMotion { pop = true; draw = true; ring = true; return }
            withAnimation(.spring(response: 0.45,
                                  dampingFraction: 0.78)) { pop = true }
            withAnimation(.easeOut(duration: 0.3).delay(0.14)) { draw = true }
            withAnimation(.easeOut(duration: 0.7).delay(0.1)) { ring = true }
        }
    }
}

/// Pipa-útvonal a trim-rajzoláshoz.
struct CheckShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.12))
        p.addLine(to: CGPoint(x: r.width * 0.36, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

// ─────────────────────────────────────────────────────────────────────
// MARK: Sor-jelzés (mentés után)
// ─────────────────────────────────────────────────────────────────────
// Az újonnan beszúrt napló-sor halvány fjorddal jelez, majd elhalványul.
struct SaveFlash: ViewModifier {
    let active: Bool
    let onDone: () -> Void
    @State private var faded = false

    func body(content: Content) -> some View {
        content.overlay {
            if active {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Palette.accentSoft.opacity(faded ? 0 : 1))
                    .allowsHitTesting(false)
                    .onAppear {
                        withAnimation(.easeOut(duration: 1.6)) { faded = true }
                        Task {
                            try? await Task.sleep(for: .seconds(1.7))
                            onDone()
                        }
                    }
            }
        }
    }
}

extension View {
    func saveFlash(_ active: Bool, onDone: @escaping () -> Void) -> some View {
        modifier(SaveFlash(active: active, onDone: onDone))
    }
}
