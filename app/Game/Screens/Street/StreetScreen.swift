import SwiftUI

/// Everything the Street screen shows. Plain values; the app shell fills it from the save.
struct StreetModel: Equatable {
    var coins: Int = 0
    /// The next level to play (1...300; 301 once everything is built).
    var currentLevel: Int = 1
    /// Stars per finished level.
    var stars: [Int: Int] = [:]
    var classicBest: Int = 0
    var dailyStreak: Int = 0
    var dailyDoneToday: Bool = false
    var giftAvailable: Bool = true
    var hasPass: Bool = false
    /// Window light id: candle, moon, rose, mint, aurora or glass.
    var skin: String = "candle"
    var isNight: Bool = false
    /// False when no rewarded video is loaded; the daily gift sheet then hides its ad button.
    var adAvailable: Bool = true
    /// The gift's ad is on its way: the sheet takes no other tap (R01 B-009).
    var isGiftBusy: Bool = false
    /// All 300 houses stand.
    var isFinished: Bool { return currentLevel > RowhouseStreet.plotCount }

    /// Daily gift: 50 coins, 100 with the pass (ui.js COINS.gift / passGift). The ad doubles it.
    /// The shell sets it from DailyGiftSheet.coins, the same function the payment uses (R01 B-054).
    var giftAmount: Int = 50
}

/// 05_street: the home street. Values in, closures out.
struct StreetScreen: View {
    let model: StreetModel
    @Binding var tab: RHTab
    let cardFor: (Int) -> LevelCardModel
    let onPlayLevel: (Int) -> Void
    let onClassic: () -> Void
    let onDaily: () -> Void
    let onSettings: () -> Void
    let onShop: () -> Void
    let onPass: () -> Void
    let onGiftTake: () -> Void
    let onGiftWatchAd: () -> Void
    /// The shell's Settings sheet is open: its own sign takes the place of the street sign (R01 B-036, 375 x 667).
    let hidesStreetSign: Bool
    /// The gift sheet or a level card is open (or closed again): no app-open ad over them (R03 B-058).
    let onSheetOpenChange: (Bool) -> Void

    @State private var worldInView: Int
    @State private var cardLevel: Int? = nil
    @State private var showGift: Bool = false

    init(model: StreetModel,
         tab: Binding<RHTab>,
         cardFor: @escaping (Int) -> LevelCardModel,
         onPlayLevel: @escaping (Int) -> Void,
         onClassic: @escaping () -> Void,
         onDaily: @escaping () -> Void,
         onSettings: @escaping () -> Void,
         onShop: @escaping () -> Void,
         onPass: @escaping () -> Void,
         onGiftTake: @escaping () -> Void,
         onGiftWatchAd: @escaping () -> Void,
         hidesStreetSign: Bool = false,
         onSheetOpenChange: @escaping (Bool) -> Void = { _ in }) {
        self.model = model
        self.onSheetOpenChange = onSheetOpenChange
        self.hidesStreetSign = hidesStreetSign
        self._tab = tab
        self.cardFor = cardFor
        self.onPlayLevel = onPlayLevel
        self.onClassic = onClassic
        self.onDaily = onDaily
        self.onSettings = onSettings
        self.onShop = onShop
        self.onPass = onPass
        self.onGiftTake = onGiftTake
        self.onGiftWatchAd = onGiftWatchAd
        let start: Int = min(RowhouseStreet.plotCount, max(1, model.currentLevel))
        self._worldInView = State(initialValue: RowhouseStreet.world(of: start))
    }

    private var playLevel: Int { return min(RowhouseStreet.plotCount, max(1, model.currentLevel)) }
    private var isHard: Bool { return playLevel % 10 == 0 }
    /// Red dot on Daily until today's board is done.
    private var tabDots: Set<RHTab> {
        var dots: Set<RHTab> = []
        if !model.dailyDoneToday { dots.insert(.daily) }
        return dots
    }

    var body: some View {
        ZStack {
            StreetBackdrop(world: worldInView, isNight: model.isNight)

            GeometryReader { geo in
                streetLayer(size: geo.size)
            }
            .ignoresSafeArea()

            hud

            if let level = cardLevel {
                LevelCardSheet(model: cardFor(level),
                               onPlay: {
                                   cardLevel = nil
                                   onPlayLevel(level)
                               },
                               onClose: { cardLevel = nil })
                    .transition(.opacity)
                    .zIndex(10)
            }

            if showGift {
                DailyGiftSheet(amount: model.giftAmount,
                               onWatchAd: { onGiftWatchAd() },
                               onTake: {
                                   showGift = false
                                   onGiftTake()
                               },
                               onClose: { showGift = false },
                               adAvailable: model.adAvailable)
                    .disabled(model.isGiftBusy)
                    .transition(.opacity)
                    .zIndex(11)
            }
        }
        .animation(.easeOut(duration: 0.2), value: cardLevel)
        .animation(.easeOut(duration: 0.2), value: showGift)
        .onChange(of: model.giftAvailable) { _, available in
            // The shell grants the gift (also after the ad) and clears giftAvailable; the sheet goes with it.
            if !available { showGift = false }
        }
        .onChange(of: cardLevel != nil || showGift, initial: true) { _, open in
            onSheetOpenChange(open)
        }
        .onDisappear { onSheetOpenChange(false) }
    }

