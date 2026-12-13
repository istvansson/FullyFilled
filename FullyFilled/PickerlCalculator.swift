import SwiftUI

// =====================================================================
// MARK: - §57a-esedékesség (Pickerl) — szabálylogika
// =====================================================================
// Jelenlegi szabály (M1/PKW, §57a Abs. 3 KFG): első vizsga 3 évvel az első
// forgalomba helyezés után, majd 2 év múlva, utána évente (3-2-1).
// A „Lochmonat" mindig az első forgalomba helyezés hónapja. A vizsga a
// megelőző naptári hónap elejétől végezhető, és a lejárat utáni negyedik hónap
// végéig érvényes (türelmi idő).
//
// 42. KFG-novella (Nationalrat: 2026. július 6., hatályba lép: 2027. május 19.):
// 4-2-2-2-1 ritmus (4., 6., 8., 10. év, majd évente), a négyhónapos türelmi idő
// megszűnik, a vizsga legfeljebb négy hónappal a lejárat előtt végezhető.
// A meglévő járművek átmeneti szabályai még pontosodnak — ezért a kalkulátor
// mindkét eredményt mutatja, és tájékoztató jellegű.
// =====================================================================

enum PickerlRules {
    enum Regime { case current, reform2027 }

    private static var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    /// A novella hatálybalépése: 2027. május 19.
    static let reformStart: Date = {
        var c = DateComponents(); c.year = 2027; c.month = 5; c.day = 19
        return Calendar(identifier: .gregorian).date(from: c) ?? Date(timeIntervalSince1970: 1_810_684_800)
    }()

    /// Az első forgalomba helyezés után hány évvel esedékes egy-egy vizsga.
    static func dueYears(_ regime: Regime, upTo maxYear: Int = 60) -> [Int] {
        switch regime {
        case .current:    return [3] + Array(5...maxYear)               // 3, 5, 6, 7, …
        case .reform2027: return [4, 6, 8, 10] + Array(11...maxYear)    // 4, 6, 8, 10, 11, …
        }
    }

    /// A hónap első napja.
    static func monthStart(_ date: Date) -> Date {
        cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? date
    }

    /// Az esedékesség hónapja (a hónap első napja) az első forgalomba helyezés + `years` évnél.
    static func dueMonth(firstRegistration: Date, years: Int) -> Date {
        let start = monthStart(firstRegistration)
        return cal.date(byAdding: .year, value: years, to: start) ?? start
    }

    /// A legkorábbi vizsgaidőpont: jelenleg a megelőző hónap eleje, a novella után 4 hónappal korábban.
    static func earliest(forDue due: Date, regime: Regime) -> Date {
        cal.date(byAdding: .month, value: regime == .current ? -1 : -4, to: due) ?? due
    }

    /// Az utolsó nap, amikor a plakett még érvényes: jelenleg a lejárat utáni 4. hónap vége,
    /// a novella után (türelmi idő nélkül) a lejárati hónap vége.
    static func lastValidDay(forDue due: Date, regime: Regime) -> Date {
        let months = regime == .current ? 5 : 1
        let next = cal.date(byAdding: .month, value: months, to: due) ?? due
        return cal.date(byAdding: .day, value: -1, to: next) ?? due
    }

    /// A következő esedékesség, amely `reference` napján még nem járt le.
    static func nextDue(firstRegistration: Date, reference: Date = Date(), regime: Regime) -> Date? {
        let today = cal.startOfDay(for: reference)
        for y in dueYears(regime) {
            let due = dueMonth(firstRegistration: firstRegistration, years: y)
            if lastValidDay(forDue: due, regime: regime) >= today { return due }
        }
        return nil
    }

    struct Result {
        let current: Date?        // esedékesség a jelenlegi szabály szerint
        let reform: Date?         // esedékesség a novella szerint
        /// Az emlékeztetőhöz javasolt dátum: a novella előtti esedékességnél a jelenlegi
        /// szabály; utána a két érték közül a korábbi (biztonsági okból).
        let suggested: Date?
        let fallsBeforeReform: Bool
    }

