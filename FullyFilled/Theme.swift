import SwiftUI
import UIKit

// MARK: - Színpaletta (a webes mockup tokenjei)
enum Palette {
    // „Daylight" — skandináv műszer-nyugalom. Fény-első felület, egyetlen
    // csendes fjord-akcentus; a borostyán KIZÁRÓLAG figyelmet jelez.
    static let paper        = Color(hex: "F7F7F5")   // nappali fehér – háttér
    static let surface      = Color(hex: "FFFFFF")   // kártyák
    static let ink          = Color(hex: "1C2226")   // tus – fő szöveg, fő gomb
    static let sub          = Color(hex: "75808A")   // másodlagos szöveg
    static let line         = Color(hex: "E7E6E2")   // hairline
    static let accent       = Color(hex: "23445C")   // fjord – akció, link, adat
    static let accentBright = Color(hex: "23445C")   // chart/progress (= fjord)
    static let accentSoft   = Color(hex: "E4EBF0")   // fjord-tint – kiemelt háttér
    static let action       = Color(hex: "1C2226")   // tus – FAB, mentés-gomb
    static let onAction     = Color(hex: "FFFFFF")   // fehér tartalom tus/fjord felületen
    static let peak         = Color(hex: "C77F2E")   // svéd borostyán – FIGYELEM
    static let peakSoft     = Color(hex: "F6EBDB")
    static let danger       = Color(hex: "B5482F")   // tégla – esedékes / hiba
    static let dangerSoft   = Color(hex: "F6E2DC")
    static let alert        = Color(hex: "5C6D7C")   // visszafogott kékes-szürke – emlékeztető figyelemfelhívás
    static let alertSoft    = Color(hex: "E4E9EE")
}

// MARK: - Hex → Color
extension Color {
    init(hex raw: String) {
        let hex = raw.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - "Satisfying click": gomb, ami benyomódik
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.8),
                       value: configuration.isPressed)
    }
}

// MARK: - Kártya háttér
struct CardBackground: ViewModifier {
    var fill: Color = Palette.surface
    func body(content: Content) -> some View {
        content
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Palette.line, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    }
}
extension View {
    func card(_ fill: Color = Palette.surface) -> some View { modifier(CardBackground(fill: fill)) }
    func cardRow() -> some View { listRowBackground(Color.clear).listRowSeparator(.hidden) }
}

// MARK: - Egységes formázás
enum Fmt {
    // ── Belső / fallback metódusok (units nélkül) ───────────────
    static func eur(_ v: Double)    -> String { "€" + String(format: "%.2f", v) }
    static func eur0(_ v: Double)   -> String { "€" + String(format: "%.0f", v) }
    static func liters(_ v: Double) -> String { String(format: "%.1f", v) }
    static func price(_ v: Double)  -> String { String(format: "%.3f", v) }
    static func km(_ v: Int)        -> String { v.formatted(.number) }
    static func consumption(_ v: Double) -> String { String(format: "%.1f", v) }

    // ── Egységtudatos metódusok ─────────────────────────────────

    /// Pénzösszeg a választott szimbólummal (pl. "€48.50")
    static func currency(_ v: Double, _ u: UnitPreferences) -> String {
        u.currencySymbol + String(format: "%.2f", v)
    }

    /// Csak a pénzösszeg értéke, valuta szimbólum NÉLKÜL (pl. "48.50")
    static func currencyValue(_ v: Double) -> String {
        String(format: "%.2f", v)
    }

    /// Csak a fogyasztás-érték, mértékegység NÉLKÜL (a beállított egységre konvertálva).
    static func consumptionValue(_ v: Double, _ u: UnitPreferences) -> String {
        guard v > 0 else { return "—" }
        let c = u.consumptionUnit.fromL100(v)
        let fmt = (u.consumptionUnit == .mpgUS || u.consumptionUnit == .mpgUK) ? "%.0f" : "%.1f"
        return String(format: fmt, c)
    }

    /// Fogyasztás l/100km-ből konvertálva a beállított egységre
    static func consumption(_ v: Double, _ u: UnitPreferences) -> String {
        guard v > 0 else { return "—" }
        let c = u.consumptionUnit.fromL100(v)
        let fmt = (u.consumptionUnit == .mpgUS || u.consumptionUnit == .mpgUK) ? "%.0f" : "%.1f"
        return String(format: fmt, c) + " " + u.consumptionUnit.shortLabel
    }

    /// Elektromos jármű fogyasztás-érték (a tárolt v kWh/100km — a felhasználó
    /// távegysége alapján kWh/100km vagy kWh/100mi formába konvertál).
    /// Mértékegység NÉLKÜL — a `consumptionLabelEV` adja a felirat-részt.
    static func consumptionValueEV(_ v: Double, _ u: UnitPreferences) -> String {
        guard v > 0 else { return "—" }
        let display = u.distanceUnit == .mi ? v * 1.60934 : v
        return String(format: "%.1f", display)
    }

    /// Elektromos jármű fogyasztás-egység címke: `kWh/100km` vagy `kWh/100mi`.
    static func consumptionLabelEV(_ u: UnitPreferences) -> String {
        "kWh/100" + u.distanceUnit.shortLabel
    }

