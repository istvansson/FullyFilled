import SwiftUI
import StoreKit

// =====================================================================
// MARK: - Termék azonosítók
// =====================================================================
// App Store Connect → Monetization → In-App Purchases:
//  • Pro:      Non-Consumable
//  • Business: Auto-Renewable Subscription (1 év), saját Subscription Group
private enum ProductID {
    static let pro      = "com.lakatos.fullyfilled.pro"
    static let business = "com.lakatos.fullyfilled.business.yearly"
}

// =====================================================================
// MARK: - Tier (előfizetési szint)
// =====================================================================
enum Tier: Int, Comparable {
    case free = 0, pro = 1, business = 2
    static func < (l: Tier, r: Tier) -> Bool { l.rawValue < r.rawValue }

    var label: LocalizedStringKey {
        switch self {
        case .free:     return "tier.free"
        case .pro:      return "tier.pro"
        case .business: return "tier.business"
        }
    }
}

// =====================================================================
// MARK: - Feature (zárható funkciók)
// =====================================================================
enum Feature: String, Identifiable, CaseIterable {
    // Pro szint
    case serviceLog, kmReminders, tripCalculator, tireReminder, csvExport
    // Business szint
    case mileageLog, expenses, pdfExport

    var id: String { rawValue }

    var requiredTier: Tier {
        switch self {
        case .serviceLog, .kmReminders, .tripCalculator, .tireReminder, .csvExport:
            return .pro
        case .mileageLog, .expenses, .pdfExport:
            return .business
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .serviceLog:     return "feat.service"
        case .kmReminders:    return "feat.kmrem"
        case .tripCalculator: return "feat.trip"
        case .tireReminder:   return "feat.tire"
        case .csvExport:      return "feat.csv"
        case .mileageLog:     return "feat.mileage"
        case .expenses:       return "feat.expenses"
        case .pdfExport:      return "feat.pdf"
        }
    }

    var systemImage: String {
        switch self {
        case .serviceLog:     return "wrench.and.screwdriver.fill"
        case .kmReminders:    return "gauge.with.needle"
        case .tripCalculator: return "road.lanes"
        case .tireReminder:   return "circle.dashed"
        case .csvExport:      return "tablecells"
        case .mileageLog:     return "briefcase.fill"
        case .expenses:       return "creditcard.fill"
        case .pdfExport:      return "doc.text.fill"
        }
    }
}

// =====================================================================
// MARK: - StoreManager (@Observable, singleton)
// =====================================================================

@Observable
final class StoreManager {
    static let shared = StoreManager()

    private(set) var currentTier: Tier = .free
    private(set) var proProduct: Product? = nil
    private(set) var businessProduct: Product? = nil
    private(set) var isLoading = false
    private(set) var purchaseError: String? = nil

    private var transactionListener: Task<Void, Error>? = nil

    private init() {
        // Offline-tolerancia: a legutóbb ismert szintet visszatöltjük,
        // a valódi ellenőrzés a refreshEntitlements()-ben történik.
        if let raw = UserDefaults.standard.value(forKey: "ft.tier") as? Int,
           let t = Tier(rawValue: raw) {
            currentTier = t
        }
        transactionListener = listenForTransactions()
        Task {
            await fetchProducts()
            await refreshEntitlements()
        }
    }

    deinit { transactionListener?.cancel() }

    // ── Funkció-hozzáférés ──────────────────────────────────────────
    // DEBUG buildben minden fizetős funkció feloldva (fejlesztői tesztelés).
    // Release/TestFlight/App Store buildben automatikusan az ÉLES kapuzás fut –
    // így a teszt-feloldás nem szivároghat ki véletlenül a boltba.
    #if DEBUG
    func has(_ feature: Feature) -> Bool { true }
    var isPro: Bool      { true }
    var isBusiness: Bool { true }
    #else
    func has(_ feature: Feature) -> Bool { currentTier >= feature.requiredTier }
    var isPro: Bool      { currentTier >= .pro }
    var isBusiness: Bool { currentTier >= .business }
    #endif