    // MARK: - Street strip

    private func streetLayer(size: CGSize) -> some View {
        let h: CGFloat = size.height
        let tile: CGFloat = CGFloat(RowhouseStreet.tileSize(screenHeight: Double(h)))
        let ground: CGFloat = (h * 0.56).rounded() + 8
        let up: CGFloat = StreetPlotView.above(tile: tile)
        let stripHeight: CGFloat = up + StreetPlotView.below
        return ZStack(alignment: .topLeading) {
            StreetPavement()
                .frame(width: size.width, height: 34)
                .offset(y: ground - 2)
                .allowsHitTesting(false)
            StreetStrip(currentLevel: model.currentLevel,
                        stars: model.stars,
                        skin: model.skin,
                        tile: tile,
                        leadPad: (size.width * 0.42).rounded(),
                        onTapPlot: { id in
                            if id <= model.currentLevel { cardLevel = id }
                        },
                        onWorld: { world in
                            if world != worldInView {
                                withAnimation(.easeInOut(duration: 0.35)) { worldInView = world }
                            }
                        })
                .frame(width: size.width, height: stripHeight)
                .offset(y: ground - up)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // MARK: - HUD

    private var hud: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                topBar
                streetName
                    .padding(.top, 56)
                    .opacity(hidesStreetSign ? 0 : 1)
                    .accessibilityHidden(hidesStreetSign)
                HStack {
                    Spacer()
                    sideColumn
                }
                .padding(.trailing, 12)
                .padding(.top, 58)
            }
            Spacer(minLength: 0)
            lowButtons
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            RHTabBar(selection: $tab, dots: tabDots)
        }
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            // Coin pill: its plus opens the shop.
            Pill(icon: "coin", text: RowhouseStreet.grouped(model.coins), onPlus: { onShop() })
                .accessibilityIdentifier("coins")
            Spacer()
            RHRoundButton(icon: "ic_gear", fallback: "gearshape.fill", size: 46, square: true, action: onSettings)
                .accessibilityLabel("Settings") // set.title
                .accessibilityIdentifier("settings")
        }
        .padding(.horizontal, 12)
        .padding(.top, 2)
    }

    private var streetName: some View {
        let built: Int = RowhouseStreet.built(world: worldInView, currentLevel: model.currentLevel)
        return VStack(spacing: 9) {
            StreetSign(RowhouseStreet.worldName(worldInView), color: .blue, size: 23)
            StreetProgressBar(built: built)
        }
        .allowsHitTesting(false)
    }

    private var sideColumn: some View {
        VStack(spacing: 12) {
            SideButton(image: "crown", title: "No-Ads Pass", action: onPass)          // pass.title
            if model.giftAvailable {
                SideButton(image: "gift", title: "Daily gift", action: { showGift = true }) // home.gift
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: model.giftAvailable)
    }

    private var lowButtons: some View {
        VStack(spacing: 10) {
            // home.level + home.hard
            if model.isFinished {
                // R01 B-014: nothing new to build. Classic goes on for ever, every house can be tapped for its stars.
                GlossyButton("Play Classic",
                             color: .primary,
                             height: .hero,
                             icon: "ic_play",
                             subtitle: "All \(RowhouseStreet.plotCount) houses are built",
                             badge: nil,
                             action: onClassic)
            } else {
                GlossyButton("Level \(playLevel)",
                             color: isHard ? .red : .primary,
                             height: .hero,
                             icon: "ic_play",
                             subtitle: isHard ? "Hard" : nil,
                             badge: nil,
                             action: { onPlayLevel(playLevel) })
            }
            HStack(spacing: 12) {
                // home.classic + home.classicSub / home.classicNew
                StreetModeCard(title: "Classic",
                               subtitle: model.classicBest > 0 ? "Best \(RowhouseStreet.grouped(model.classicBest))" : "Play for hours",
                               icon: "endless",
                               color: .blue,
                               action: onClassic)
                // home.daily + home.dailyDone / home.dailySub / home.dailyNew
                StreetModeCard(title: "Daily Block",
                               subtitle: dailySubtitle,
                               icon: "calendar",
                               color: .cream,
                               tint: RH.hex("#5B3A8E"), // violet words on cream, as 05_street.png
                               action: onDaily)
            }
        }
    }

    private var dailySubtitle: String {
        if model.dailyDoneToday { return "Done for today" }
        if model.dailyStreak > 1 { return "\(model.dailyStreak) day streak" }
        return "New board today"
    }
}

