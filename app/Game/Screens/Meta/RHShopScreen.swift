import SwiftUI

/// 27_shop. No-Ads Pass banner, Remove Ads forever, three coin packs, free coins for an ad, six window lights.
/// Every money price is an input string from StoreKit (Product.displayPrice); nil shows "…" and disables the button.
/// Named RHShopScreen because GameKitLite's AppShell already declares ShopScreen in this target.
struct RHShopScreen: View {
    @Binding var tab: RHTab
    /// Tabs with a small red dot, for example .daily while today is not played.
    let tabDots: Set<RHTab>
    let coins: Int
    let passActive: Bool
    let removeAdsOwned: Bool
    let removeAdsPrice: String?
    let smallPackPrice: String?
    let mediumPackPrice: String?
    let largePackPrice: String?
    let ownedSkins: Set<RHSkin>
    let selectedSkin: RHSkin
    let freeCoinsAvailable: Bool
    let onCoins: () -> Void
    let onSeePass: () -> Void
    /// .removeAds, .coinsSmall, .coinsMedium or .coinsLarge.
    let onBuy: (ProductKind) -> Void
    let onFreeCoins: () -> Void
    /// Owned skin: put it in use.
    let onUseSkin: (RHSkin) -> Void
    /// Coin skin not owned yet: buy it with coins (the caller checks the balance and shows "Not enough coins").
    let onBuySkin: (RHSkin) -> Void
    /// "Try once": watch an ad, then one Classic game with this light.
    let onTrySkin: (RHSkin) -> Void
    /// False when no rewarded video is loaded: "Free coins" and "Try once" give way to "No video right now".
    let adAvailable: Bool
    /// What the coin packs pay (R01 B-054): pass `services.config.values.economy`, the same rules
    /// GameServices' `store.onCoinPurchase` pays from. The default equals today's bundled values (600 / 1,800 / 4,500).
    let economyRules: EconomyRules

    /// The light the player just tapped (Use or buy); `skin_set` is sent when the selection really becomes it.
    @State private var askedSkin: RHSkin? = nil
    @EnvironmentObject private var services: GameServices