    // ── Termékek betöltése ──────────────────────────────────────────
    @MainActor
    func fetchProducts() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let products = try await Product.products(
                for: [ProductID.pro, ProductID.business])
            for p in products {
                if p.id == ProductID.pro      { proProduct = p }
                if p.id == ProductID.business { businessProduct = p }
            }
            // Ha az App Store / .storekit nem ad vissza terméket, jelezzük a UI-nak
            if proProduct == nil && businessProduct == nil {
                purchaseError = NSLocalizedString("store.unavailable", comment: "")
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    /// Manuálisan újrapróbálható termékletöltés (pl. paywall "újra próbálom" gombhoz).
    @MainActor
    func retryFetchProducts() async {
        purchaseError = nil
        await fetchProducts()
    }

    // ── Vásárlás ────────────────────────────────────────────────────
    @MainActor
    func purchase(_ product: Product) async {
        isLoading = true
        purchaseError = nil
        defer { isLoading = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                await handle(verification)
            case .userCancelled, .pending:
                break
            @unknown default:
                break
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    // ── Vásárlás visszaállítása ─────────────────────────────────────
    @MainActor
    func restore() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    // ── Jogosultságok frissítése ────────────────────────────────────
    @MainActor
    func refreshEntitlements() async {
        var tier: Tier = .free
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let tx) = result else { continue }
            switch tx.productID {
            case ProductID.business: tier = max(tier, .business)
            case ProductID.pro:      tier = max(tier, .pro)
            default: break
            }
        }
        setTier(tier)
    }

    private func handle(_ verification: VerificationResult<StoreKit.Transaction>) async {
        switch verification {
        case .verified(let tx):
            await tx.finish()
            await refreshEntitlements()
        case .unverified:
            await MainActor.run {
                purchaseError = NSLocalizedString("store.error.unverified", comment: "")
            }
        }
    }

    private func listenForTransactions() -> Task<Void, Error> {
        Task.detached(priority: .background) { [weak self] in
            for await result in StoreKit.Transaction.updates {
                if case .verified(let tx) = result {
                    await tx.finish()
                    await self?.refreshEntitlements()
                }
            }
        }
    }

    @MainActor
    private func setTier(_ t: Tier) {
        currentTier = t
        UserDefaults.standard.set(t.rawValue, forKey: "ft.tier")
    }
}

// =====================================================================
// MARK: - Kontextuális upgrade-ablak (egy adott funkcióhoz)
// =====================================================================
// "Helpful feedback" – nem tilt csak úgy, hanem elmagyarázza mit old fel.

struct UpgradeNudgeView: View {
    let feature: Feature
    @Environment(\.dismiss) private var dismiss
    @State private var store = StoreManager.shared
    @State private var showFullPaywall = false

    private var tier: Tier { feature.requiredTier }
    private var product: Product? {
        tier == .business ? store.businessProduct : store.proProduct
    }

    var body: some View {
        ZStack {
            Palette.paper.ignoresSafeArea()
            VStack(spacing: 20) {
                Spacer()

                // Ikon
                ZStack {
                    Circle().fill(tier == .business ? Palette.line : Palette.accentSoft)
                        .frame(width: 96, height: 96)
                    Image(systemName: feature.systemImage)
                        .font(.scaled(40, .semibold))
                        .foregroundStyle(tier == .business ? Palette.ink : Palette.accent)
                }

                VStack(spacing: 8) {
                    Text(feature.title)
                        .font(.system(.title2).weight(.bold))
                        .foregroundStyle(Palette.ink)
                    // "Ez egy Pro / Business funkció"
                    Text(tier == .business
                         ? NSLocalizedString("nudge.business", comment: "")
                         : NSLocalizedString("nudge.pro", comment: ""))
                        .font(.subheadline).foregroundStyle(Palette.sub)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                Spacer()

                // Vásárlás gomb
                VStack(spacing: 10) {
                    if let product {
                        Button {
                            Task {
                                await store.purchase(product)
                                if store.has(feature) { dismiss() }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if store.isLoading { ProgressView().tint(.white) }
                                Text(tier == .business
                                     ? String(format: NSLocalizedString("nudge.buy.business", comment: ""), product.displayPrice)
                                     : String(format: NSLocalizedString("nudge.buy.pro", comment: ""), product.displayPrice))
                            }
                            .font(.headline).foregroundStyle(Palette.onAction)
                            .frame(maxWidth: .infinity).padding(.vertical, 17)
                            .background(tier == .business ? Palette.ink : Palette.accent,
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(PressableStyle()).disabled(store.isLoading)
                    } else {
                        // Termék nem érhető el (nincs sandbox / .storekit / ID hiba)
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                if store.isLoading {
                                    ProgressView().tint(Palette.sub)
                                } else {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(Palette.sub)
                                }
                                Text("store.unavailable")
                                    .font(.subheadline).foregroundStyle(Palette.sub)
                                    .multilineTextAlignment(.center)
                            }
                            Button {
                                Task { await store.retryFetchProducts() }
                            } label: {
                                Text("store.retry").font(.subheadline).fontWeight(.semibold)
                                    .foregroundStyle(tier == .business ? Palette.ink : Palette.accent)
                            }
                            .disabled(store.isLoading)
                        }
                        .padding(.vertical, 10)
                    }

                    Button { showFullPaywall = true } label: {
                        Text("nudge.seeall").font(.subheadline).foregroundStyle(Palette.sub)
                    }
                }
                .padding(.horizontal, 20)

                if let err = store.purchaseError {
                    Text(verbatim: err).font(.caption).foregroundStyle(Palette.danger)
                }

                // Business (előfizetés) esetén kötelező a disclosure a vásárlás előtt
                if tier == .business {
                    SubscriptionDisclosure(businessProduct: store.businessProduct)
                        .padding(.horizontal, 24).padding(.top, 4)
                }
            }
            .padding(.vertical, 32)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showFullPaywall) { PaywallView() }
    }
}

// =====================================================================
// MARK: - Teljes Paywall (3 szint összehasonlítása)
// =====================================================================

struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = StoreManager.shared

