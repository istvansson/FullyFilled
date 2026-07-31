import SwiftUI

// =====================================================================
// MARK: - SplashView
// =====================================================================
// A statikus launch screen (paper háttér) FOLYTATÁSA: ugyanazon a paper
// háttéren azonnal megjelenik, behozza a logót egy spring-animációval,
// majd átúszik az appba. Mivel a háttér azonos a launch screenével, az
// átmenet varratmentes.
//
// UX-elvek:
//  • First impression / halo effect: márkás, nyugodt belépő
//  • First 15 ms: a kezdőképkocka = tiszta paper (mint a launch screen)
//  • Smooth animation: spring-alapú beúszás + finom kiúszás
//  • Rövid: ~0,9 mp, nem idegesíti a visszatérő felhasználót

struct SplashView: View {
    /// A splash végén hívódik – ekkor fedjük fel a RootView-t.
    var onFinish: () -> Void

    @State private var logoScale: CGFloat = 0.82
    @State private var logoOpacity: Double = 0
    @State private var markPulse = false
    @State private var wordmarkOpacity: Double = 0

    // A márka tiszteletben tartja a "Reduce Motion" beállítást
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            // Háttér: PONTOSAN a launch screen színe (LaunchBackground = paper)
            Palette.paper.ignoresSafeArea()

            VStack(spacing: 22) {
                // ── Logómárka: az app ikon (Energy Gauge) ──
                Image("SplashMark")
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 116, height: 116)
                    .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 9)
                    .scaleEffect(markPulse ? 1.0 : 0.96)
                    .scaleEffect(logoScale)
                    .opacity(logoOpacity)

                // ── Tagline + Wordmark ──
                VStack(spacing: 8) {
                    Text(verbatim: "Live your life")
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .tracking(-0.3)
                        .multilineTextAlignment(.center)
                    Text(verbatim: "FullyFilled")
                        .font(.system(.footnote, design: .rounded).weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .tracking(2.4)
                        .textCase(.uppercase)
                }
                .opacity(wordmarkOpacity)
            }
        }
        .onAppear(perform: run)
    }

    private func run() {
        if reduceMotion {
            // Csökkentett mozgás: csak egy gyors fade, nincs skálázás/pulzálás
            withAnimation(.easeOut(duration: 0.25)) {
                logoScale = 1.0; logoOpacity = 1; wordmarkOpacity = 1
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                withAnimation(.easeIn(duration: 0.3)) { onFinish() }
            }
            return
        }

        // Logó beúszás (spring – "satisfying", de nem túlpörgetett)
        withAnimation(.spring(response: 0.55, dampingFraction: 0.7)) {
            logoScale = 1.0
            logoOpacity = 1
        }
        // Üzemanyagpumpa finom "életre kelése"
        withAnimation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.18)) {
            markPulse = true
        }
        // Wordmark késleltetett fade
        withAnimation(.easeOut(duration: 0.4).delay(0.28)) {
            wordmarkOpacity = 1
        }
        // Teljes splash kiúszása → RootView felfedése
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
            onFinish()
        }
    }
}