    static func evaluate(firstRegistration: Date, reference: Date = Date()) -> Result {
        let cur = nextDue(firstRegistration: firstRegistration, reference: reference, regime: .current)
        let ref = nextDue(firstRegistration: firstRegistration, reference: reference, regime: .reform2027)
        let before = cur.map { $0 < reformStart } ?? false
        let suggested: Date?
        if before {
            suggested = cur
        } else {
            suggested = [cur, ref].compactMap { $0 }.min()
        }
        return Result(current: cur, reform: ref, suggested: suggested, fallsBeforeReform: before)
    }
}

// =====================================================================
// MARK: - Kalkulátor-lap
// =====================================================================

struct PickerlCalculatorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var vehicle: Vehicle?
    let onUse: (Date) -> Void

    @State private var firstRegistration: Date = Calendar.current.date(byAdding: .year, value: -3, to: Date()) ?? Date()

    private var result: PickerlRules.Result {
        PickerlRules.evaluate(firstRegistration: firstRegistration)
    }

    private func month(_ d: Date?) -> String {
        guard let d else { return "—" }
        return d.formatted(.dateTime.month(.wide).year().locale(locale))
    }
    private func day(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                SheetHeader(title: "pickerl.title")
                    .padding(.bottom, 4)

                DatePicker("pickerl.firstreg", selection: $firstRegistration,
                           in: ...Date(), displayedComponents: .date)
                    .datePickerStyle(.compact).tint(Palette.accent)
                    .padding(14)
                    .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                ruleCard(title: "pickerl.rule.current",
                         due: result.current, regime: .current,
                         highlighted: result.fallsBeforeReform)
                ruleCard(title: "pickerl.rule.reform",
                         due: result.reform, regime: .reform2027,
                         highlighted: !result.fallsBeforeReform)

                Text(LocalizedStringKey(result.fallsBeforeReform ? "pickerl.applies.current" : "pickerl.applies.transition"))
                    .font(.caption).foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("pickerl.disclaimer")
                    .font(.caption2).foregroundStyle(Palette.sub)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    if let d = result.suggested {
                        vehicle?.firstRegistration = firstRegistration
                        onUse(d)
                        dismiss()
                    }
                } label: {
                    Text("pickerl.use")
                        .font(.headline).foregroundStyle(Palette.onAction)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(result.suggested == nil ? Palette.sub : Palette.action,
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .disabled(result.suggested == nil)
                .padding(.top, 4)
            }
            .padding(20)
        }
        .background(Palette.surface.ignoresSafeArea())
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .onAppear {
            if let fr = vehicle?.firstRegistration { firstRegistration = fr }
        }
    }

    private func ruleCard(title: LocalizedStringKey, due: Date?,
                          regime: PickerlRules.Regime, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.caption).fontWeight(.semibold).foregroundStyle(Palette.sub)
            HStack(alignment: .firstTextBaseline) {
                Text("pickerl.due").font(.subheadline).foregroundStyle(Palette.ink)
                Spacer()
                Text(verbatim: month(due))
                    .font(.num(17, .bold)).foregroundStyle(highlighted ? Palette.accent : Palette.ink)
            }
            if let due {
                HStack {
                    Text("pickerl.earliest").font(.caption).foregroundStyle(Palette.sub)
                    Spacer()
                    Text(verbatim: day(PickerlRules.earliest(forDue: due, regime: regime)))
                        .font(.caption).foregroundStyle(Palette.sub)
                }
                HStack {
                    Text(LocalizedStringKey(regime == .current ? "pickerl.grace" : "pickerl.validuntil"))
                        .font(.caption).foregroundStyle(Palette.sub)
                    Spacer()
                    Text(verbatim: day(PickerlRules.lastValidDay(forDue: due, regime: regime)))
                        .font(.caption).foregroundStyle(Palette.sub)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? Palette.accentSoft : Palette.paper,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