    // Funkciók szintenként csoportosítva a megjelenítéshez
    private let proFeatures: [Feature] = [.serviceLog, .kmReminders, .tripCalculator, .tireReminder, .csvExport]
    private let bizFeatures: [Feature] = [.mileageLog, .expenses, .pdfExport]

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [Color.white, Palette.paper, Palette.paper],
                    startPoint: .top, endPoint: .bottom
                ).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 0) {
                        // ── Hero ──────────────────────────────────
                        VStack(spacing: 10) {
                            Image(systemName: "fuelpump.circle.fill")
                                .font(.scaled(56)).foregroundStyle(Palette.accent)
                                .padding(.top, 28)
                            Text("store.title")
                                .font(.system(.largeTitle).weight(.semibold))
                                .foregroundStyle(Palette.ink)
                            Text("store.subtitle")
                                .font(.subheadline).foregroundStyle(Palette.sub)
                                .multilineTextAlignment(.center).padding(.horizontal, 32)
                        }
                        .padding(.bottom, 24)

                        // ── Free kártya (jelenlegi szint jelölése) ──
                        tierCard(
                            tier: .free,
                            price: NSLocalizedString("tier.free.price", comment: ""),
                            tagline: "tier.free.tag",
                            features: [NSLocalizedString("tier.free.f1", comment: ""),
                                       NSLocalizedString("tier.free.f2", comment: ""),
                                       NSLocalizedString("tier.free.f3", comment: "")],
                            accent: Palette.sub,
                            product: nil
                        )

                        // ── Pro kártya ──────────────────────────────
                        tierCard(
                            tier: .pro,
                            price: store.proProduct?.displayPrice ?? "€4.99",
                            tagline: "tier.pro.tag",
                            features: proFeatures.map { String(localized: $0.titleResource) },
                            accent: Palette.accent,
                            product: store.proProduct
                        )

                        // ── Business kártya ─────────────────────────
                        tierCard(
                            tier: .business,
                            price: (store.businessProduct?.displayPrice ?? "€24.99")
                                   + " " + NSLocalizedString("tier.peryear", comment: ""),
                            tagline: "tier.business.tag",
                            features: [NSLocalizedString("tier.business.inc", comment: "")]
                                      + bizFeatures.map { String(localized: $0.titleResource) },
                            accent: Palette.peak,
                            product: store.businessProduct
                        )

                        // ── Restore ─────────────────────────────────
                        Button { Task { await store.restore() } } label: {
                            Text("store.restore").font(.subheadline)
                                .foregroundStyle(Palette.sub)
                        }
                        .padding(.top, 8)

                        if let err = store.purchaseError {
                            Text(verbatim: err).font(.caption).foregroundStyle(Palette.danger)
                                .padding(.top, 4)
                        }

                        // ── Kötelező előfizetési disclosure (Apple 3.1.2) ──
                        SubscriptionDisclosure(
                            businessProduct: store.businessProduct
                        )
                        .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 28)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.scaled(22)).symbolRenderingMode(.palette)
                            .foregroundStyle(Palette.sub, Palette.line)
                    }
                }
            }
        }
    }

    // ── Tier kártya ─────────────────────────────────────────────────
    @ViewBuilder
    private func tierCard(tier: Tier, price: String, tagline: LocalizedStringKey,
                          features: [String], accent: Color, product: Product?) -> some View {
        let owned = store.currentTier >= tier
        let isCurrentFree = tier == .free && store.currentTier == .free

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tier.label)
                        .font(.system(.title3).weight(.bold))
                        .foregroundStyle(Palette.ink)
                    Text(tagline).font(.caption).foregroundStyle(Palette.sub)
                }
                Spacer()
                Text(verbatim: price)
                    .font(.num(18, .heavy)).foregroundStyle(accent)
            }

            // Funkciólista
            VStack(alignment: .leading, spacing: 6) {
                ForEach(features, id: \.self) { f in
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.scaled(13)).foregroundStyle(accent)
                        Text(verbatim: f).font(.caption).foregroundStyle(Palette.ink)
                        Spacer()
                    }
                }
            }

            // Akció gomb
            if owned {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(accent)
                    Text(isCurrentFree ? "tier.current.free" : "tier.owned")
                        .font(.subheadline).fontWeight(.semibold).foregroundStyle(accent)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12)
            } else if let product {
                Button {
                    Task { await store.purchase(product) }
                } label: {
                    HStack(spacing: 6) {
                        if store.isLoading { ProgressView().tint(.white) }
                        Text(tier == .business
                             ? NSLocalizedString("tier.subscribe", comment: "")
                             : NSLocalizedString("tier.unlock", comment: ""))
                    }
                    .font(.headline).foregroundStyle(Palette.onAction)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(PressableStyle()).disabled(store.isLoading)
            } else if tier != .free {
                // Termék nem elérhető (nincs sandbox / .storekit konfig / ID-eltérés)
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        if store.isLoading {
                            ProgressView().tint(Palette.sub)
                        } else {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(Palette.sub)
                        }
                        Text("store.unavailable")
                            .font(.subheadline).foregroundStyle(Palette.sub)
                            .multilineTextAlignment(.center)
                    }
                    Button {
                        Task { await store.retryFetchProducts() }
                    } label: {
                        Text("store.retry")
                            .font(.caption).fontWeight(.semibold).foregroundStyle(accent)
                    }
                    .disabled(store.isLoading)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
        }
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(owned ? accent.opacity(0.4) : Palette.line, lineWidth: owned ? 2 : 1))
        .padding(.horizontal, 20).padding(.bottom, 12)
    }
}