    /// EV fogyasztás érték + címke egyben (pl. „16.2 kWh/100km").
    static func consumptionEV(_ v: Double, _ u: UnitPreferences) -> String {
        guard v > 0 else { return "—" }
        return consumptionValueEV(v, u) + " " + consumptionLabelEV(u)
    }

    /// Távolság km-ből konvertálva (pl. "184 230 km" vagy "114 459 mi")
    static func distance(_ km: Int, _ u: UnitPreferences) -> String {
        let v = u.distanceUnit.fromKm(Double(km))
        return v.formatted(.number.precision(.fractionLength(0))) + " " + u.distanceUnit.shortLabel
    }

    /// Térfogat literből konvertálva
    static func volume(_ liters: Double, _ u: UnitPreferences) -> String {
        let v = u.volumeUnit.fromLiters(liters)
        return String(format: "%.1f", v) + " " + u.volumeUnit.shortLabel
    }

    /// Liter-ár → választott egység ára (pl. "1.689 €/l" → "6.38 €/gal (US)")
    static func unitPrice(_ pricePerLiter: Double, _ u: UnitPreferences) -> String {
        let v = u.volumeUnit.pricePerUnit(fromPricePerLiter: pricePerLiter)
        let fmt = u.volumeUnit == .liter ? "%.3f" : "%.2f"
        return String(format: fmt, v) + " " + u.currencySymbol + "/" + u.volumeUnit.shortLabel
    }

    // ── CO₂ formázók ─────────────────────────────────────────────────

    /// kg CO₂ → "12.4 kg" vagy "1.50 t" (1000 kg felett)
    static func co2Kg(_ v: Double) -> String {
        guard v > 0 else { return "0 kg" }
        if v >= 1000 { return String(format: "%.2f t", v / 1000) }
        if v >= 100  { return String(format: "%.0f kg", v) }
        return String(format: "%.1f kg", v)
    }

    /// Csak a CO₂ érték, mértékegység NÉLKÜL (1000 kg felett tonnára vált).
    static func co2KgValue(_ v: Double) -> String {
        guard v > 0 else { return "0" }
        if v >= 1000 { return String(format: "%.2f", v / 1000) }
        if v >= 100  { return String(format: "%.0f", v) }
        return String(format: "%.1f", v)
    }

    /// A `co2Kg` értékhez illő mértékegység ("kg" vagy "t").
    static func co2KgUnit(_ v: Double) -> String {
        v >= 1000 ? "t" : "kg"
    }

    /// g CO₂/km → "148 g/km"
    static func co2GPerKm(_ v: Double) -> String {
        guard v > 0 else { return "—" }
        return String(format: "%.0f g/km", v)
    }
}

// MARK: - Betűtípus segédek (Dynamic Type-tudatos)
//
// A fix pontméretek nem reagálnak a rendszer szövegméret-beállítására.
// A `scaled(_:)` a UIFontMetrics-szel arányosítja a kért méretet a
// felhasználó beállításához: alapértelmezett méretnél pixelre azonos a
// korábbi kinézettel, nagyobb/kisebb beállításnál együtt skálázódik vele.
// A skálázási görbét a mérethez illő szövegstílus adja (a nagy kijelzők
// visszafogottabban, az apró feliratok finomabban nőnek).
private func metricsStyle(for size: CGFloat) -> UIFont.TextStyle {
    switch size {
    case 28...:    return .largeTitle
    case 22..<28:  return .title2
    case 17..<22:  return .body
    case 13..<17:  return .subheadline
    default:       return .caption2
    }
}

extension Font {
    /// Dynamic Type-pal skálázódó rendszerbetű (Daylight: sima SF).
    static func scaled(_ size: CGFloat,
                       _ weight: Font.Weight = .regular,
                       design: Font.Design = .default) -> Font {
        let scaled = UIFontMetrics(forTextStyle: metricsStyle(for: size))
            .scaledValue(for: size)
        return .system(size: scaled, weight: weight, design: design)
    }
    /// Cím / display: nyugodt SF. A korábbi heavy/bold súlyokat
    /// semiboldra szelídíti — a Daylight-hangban a tér ad hangsúlyt.
    static func display(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        let w: Font.Weight = (weight == .heavy || weight == .black || weight == .bold)
            ? .semibold : weight
        return scaled(size, w)
    }
    /// Számjegyek: a MÉRET dönt a súlyról (nagy = vékony), tabuláris
    /// számokkal, hogy felszámoláskor ne ugráljon a szélesség.
    /// A hívó által kért súlyt szándékosan felülírja.
    static func num(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        let w: Font.Weight
        switch size {
        case 36...:    w = .thin
        case 24..<36:  w = .light
        case 17..<24:  w = .regular
        default:       w = .medium
        }
        let scaledSize = UIFontMetrics(forTextStyle: metricsStyle(for: size))
            .scaledValue(for: size)
        return Font.system(size: scaledSize, weight: w, design: .default)
            .monospacedDigit()
    }
    /// Monospace segéd (kompatibilitásból megtartva).
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        let scaled = UIFontMetrics(forTextStyle: metricsStyle(for: size))
            .scaledValue(for: size)
        return .system(size: scaled, weight: weight, design: .monospaced)
    }
}