// MARK: - Pieces

/// The scrolling row of 300 plots. Starts centred on the current plot and reports the street in view.
private struct StreetStrip: View {
    let currentLevel: Int
    let stars: [Int: Int]
    let skin: String
    let tile: CGFloat
    let leadPad: CGFloat
    let onTapPlot: (Int) -> Void
    let onWorld: (Int) -> Void

    @State private var centred: Int? = nil

    private var target: Int { return min(RowhouseStreet.plotCount, max(1, currentLevel)) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 0) {
                    Color.clear.frame(width: leadPad, height: 1)
                    ForEach(RowhouseStreet.plotIDs, id: \.self) { id in
                        StreetPlotView(id: id,
                                       tile: tile,
                                       currentLevel: currentLevel,
                                       stars: stars[id] ?? 0,
                                       skin: skin)
                            .zIndex(id == currentLevel + 1 ? 1 : 0)
                            .onTapGesture { onTapPlot(id) }
                            .id(id)
                    }
                    Color.clear.frame(width: tile * 3, height: 1)
                }
                .scrollTargetLayout()
            }
            .scrollPosition(id: $centred, anchor: .center)
            .onAppear {
                let id: Int = target
                proxy.scrollTo(id, anchor: .center)
                if centred == nil { centred = id }
            }
            .onChange(of: currentLevel) { _, _ in
                let id: Int = target
                withAnimation(.easeInOut(duration: 0.6)) {
                    proxy.scrollTo(id, anchor: .center)
                }
            }
            .onChange(of: centred) { _, newValue in
                if let id = newValue { onWorld(RowhouseStreet.world(of: id)) }
            }
        }
    }
}

/// Full-screen bg_home_<world>_<day|night>, placed so its painted street line meets the plots.
private struct StreetBackdrop: View {
    let world: Int
    let isNight: Bool

    /// The art is 440 x 952 pt with its ground line at 56.2% of the height.
    private static let aspect: CGFloat = 952.0 / 440.0
    private static let groundInArt: CGFloat = 0.562