// ── Feature → LocalizedStringResource (paywall listához) ─────────────
extension Feature {
    var titleResource: LocalizedStringResource {
        switch self {
        case .serviceLog:     return "feat.service"
        case .kmReminders:    return "feat.kmrem"
        case .tripCalculator: return "feat.trip"
        case .tireReminder:   return "feat.tire"
        case .csvExport:      return "feat.csv"
        case .mileageLog:     return "feat.mileage"
        case .expenses:       return "feat.expenses"
        case .pdfExport:      return "feat.pdf"
        }
    }
}

// =====================================================================
// MARK: - "Pro" / "Business" jelvény (menüpontokhoz)
// =====================================================================
struct TierBadge: View {
    let tier: Tier
    var body: some View {
        Text(tier == .business ? "BUSINESS" : "PRO")
            .font(.scaled(8, .heavy))
            .foregroundStyle(Palette.onAction)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(tier == .business ? Palette.ink : Palette.accent, in: Capsule())
    }
}

// =====================================================================
// MARK: - Beágyazott zárolt állapot (egész tab/szekció tartalomhoz)
// =====================================================================
// "Helpful feedback" + "low cognitive load": nem üres képernyő, hanem
// megmutatja mit kapna a felhasználó, és egy gombbal feloldható.

struct FeatureLockedView: View {
    let feature: Feature
    @State private var showNudge = false
    private var tier: Tier { feature.requiredTier }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(tier == .business ? Palette.line : Palette.accentSoft)
                    .frame(width: 88, height: 88)
                Image(systemName: feature.systemImage)
                    .font(.scaled(36, .semibold))
                    .foregroundStyle(tier == .business ? Palette.ink : Palette.accent)
                // Kis lakat jelvény
                Image(systemName: "lock.fill")
                    .font(.scaled(13, .bold))
                    .foregroundStyle(Palette.onAction)
                    .padding(6)
                    .background(tier == .business ? Palette.ink : Palette.accent, in: Circle())
                    .overlay(Circle().strokeBorder(Palette.paper, lineWidth: 2))
                    .offset(x: 32, y: 30)
            }

            VStack(spacing: 6) {
                Text(feature.title)
                    .font(.system(.title3).weight(.bold))
                    .foregroundStyle(Palette.ink)
                Text(tier == .business
                     ? NSLocalizedString("nudge.business", comment: "")
                     : NSLocalizedString("nudge.pro", comment: ""))
                    .font(.subheadline).foregroundStyle(Palette.sub)
                    .multilineTextAlignment(.center).padding(.horizontal, 40)
            }

            Button { showNudge = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text(tier == .business ? "tier.subscribe" : "tier.unlock")
                }
                .font(.headline).foregroundStyle(Palette.onAction)
                .padding(.horizontal, 24).padding(.vertical, 13)
                .background(tier == .business ? Palette.ink : Palette.accent,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PressableStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
        .background(Palette.paper)
        .sheet(isPresented: $showNudge) { UpgradeNudgeView(feature: feature) }
    }
}

