import SwiftUI

/// 20_revive_offer. Shown once per game when nothing fits.
/// Levels show the goals still needed; Classic (no goals) shows the score instead.
struct ReviveSheet: View {
    private let goalsLeft: [(icon: String, count: Int)]
    private let score: Int?
    private let coinPrice: Int
    private let canAffordCoins: Bool
    private let adAvailable: Bool
    private let onWatchAd: () -> Void
    private let onPayCoins: () -> Void
    private let onEndGame: () -> Void

    /// - Parameters:
    ///   - goalsLeft: goals not reached yet, as HUD icon asset name + how many are still needed.
    ///   - score: pass for Classic (goalsLeft empty) to show the score box instead of goals.
    ///   - coinPrice: 100 in MONETIZATION / prototype PRICE.revive.
    init(
        goalsLeft: [(icon: String, count: Int)],
        score: Int? = nil,
        coinPrice: Int = 100,
        canAffordCoins: Bool,
        adAvailable: Bool,
        onWatchAd: @escaping () -> Void,
        onPayCoins: @escaping () -> Void,
        onEndGame: @escaping () -> Void
    ) {
        self.goalsLeft = goalsLeft
        self.score = score
        self.coinPrice = coinPrice
        self.canAffordCoins = canAffordCoins
        self.adAvailable = adAvailable
        self.onWatchAd = onWatchAd
        self.onPayCoins = onPayCoins
        self.onEndGame = onEndGame
    }

    var body: some View {
        // fail.title
        Sheet(title: "No room left", signColor: .red, onClose: nil) {
            VStack(spacing: 0) {
                MayorView(.worried, size: 124)
                    .playPopIn(delay: 0.08)

                // fail.text
                PlayLead("Mayor Mittens can move a 4 by 4 patch of houses and bring an easy set.")
                    .padding(.top, 8)

                neededBox
                    .padding(.top, 16)

                if adAvailable {
                    // fail.watch + fail.watchSub
                    GlossyButton("Make room", color: .green, height: .tall, icon: "ic_ad", subtitle: "Watch an ad", badge: nil, action: onWatchAd)
                        .padding(.top, 16)
                } else {
                    PlayNoVideoLine()
                        .padding(.top, 12)
                }

                HStack(spacing: 12) {
                    // fail.coins is "Make room"; the button face shows only the price, as in the design.
                    GlossyButton("\(coinPrice)", color: .cream, height: .short, icon: "coin", subtitle: nil, badge: nil, action: payIfAffordable)
                        .disabled(!canAffordCoins)
                        .accessibilityLabel(Text("Make room, \(coinPrice) coins"))
                    // fail.give
                    GlossyButton("End game", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: onEndGame)
                }
                .padding(.top, 12)
            }
        }
    }

    private func payIfAffordable() {
        if canAffordCoins {
            onPayCoins()
        }
    }

    @ViewBuilder
    private var neededBox: some View {
        VStack(spacing: 4) {
            if goalsLeft.isEmpty, let score = score {
                // play.score
                Text("Score")
                    .font(RH.font(15, .bold))
                    .foregroundStyle(RH.inkSoft)
                Text(PlayNumber.grouped(score))
                    .font(RH.font(32, .heavy))
                    .foregroundStyle(RH.ink)
                    .monospacedDigit()
            } else {
                // fail.left
                Text("So close. Still needed:")
                    .font(RH.font(15, .bold))
                    .foregroundStyle(RH.inkSoft)
                HStack(spacing: 16) {
                    ForEach(0..<goalsLeft.count, id: \.self) { index in
                        PlayGoalChip(icon: goalsLeft[index].icon, count: goalsLeft[index].count)
                    }
                }
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RH.creamDeep)
        )
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("20 Revive offer") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        ReviveSheet(
            goalsLeft: [(icon: "cat_ginger", count: 3)],
            canAffordCoins: true,
            adAvailable: true,
            onWatchAd: {},
            onPayCoins: {},
            onEndGame: {}
        )
    }
}

#Preview("20 Revive, no video, poor") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        ReviveSheet(
            goalsLeft: [(icon: "cat_ginger", count: 2), (icon: "lantern", count: 1)],
            canAffordCoins: false,
            adAvailable: false,
            onWatchAd: {},
            onPayCoins: {},
            onEndGame: {}
        )
    }
}
#endif