    var body: some View {
        GeometryReader { geo in
            let W: CGFloat = geo.size.width
            let H: CGFloat = geo.size.height
            let fillHeight: Bool = H / max(1, W) > StreetBackdrop.aspect
            let h: CGFloat = fillHeight ? H : W * StreetBackdrop.aspect
            let w: CGFloat = fillHeight ? H / StreetBackdrop.aspect : W
            let wanted: CGFloat = H * 0.56 - StreetBackdrop.groundInArt * h
            let top: CGFloat = min(0, max(H - h, wanted))
            let name: String = "bg_home_\(world)_\(isNight ? "night" : "day")"
            ZStack {
                Image(name)
                    .resizable()
                    .frame(width: w, height: h)
                    .position(x: W / 2, y: top + h / 2)
                    .id(name)
                    .transition(.opacity)
            }
            .frame(width: W, height: H)
            .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// street.js pavement strip under the plots (static; the joints scroll with each plot).
private struct StreetPavement: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(streetRGB(25, 12, 50, 0.35)).frame(height: 7).offset(y: 3)
            Rectangle()
                .fill(LinearGradient(colors: [streetRGB(243, 220, 200), streetRGB(196, 154, 156)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 27)
            Rectangle().fill(Color.white.opacity(0.55)).frame(height: 1.5)
            Rectangle().fill(streetRGB(110, 60, 90, 0.28)).frame(height: 1.2).offset(y: 13)
            Rectangle().fill(streetRGB(123, 90, 120)).frame(height: 7).offset(y: 27)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// "N of 50 houses built" bar under the street sign (ui.js / style.css #home .prog).
private struct StreetProgressBar: View {
    let built: Int

    var body: some View {
        let width: CGFloat = 210
        let fillWidth: CGFloat = max(16, (width - 6) * CGFloat(built) / 50)
        ZStack(alignment: .leading) {
            Capsule().fill(streetRGB(43, 31, 71, 0.82))
            Capsule().strokeBorder(streetRGB(255, 232, 205, 0.35), lineWidth: 2)
            if built > 0 {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [streetRGB(255, 226, 122), streetRGB(255, 172, 31)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: fillWidth, height: 16)
                    .padding(.leading, 3)
            }
            Text("\(built) of 50 houses built") // home.built
                .font(RH.font(13, .bold))
                .foregroundStyle(Color.white)
                .shadow(color: streetRGB(43, 31, 71), radius: 1.5, x: 0, y: 1)
                .frame(width: width, height: 22)
        }
        .frame(width: width, height: 22)
    }
}

/// No-Ads Pass and Daily gift buttons on the right edge.
private struct SideButton: View {
    let image: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: -6) {
                Image(image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 52, height: 52)
                    .shadow(color: streetRGB(20, 8, 40, 0.35), radius: 4, x: 0, y: 5)
                Text(title)
                    .font(RH.font(13, .heavy))
                    .foregroundStyle(Color.white)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .shadow(color: streetRGB(43, 31, 71), radius: 2, x: 0, y: 1)
                    .frame(width: 64)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Classic / Daily Block cards under the Level button (style.css #home .mode): picture left,
/// title and subtitle stacked to its right, on the same glossy body as GlossyButton.
private struct StreetModeCard: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: RHButtonColor
    /// Text colour instead of the palette's, when set.
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RHIcon(icon)
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(RH.font(22, .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(subtitle)
                        .font(RH.font(16, .bold))
                        .opacity(0.95)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundStyle(tint ?? RH.button(color).text)
            }
        }
        .buttonStyle(StreetModeCardStyle(palette: RH.button(color)))
        .accessibilityLabel("\(title), \(subtitle)")
    }
}

/// The GlossyButton body (gradient, sheen, top rim, 5 pt lip, press-down) at 72 pt with radius 20.
private struct StreetModeCardStyle: ButtonStyle {
    let palette: RHButtonPalette

    func makeBody(configuration: Configuration) -> some View {
        let pressed: Bool = configuration.isPressed
        let height: CGFloat = 72
        let radius: CGFloat = 20
        let lip: CGFloat = 5
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return configuration.label
            .foregroundStyle(palette.text)
            .padding(.horizontal, 8)
            .padding(.top, 2)
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(
                shape.fill(LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom))
            )
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(0.32))
                    .frame(height: 8)
                    .padding(.horizontal, radius * 0.8)
                    .padding(.top, 4)
                    .allowsHitTesting(false)
            }
            .overlay(
                shape
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.65), Color.white.opacity(0)],
                                       startPoint: .top, endPoint: .center),
                        lineWidth: 2)
                    .allowsHitTesting(false)
            )
            .offset(y: pressed ? lip : 0)
            .background(shape.fill(palette.lip).offset(y: lip))
            .padding(.bottom, lip)
            .compositingGroup()
            .shadow(color: RH.bg.opacity(pressed ? 0.22 : 0.34),
                    radius: pressed ? 3 : 9,
                    x: 0,
                    y: pressed ? 3 : 10)
            .scaleEffect(pressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.09), value: pressed)
            .contentShape(Rectangle())
    }
}

#if DEBUG
#Preview("Street, level 24") {
    StreetPreviewHost()
}

private struct StreetPreviewHost: View {
    @State private var tab: RHTab = .street
    @State private var model: StreetModel = StreetModel(
        coins: 640,
        currentLevel: 24,
        stars: [1: 3, 2: 3, 3: 2, 4: 3, 5: 1, 6: 3, 7: 2, 8: 3, 9: 3, 10: 3, 11: 2, 12: 3, 13: 3, 14: 1,
                15: 3, 16: 2, 17: 3, 18: 3, 19: 2, 20: 3, 21: 1, 22: 2, 23: 3],
        classicBest: 12430,
        dailyStreak: 3,
        dailyDoneToday: false,
        giftAvailable: true,
        hasPass: false,
        skin: "candle",
        isNight: false)

    var body: some View {
        StreetScreen(model: model,
                     tab: $tab,
                     cardFor: { id in
                         LevelCardModel(level: id,
                                        stars: model.stars[id] ?? 0,
                                        goals: [RowhouseGoal(t: "cat", k: 0, need: 6, got: 0)],
                                        isHard: id % 10 == 0,
                                        isReplay: id < model.currentLevel)
                     },
                     onPlayLevel: { _ in },
                     onClassic: {},
                     onDaily: {},
                     onSettings: {},
                     onShop: {},
                     onPass: {},
                     onGiftTake: { model.giftAvailable = false; model.coins += model.giftAmount },
                     onGiftWatchAd: { model.giftAvailable = false; model.coins += model.giftAmount * 2 })
    }
}
#endif