// =====================================================================
// MARK: - Jogi linkek
// =====================================================================
// Apple kötelező: működő, nyilvánosan elérhető Privacy Policy + Terms (EULA).
// Auto-megújuló előfizetésnél mindkét linknek funkcionálisnak KELL lennie,
// különben az app 3.1.2 / 5.1.1 alapján elutasításra kerül.
//
// • Terms: az Apple standard EULA-ja (ez a weboldal ÁSZF-je szerint is irányadó),
//   így a link a domain élesítése nélkül is működik.
// • Privacy / Impresszum: a saját weboldal statikus oldalai. A BEKÜLDÉS ELŐTT a
//   fullyfilled.app domainnek élőnek kell lennie, és ugyanezt a privacy-URL-t kell
//   megadni az App Store Connectben is.
enum AppConfig {
    static let website = URL(string: "https://fullyfilled.app")!
    static let supportEmail = "fullyfilled@gmail.com"
}

enum LegalLinks {
    static let privacyPolicy = URL(string: "https://fullyfilled.app/privacy/")!
    static let imprint       = URL(string: "https://fullyfilled.app/impressum/")!
    static let termsOfUse    = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
}

// =====================================================================
// MARK: - Előfizetési disclosure (App Store Guideline 3.1.2)
// =====================================================================
// A vásárlás ELŐTT, ugyanazon a képernyőn meg KELL jeleníteni:
//  • a feliratkozás címét és hosszát,
//  • az árát periódusonként,
//  • hogy automatikusan megújul, és hogyan mondható le,
//  • működő Terms of Use és Privacy Policy linket.

struct SubscriptionDisclosure: View {
    let businessProduct: Product?

    var body: some View {
        VStack(spacing: 10) {
            // ── Business előfizetés feltételei ──────────────────────
            VStack(spacing: 6) {
                // Cím + ár + periódus
                if let p = businessProduct {
                    Text(verbatim: String(format: NSLocalizedString("sub.terms.title", comment: ""),
                                          p.displayName.isEmpty
                                            ? NSLocalizedString("tier.business", comment: "") : p.displayName,
                                          p.displayPrice))
                        .font(.caption2).fontWeight(.semibold)
                        .foregroundStyle(Palette.sub)
                        .multilineTextAlignment(.center)
                }
                // Auto-megújulás + lemondás magyarázat
                Text("sub.terms.renewal")
                    .font(.caption2).foregroundStyle(Palette.sub)
                    .multilineTextAlignment(.center)
            }

            // ── Terms + Privacy linkek ──────────────────────────────
            HStack(spacing: 6) {
                Link(destination: LegalLinks.termsOfUse) {
                    Text("sub.terms.link").font(.caption2).underline()
                        .foregroundStyle(Palette.accent)
                }
                Text(verbatim: "·").font(.caption2).foregroundStyle(Palette.line)
                Link(destination: LegalLinks.privacyPolicy) {
                    Text("sub.privacy.link").font(.caption2).underline()
                        .foregroundStyle(Palette.accent)
                }
            }

            // ── Apple-standard záró sor ─────────────────────────────
            Text("store.legal")
                .font(.caption2).foregroundStyle(Palette.sub.opacity(0.8))
                .multilineTextAlignment(.center)
        }
    }
}
