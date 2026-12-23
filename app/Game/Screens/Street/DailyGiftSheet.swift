import SwiftUI

/// 31_daily_gift: once a day from the gift on the Street.
/// `amount` is the plain gift (50, or 100 with the pass); the ad doubles it.
struct DailyGiftSheet: View {
    let amount: Int
    let onWatchAd: () -> Void
    let onTake: () -> Void
    let onClose: () -> Void
    /// False when no rewarded video is loaded: the ad button gives way to "No video right now".
    let adAvailable: Bool

    init(amount: Int, onWatchAd: @escaping () -> Void, onTake: @escaping () -> Void, onClose: @escaping () -> Void, adAvailable: Bool = true) {
        self.amount = amount
        self.adAvailable = adAvailable
        self.onWatchAd = onWatchAd
        self.onTake = onTake
        self.onClose = onClose
    }

    /// Today's plain gift, the one number both this sheet and the payment use (R01 B-054).
    /// `nextGiftCoins` is `Economy.nextGiftCoins` read BEFORE `claimDailyGift()` (claiming moves to the next day's entry);
    /// with the pass the gift is at least `rules.passDailyCoins`.
    /// Today's values: 50, or 100 with the pass — as before.
    static func coins(nextGiftCoins: Int, rules: EconomyRules, hasPass: Bool) -> Int {
        if hasPass {
            return max(nextGiftCoins, rules.passDailyCoins)
        }
        return nextGiftCoins
    }

    var body: some View {
        // gift.title
        Sheet(title: "Daily gift", signColor: .green, onClose: onClose) {
            VStack(spacing: 0) {
                Image("gift")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 136)
                    .padding(.top, 6)
                    .accessibilityHidden(true)
                // gift.text
                Text("The baker left something on your step.")
                    .font(RH.sheetFont(17, .semibold))
                    .foregroundStyle(RH.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 20)
                    .padding(.bottom, 20)
                VStack(spacing: 12) {
                    if adAvailable {
                        // gift.double
                        GlossyButton("Watch an ad for \(amount * 2)",
                                     color: .green,
                                     height: .tall,
                                     icon: "ic_ad",
                                     subtitle: nil,
                                     badge: nil,
                                     action: onWatchAd)
                    } else {
                        PlayNoVideoLine()
                    }
                    // gift.take
                    GlossyButton("Take \(amount) coins",
                                 color: .cream,
                                 height: .tall,
                                 icon: nil,
                                 subtitle: nil,
                                 badge: nil,
                                 action: onTake)
                }
            }
        }
    }
}

#if DEBUG
#Preview("Daily gift") {
    DailyGiftSheet(amount: 50, onWatchAd: {}, onTake: {}, onClose: {})
}

#Preview("Daily gift, no video") {
    DailyGiftSheet(amount: 50, onWatchAd: {}, onTake: {}, onClose: {}, adAvailable: false)
}
#endif
