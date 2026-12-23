import SwiftUI

/// The four helpers, keyed like the save ("undo", "hint", "crane", "van").
enum HelperKind: String, CaseIterable {
    case undo
    case hint
    case crane
    case van

    /// boost.undo / boost.hint / boost.crane / boost.van
    var title: String {
        switch self {
        case .undo: return "Undo"
        case .hint: return "Hint"
        case .crane: return "Crane"
        case .van: return "New set"
        }
    }

    /// boost.undoText / hintText / craneText / vanText
    var text: String {
        switch self {
        case .undo: return "Take back your last house. Works until you place the next one."
        case .hint: return "Mayor Mittens shows a good spot for one of your houses."
        case .crane: return "Lifts away a 3 by 3 patch of houses. Cats and lanterns still count."
        case .van: return "The moving van brings three new houses."
        }
    }

    /// Sprites asset.
    var icon: String {
        switch self {
        case .undo: return "undo"
        case .hint: return "bulb"
        case .crane: return "crane"
        case .van: return "van"
        }
    }

    /// Default coin price (MONETIZATION / RowhouseRules.prices): Undo 20, Hint 30, New set 60, Crane 80.
    var defaultPrice: Int {
        switch self {
        case .undo: return 20
        case .hint: return 30
        case .crane: return 80
        case .van: return 60
        }
    }

    /// The coin price the game charges (R01 B-054): Hint from `hintCost`, Crane from `boosterCost` (the economy
    /// remote config), Undo and New set from `RowhouseRules.prices` (no remote key). Pass
    /// `services.config.values.economy`; with today's values this is 20 / 30 / 80 / 60, as before.
    func price(rules: EconomyRules) -> Int {
        switch self {
        case .hint: return rules.hintCost
        case .crane: return rules.boosterCost
        case .undo, .van: return RowhouseRules.prices[rawValue] ?? defaultPrice
        }
    }
}

/// 18_helper_sheet. Tapping a helper with 0 left: what it does, "Watch an ad for 1", "Buy 1 · 80".
struct HelperSheet: View {
    private let kind: HelperKind
    private let price: Int
    private let canAfford: Bool
    private let adAvailable: Bool
    private let onWatchAd: () -> Void
    private let onBuy: () -> Void
    private let onClose: () -> Void

    /// - Parameters:
    ///   - price: what the buy really costs; pass the same `kind.price(rules:)` the payment uses.
    ///     nil uses `kind.price(rules: EconomyRules())` (the bundled defaults: 20 / 30 / 80 / 60).
    ///   - canAfford: coins >= price. If false the buy button looks disabled and "Not enough coins" shows.
    init(
        kind: HelperKind,
        price: Int? = nil,
        canAfford: Bool,
        adAvailable: Bool,
        onWatchAd: @escaping () -> Void,
        onBuy: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.kind = kind
        self.price = price ?? kind.price(rules: EconomyRules())
        self.canAfford = canAfford
        self.adAvailable = adAvailable
        self.onWatchAd = onWatchAd
        self.onBuy = onBuy
        self.onClose = onClose
    }

    var body: some View {
        Sheet(title: kind.title, signColor: .blue, onClose: onClose) {
            VStack(spacing: 0) {
                Image(kind.icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 100, height: 100)
                    .playPopIn(delay: 0.1)
                    .accessibilityHidden(true)

                PlayLead(kind.text)
                    .padding(.top, 10)

                if adAvailable {
                    // boost.watch: says what you get (1 helper) before the tap.
                    GlossyButton("Watch an ad for 1", color: .green, height: .tall, icon: "ic_ad", subtitle: nil, badge: nil, action: onWatchAd)
                        .padding(.top, 20)
                } else {
                    PlayNoVideoLine()
                        .padding(.top, 12)
                }

                // boost.buy + " · " + price
                GlossyButton("Buy 1 · \(price)", color: .cream, height: .tall, icon: "coin", subtitle: nil, badge: nil, action: buyIfAffordable)
                    .disabled(!canAfford)
                    .accessibilityLabel(Text("Buy 1 for \(price) coins"))
                    .padding(.top, 12)

                if !canAfford {
                    // shop.poor
                    Text("Not enough coins")
                        .font(RH.sheetFont(15, .bold))
                        .foregroundStyle(RH.inkSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.top, 8)
                }
            }
        }
    }

    private func buyIfAffordable() {
        if canAfford {
            onBuy()
        }
    }
}

#if DEBUG
#Preview("18 Helper sheet, crane") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        HelperSheet(kind: .crane, canAfford: true, adAvailable: true, onWatchAd: {}, onBuy: {}, onClose: {})
    }
}

#Preview("18 Helper sheet, poor, no video") {
    ZStack {
        Color(red: 0.24, green: 0.17, blue: 0.36).ignoresSafeArea()
        HelperSheet(kind: .van, canAfford: false, adAvailable: false, onWatchAd: {}, onBuy: {}, onClose: {})
    }
}
#endif
