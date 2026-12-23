import SwiftUI

/// 23_classic_over. Classic run is over: big score, best, lines lit, Street Parties,
/// Play again, double coins (ad), Street. "New best score" variant shows the happy mayor.
struct ClassicOverScreen: View {
    private let score: Int
    private let best: Int
    private let isNewBest: Bool
    private let linesLit: Int
    private let streetParties: Int
    private let bonusCoins: Int
    private let canDouble: Bool
    private let onPlayAgain: () -> Void
    private let onDouble: () -> Void
    private let onStreet: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownScore: Int = 0

    /// - Parameters:
    ///   - best: best score after this run (equals `score` when `isNewBest`).
    ///   - bonusCoins: coins this run paid; the ad button offers the same again ("+57").
    ///   - canDouble: bonusCoins > 0, not doubled yet, rewarded ad ready. Hidden otherwise.
    init(
        score: Int,
        best: Int,
        isNewBest: Bool,
        linesLit: Int,
        streetParties: Int,
        bonusCoins: Int,
        canDouble: Bool,
        onPlayAgain: @escaping () -> Void,
        onDouble: @escaping () -> Void,
        onStreet: @escaping () -> Void
    ) {
        self.score = score
        self.best = best
        self.isNewBest = isNewBest
        self.linesLit = linesLit
        self.streetParties = streetParties
        self.bonusCoins = bonusCoins
        self.canDouble = canDouble
        self.onPlayAgain = onPlayAgain
        self.onDouble = onDouble
        self.onStreet = onStreet
    }

    var body: some View {
        // over.best (green) / over.title (blue)
        Sheet(title: isNewBest ? "New best score" : "Good night, town", signColor: isNewBest ? .green : .blue, onClose: nil) {
            VStack(spacing: 0) {
                MayorView(isNewBest ? .happy : .sleepy, size: 104)
                    .playPopIn(delay: 0.08)

                Text(PlayNumber.grouped(shownScore))
                    .font(RH.font(50, .heavy))
                    .foregroundStyle(RH.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 4)
                    .accessibilityLabel(Text("Score \(PlayNumber.grouped(score))"))

                // play.best
                Text("Best \(PlayNumber.grouped(best))")
                    .font(RH.font(17, .bold))
                    .foregroundStyle(RH.inkSoft)

                HStack(spacing: 8) {
                    // over.lines
                    StatBox("Lines lit", value: "\(linesLit)", icon: nil)
                    // over.parties
                    StatBox("Parties", value: "\(streetParties)", icon: nil)
                    // What the game paid, also without an ad (R01 B-056).
                    StatBox("Coins", value: "\(bonusCoins)", icon: "coin")
                }
                .padding(.top, 16)

                // over.again
                GlossyButton("Play again", color: .primary, height: .tall, icon: nil, subtitle: nil, badge: nil, action: onPlayAgain)
                    .padding(.top, 20)

                HStack(spacing: 12) {
                    if canDouble {
                        // Says what you get before the tap: +N coins for watching an ad (shop.freeSub wording).
                        GlossyButton("+\(bonusCoins)", color: .cream, height: .short, icon: "ic_ad", subtitle: nil, badge: nil, secondIcon: "coin", action: onDouble)
                            .accessibilityLabel(Text("Watch an ad for \(bonusCoins) coins"))
                    }
                    // over.home
                    GlossyButton("Street", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onStreet)
                }
                .padding(.top, 12)
            }
        }
        .task { await countUp() }
    }

    private func countUp() async {
        let target: Int = score
        if reduceMotion || target <= 0 {
            shownScore = target
            return
        }
        // Prototype: 900 ms count-up.
        let steps: Int = 30
        for step in 1...steps {
            try? await Task.sleep(nanoseconds: 30_000_000)
            if Task.isCancelled {
                shownScore = target
                return
            }
            shownScore = target * step / steps
        }
        shownScore = target
    }
}

#if DEBUG
#Preview("23 Classic over, new best") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        ClassicOverScreen(
            score: 14248,
            best: 14248,
            isNewBest: true,
            linesLit: 19,
            streetParties: 2,
            bonusCoins: 57,
            canDouble: true,
            onPlayAgain: {},
            onDouble: {},
            onStreet: {}
        )
    }
}

#Preview("23 Classic over") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        ClassicOverScreen(
            score: 6320,
            best: 14248,
            isNewBest: false,
            linesLit: 9,
            streetParties: 0,
            bonusCoins: 25,
            canDouble: false,
            onPlayAgain: {},
            onDouble: {},
            onStreet: {}
        )
    }
}
#endif