    init(
        tab: Binding<RHTab>,
        tabDots: Set<RHTab> = [],
        coins: Int,
        passActive: Bool,
        removeAdsOwned: Bool,
        removeAdsPrice: String?,
        smallPackPrice: String?,
        mediumPackPrice: String?,
        largePackPrice: String?,
        ownedSkins: Set<RHSkin>,
        selectedSkin: RHSkin,
        freeCoinsAvailable: Bool = true,
        onCoins: @escaping () -> Void,
        onSeePass: @escaping () -> Void,
        onBuy: @escaping (ProductKind) -> Void,
        onFreeCoins: @escaping () -> Void,
        onUseSkin: @escaping (RHSkin) -> Void,
        onBuySkin: @escaping (RHSkin) -> Void,
        onTrySkin: @escaping (RHSkin) -> Void,
        adAvailable: Bool = true,
        economyRules: EconomyRules = EconomyRules()
    ) {
        self._tab = tab
        self.tabDots = tabDots
        self.coins = coins
        self.passActive = passActive
        self.removeAdsOwned = removeAdsOwned
        self.removeAdsPrice = removeAdsPrice
        self.smallPackPrice = smallPackPrice
        self.mediumPackPrice = mediumPackPrice
        self.largePackPrice = largePackPrice
        self.ownedSkins = ownedSkins
        self.selectedSkin = selectedSkin
        self.freeCoinsAvailable = freeCoinsAvailable
        self.onCoins = onCoins
        self.onSeePass = onSeePass
        self.onBuy = onBuy
        self.onFreeCoins = onFreeCoins
        self.onUseSkin = onUseSkin
        self.onBuySkin = onBuySkin
        self.onTrySkin = onTrySkin
        self.adAvailable = adAvailable
        self.economyRules = economyRules
    }

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    var body: some View {
        ZStack {
            MetaBackdrop(image: "bg_home_3_day", dim: 0.45, tint: RH.bg)

            VStack(spacing: 0) {
                MetaHeader(title: "Shop", coins: coins, onCoins: onCoins, bunting: true) // shop.title

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        passBanner
                        if !(removeAdsOwned || passActive) {
                            removeAdsRow
                        }

                        MetaSectionTitle(title: "Coins") // shop.coins
                            .padding(.top, 4)
                        LazyVGrid(columns: columns, spacing: 12) {
                            CoinPackTile(image: "coins_s", amount: economyRules.coinPackSmall, name: "Purse", price: smallPackPrice, popular: false) { // shop.pack1
                                onBuy(.coinsSmall)
                            }
                            CoinPackTile(image: "coins_m", amount: economyRules.coinPackMedium, name: "Jar", price: mediumPackPrice, popular: true) { // shop.pack2
                                onBuy(.coinsMedium)
                            }
                            CoinPackTile(image: "coins_l", amount: economyRules.coinPackLarge, name: "Chest", price: largePackPrice, popular: false) { // shop.pack3
                                onBuy(.coinsLarge)
                            }
                        }
                        .padding(.top, 2)

                        if adAvailable {
                            freeCoinsRow
                                .padding(.top, 6)
                        } else {
                            PlayNoVideoLine()
                                .rhCard(radius: 22)
                                .padding(.top, 6)
                        }

                        MetaSectionTitle(title: "Window lights", subtitle: "Change the glow of every window") // shop.lights, shop.lightsSub
                            .padding(.top, 4)
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(RHSkin.allCases) { (skin: RHSkin) in
                                SkinTile(
                                    skin: skin,
                                    owned: isOwned(skin),
                                    inUse: skin == selectedSkin,
                                    onUse: {
                                        askedSkin = skin
                                        onUseSkin(skin)
                                    },
                                    onBuy: {
                                        askedSkin = skin
                                        onBuySkin(skin)
                                    },
                                    onPass: onSeePass,
                                    onTry: { onTrySkin(skin) },
                                    adAvailable: adAvailable
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 24)
                    // B-017: reading texts grow with Dynamic Type, capped like the sheets so the tiles keep their shape.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            RHTabBar(selection: $tab, dots: tabDots)
        }
        .onChange(of: selectedSkin) { _, newSkin in
            // B-053: skin_set once the light the player picked here is really in use (not on a failed buy,
            // not when a pass light falls back on its own).
            guard let asked = askedSkin, asked == newSkin else { return }
            askedSkin = nil
            services.analytics.log(.custom(name: "skin_set", params: ["skin": newSkin.rawValue]))
        }
    }

    private func isOwned(_ skin: RHSkin) -> Bool {
        if skin == .candle { return true }
        if skin.isPassOnly && passActive { return true }
        return ownedSkins.contains(skin)
    }

    // MARK: Parts

    private var passBanner: some View {
        Button(action: onSeePass) {
            HStack(alignment: .center, spacing: 8) {
                Image("crown")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("No-Ads Pass") // shop.pass
                        .font(RH.font(22, .heavy))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(passActive ? "Your pass is active" : "No forced ads, daily hints and coins") // pass.active, shop.passSub
                        .font(RH.sheetFont(14, .bold))
                        .foregroundColor(RH.hex("#F1E6FF"))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text("See the pass") // shop.see
                    .font(RH.font(15, .heavy))
                    .foregroundColor(RH.hex("#40220A"))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .background(
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(RH.hex("#C97708"))
                                .offset(y: 4)
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(LinearGradient(colors: [RH.hex("#FFD15C"), RH.hex("#FFAC1F")], startPoint: .top, endPoint: .bottom))
                        }
                    )
                    .fixedSize()
            }
            .padding(.leading, 10)
            .padding(.trailing, 12)
            .padding(.vertical, 9)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(RH.hex("#1F1440"))
                        .offset(y: 5)
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(LinearGradient(colors: [RH.hex("#5B4796"), RH.hex("#33245F")], startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(RH.hex("#FFD678").opacity(0.65), lineWidth: 2)
                }
            )
        }
        .buttonStyle(.plain)
    }

    private var removeAdsRow: some View {
        HStack(alignment: .center, spacing: 10) {
            Image("noads")
                .resizable()
                .scaledToFit()
                .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text("Remove Ads forever") // shop.forever
                    .font(RH.sheetFont(18, .heavy))
                    .foregroundColor(RH.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("One payment. Ads you choose to watch stay.") // shop.foreverSub
                    .font(RH.sheetFont(14, .bold))
                    .foregroundColor(RH.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            GlossyButton(removeAdsPrice ?? "…", color: .green, height: .short, icon: nil, subtitle: nil, badge: nil) {
                onBuy(.removeAds)
            }
            .frame(width: 90)
            .disabled(removeAdsPrice == nil)
        }
        .padding(12)
        .rhCard(radius: 22)
    }

    private var freeCoinsRow: some View {
        Button(action: onFreeCoins) {
            HStack(alignment: .center, spacing: 12) {
                Image("ic_ad")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Free coins") // shop.free
                        .font(RH.sheetFont(21, .heavy))
                        .foregroundColor(RH.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("Watch an ad") // shop.freeSub
                        .font(RH.sheetFont(15, .bold))
                        .foregroundColor(RH.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                Image("coin")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                Text("+\(RowhouseRules.freeCoins)")
                    .font(RH.font(22, .heavy))
                    .foregroundColor(RH.ink)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .rhCard(radius: 22)
            .opacity(freeCoinsAvailable ? 1.0 : 0.55)
        }
        .buttonStyle(.plain)
        .disabled(!freeCoinsAvailable)
    }
}

struct CoinPackTile: View {
    let image: String
    let amount: Int
    let name: String
    let price: String?
    let popular: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 2) {
            Image(image)
                .resizable()
                .scaledToFit()
                .frame(height: 60)
                .frame(maxWidth: .infinity)
                .padding(.top, 6)
            Text(MetaFormat.number(amount))
                .font(RH.font(23, .heavy))
                .foregroundColor(RH.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.top, 0)
            Text(name)
                .font(RH.sheetFont(15, .bold))
                .foregroundColor(RH.inkSoft)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            GlossyButton(price ?? "…", color: .green, height: .short, icon: nil, subtitle: nil, badge: nil, action: action)
                .disabled(price == nil)
                .padding(.top, 8)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .rhCard(radius: 20)
        .overlay(alignment: .top) {
            if popular {
                Text("Popular") // shop.popular
                    .font(RH.font(13, .heavy))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(RH.hex("#AD2A30")))
                    .overlay(Capsule().stroke(RH.cream, lineWidth: 2))
                    .offset(y: -11)
            }
        }
    }
}

struct SkinTile: View {
    let skin: RHSkin
    let owned: Bool
    let inUse: Bool
    let onUse: () -> Void
    let onBuy: () -> Void
    let onPass: () -> Void
    let onTry: () -> Void
    /// False: no "Try once" link (no video to watch).
    var adAvailable: Bool = true

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle()
                    .fill(RH.hex(skin.glowHex).opacity(0.55))
                    .frame(width: 92, height: 92)
                    .blur(radius: 14)
                Image(skin.previewImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 76, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .frame(height: 84)

            Text(skin.title) // skin.*
                .font(RH.sheetFont(15, .heavy))
                .foregroundColor(RH.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(minHeight: 36)

            actionButton

            if !owned && adAvailable {
                Button(action: onTry) {
                    Text("Try once") // shop.try
                        .font(RH.font(14, .bold))
                        .underline()
                        .foregroundColor(RH.hex("#1B6D45"))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Watch an ad") // shop.tryAd
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .rhCard(radius: 20)
    }

    @ViewBuilder
    private var actionButton: some View {
        if inUse {
            GlossyButton("In use", color: .cream, height: .short, icon: nil, subtitle: nil, badge: nil, action: {}) // shop.inUse
                .disabled(true)
        } else if owned {
            GlossyButton("Use", color: .blue, height: .short, icon: nil, subtitle: nil, badge: nil, action: onUse) // shop.use
        } else if let price = skin.coinPrice {
            GlossyButton(MetaFormat.number(price), color: .primary, height: .short, icon: "coin", subtitle: nil, badge: nil, action: onBuy)
        } else {
            GlossyButton("Pass", color: .plum, height: .short, icon: "crown", subtitle: nil, badge: nil, action: onPass) // shop.passOnly
        }
    }
}

#if DEBUG
private struct ShopPreviewHost: View {
    @State var tab: RHTab = .shop
    var adAvailable: Bool = true

    var body: some View {
        RHShopScreen(
            tab: $tab,
            coins: 640,
            passActive: false,
            removeAdsOwned: false,
            removeAdsPrice: "€7.99",
            smallPackPrice: "€1.99",
            mediumPackPrice: "€4.99",
            largePackPrice: "€9.99",
            ownedSkins: [.candle, .moon],
            selectedSkin: .candle,
            onCoins: {},
            onSeePass: {},
            onBuy: { _ in },
            onFreeCoins: {},
            onUseSkin: { _ in },
            onBuySkin: { _ in },
            onTrySkin: { _ in },
            adAvailable: adAvailable
        )
    }
}

#Preview("Shop") {
    ShopPreviewHost()
}

#Preview("Shop, no video") {
    ShopPreviewHost(adAvailable: false)
}
#endif
