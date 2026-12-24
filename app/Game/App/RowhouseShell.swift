import StoreKit
import UIKit
import SwiftUI

/// Rowhouse's app shell: GameKitLite's AppShell with the real screens. Same services setup, same environment
/// objects, same start() and scenePhase forwarding, same paywall logging.
/// Routes: splash > onboarding (first start only) > tabs > play.
/// The consent questions never come during onboarding: the kit asks after level 3 (askConsentIfDue).
struct RowhouseShell: View {
    private enum Route {
        case splash
        /// The three played onboarding boards. Once, on the first start; Settings "How to play" shows them again.
        case onboarding
        case tabs
        /// "Start again" from pause: an empty screen until the old board is gone, then the new deal.
        case restart(PlaySession)
        case play(PlaySession)
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var route: Route = .splash
    @State private var tab: RHTab = .street
    #if DEBUG
    @State private var previewSheetDone = false
    #endif
    @State private var showsSettings = false
    @State private var showsHowToPlay = false
    @State private var showsPass = false
    /// The Street's gift sheet or level card is open (R03 B-058).
    @State private var streetSheetOpen = false
    @State private var passPlan: RHPassPlan = .yearly
    @State private var isBusy = false
    @State private var note: String?
    @State private var noteToken = 0
    @State private var isRestoring = false
    /// Goes up at midnight, so gift, Daily dot and streak are worked out again (R01 B-052).
    @State private var dayTick = 0

    private let services: GameServices
    @ObservedObject private var save: SaveStore
    @ObservedObject private var store: Store
    @ObservedObject private var director: AdDirector
    @ObservedObject private var consent: ConsentManager

    private let levelCount = RowhouseStreet.plotCount

    init(services: GameServices) {
        self.services = services
        _save = ObservedObject(wrappedValue: services.save)
        _store = ObservedObject(wrappedValue: services.store)
        _director = ObservedObject(wrappedValue: services.director)
        _consent = ObservedObject(wrappedValue: services.consent)
        #if DEBUG
        // -preview -screen <name> only (PreviewRouter): start on the screen of the picture.
        if let launch = PreviewRouter.launch {
            switch launch.start {
            case .splash: _route = State(initialValue: .splash)
            case .onboarding: _route = State(initialValue: .onboarding)
            case .tabs(let first):
                _route = State(initialValue: .tabs)
                _tab = State(initialValue: first)
            case .play(let session): _route = State(initialValue: .play(session))
            }
            _showsSettings = State(initialValue: launch.showsSettings)
            if let plan = launch.pass { _passPlan = State(initialValue: plan) }
        }
        #endif
    }

    var body: some View {
        ZStack {
            RH.bg.ignoresSafeArea()
            screen
            #if DEBUG
            if isTabsRoute, !previewSheetDone, let sheet = PreviewRouter.launch?.sheet {
                // R02 N-R02-5: the preview level card plays the level for real (test09's replay), and once used
                // it does not come back over the Street after the level.
                PreviewSheetLayer(sheet: sheet, onPlayLevel: { level in
                    previewSheetDone = true
                    playLevel(level)
                }, onDone: { previewSheetDone = true })
                    .zIndex(15)
            }
            #endif
            if showsSettings {
                settingsSheet
                    .zIndex(20)
            }
            RowhouseToastLayer(text: note)
                .zIndex(30)
            #if DEBUG
            if isPreviewMode && director.isShowingAd {
                AdPlaceholderView(isRewarded: false, onClose: {})
                    .zIndex(40)
            }
            #endif
        }
        .environment(\.theme, services.theme)
        .environmentObject(services)
        .environmentObject(services.economy)
        .environmentObject(services.store)
        .environmentObject(services.director)
        .environmentObject(services.consent)
        .environmentObject(services.save)
        .fullScreenCover(isPresented: $showsPass) {
            passScreen
                .statusBarHidden()
        }
        .fullScreenCover(isPresented: $showsHowToPlay) {
            howToPlayCover
                .statusBarHidden()
        }
        .task {
            // Before start(): start() plans the reminders with these texts.
            services.notifications.title = RHText.string("notify.title")
            services.notifications.body = RHText.string("notify.body")
            #if DEBUG
            if PreviewRouter.launch?.pass != nil { showsPass = true }
            #endif
            await services.start()
        }
        .onChange(of: scenePhase) { _, newPhase in
            services.scenePhaseChanged(to: newPhase)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            dayTick += 1
        }
        // App-open ads never come while a board (or the onboarding board) is on screen. Driven by the route,
        // not by the play screen's onAppear/onDisappear: "Next" swaps two play screens in no promised order.
        .onChange(of: isInGameRoute, initial: true) { _, inGame in
            director.isInGame = inGame
        }
    }

    /// Onboarding, "How to play", a board, or the short empty screen of "Start again".
    private var isInGameRoute: Bool {
        // Also no app-open ad over the pass screen or the settings (R01 B-058).
        if showsHowToPlay || showsPass || showsSettings { return true }
        // R03 B-058: nor over the Street's daily gift sheet or a level card.
        if streetSheetOpen, case .tabs = route, tab == .street { return true }
        switch route {
        case .onboarding, .restart, .play:
            return true
        case .splash, .tabs:
            return false
        }
    }

    // The pass holder's 100 coins a day are the daily gift itself (StreetModel.giftAmount), as in the prototype.
    // Paying them here too gave them twice (R01 B-008).

    /// A rewarded button is offered only when an ad can really come.
    private var canWatchRewarded: Bool {
        return services.config.values.ads.rewardedEnabled && (director.isRewardedReady || consent.canAskFirst)
    }

    private var isTabsRoute: Bool {
        if case .tabs = route { return true }
        return false
    }

    /// -preview -screen splash keeps the splash on screen (PreviewRouter).
    private var holdsPreviewSplash: Bool {
        #if DEBUG
        return PreviewRouter.holdsSplash
        #else
        return false
        #endif
    }

    /// -preview -screen onboarding2 / onboarding3 (PreviewRouter); 1 otherwise.
    private var previewOnboardingStep: Int {
        #if DEBUG
        return PreviewRouter.onboardingStep
        #else
        return 1
        #endif
    }

    private var isPreviewMode: Bool {
        return ProcessInfo.processInfo.arguments.contains("-preview")
    }

    // MARK: Routes

    @ViewBuilder
    private var screen: some View {
        switch route {
        case .splash:
            RHSplashScreen(onDone: {
                if holdsPreviewSplash { return }
                route = needsOnboarding ? .onboarding : .tabs
            })
        case .onboarding:
            OnboardingView(onFinish: {
                finishOnboarding()
                tab = .street
                route = .tabs
            }, step: previewOnboardingStep)
        case .tabs:
            // The world's sky stays behind every tab, so a tab change never shows one frame of plain purple
            // while the next screen's picture comes up (R01 B-029).
            ZStack {
                RH.sky(world: tabWorld, night: isNightNow)
                    .ignoresSafeArea()
                tabScreen
            }
                .onAppear {
                    #if DEBUG
                    ReviewTools.menuScreen = tab.rawValue
                    #endif
                }
                #if DEBUG
                // R01 review tooling: the [PERF] line names the tab on screen.
                .onChange(of: tab) { _, shown in
                    ReviewTools.menuScreen = shown.rawValue
                }
                #endif
        case .restart(let session):
            // The old board saves its open game in onDisappear. A .task starts only after this update (and so
            // after that onDisappear) has finished, so clearing here wins; the board counted the attempt at its first move.
            Color.clear
                .task {
                    await Task.yield()
                    dropOpenGame(mode: session.mode.rawValue)
                    route = .play(session)
                }
                .id(ObjectIdentifier(session))
        case .play(let session):
            RowhousePlayScreen(
                session: session,
                board: { playing, isPaused in
                    RowhouseBoardView(session: playing, isPaused: isPaused)
                        .environment(\.rowhouseLeaveBoard, {
                            RowhouseTrySkin.current = nil
                            route = .tabs
                        })
                },
                next: {
                    logResultRoute("next")
                    RowhouseTrySkin.current = nil
                    if session.mode == .daily {
                        tab = .daily
                        route = .tabs
                    } else if session.mode == .journey && session.level >= levelCount {
                        // The last house is built: show the finished street (R01 B-014).
                        tab = .street
                        route = .tabs
                    } else {
                        route = .play(makeSession(session.mode))
                    }
                },
                retry: {
                    // After a loss: the board has counted the attempt and dropped its open game.
                    logResultRoute("retry")
                    RowhouseTrySkin.current = nil
                    route = .play(PlaySession(mode: session.mode, level: session.level, seed: session.seed))
                },
                restart: { restart(session) },
                goHome: {
                    logResultRoute("goHome")
                    RowhouseTrySkin.current = nil
                    // Every "Back to street" button says where it goes: the Street tab, also from a Daily board
                    // opened on the Daily tab (R02 N-R02-4).
                    tab = .street
                    route = .tabs
                }
            )
            .id(ObjectIdentifier(session))
        }
    }

    @ViewBuilder
    private var tabScreen: some View {
        switch tab {
        case .street:
            streetScreen
        case .daily:
            dailyScreen
        case .residents:
            ResidentsScreen(
                tab: tabSelection,
                tabDots: tabDots,
                coins: save.data.coins,
                levelsDone: save.data.highestLevelFinished,
                onCoins: { tab = .shop },
                onOpenResident: { _ in services.audio.play(SoundName("doorbell")) }
            )
        case .shop:
            shopScreen
        }
    }

    private func makeSession(_ mode: GameMode) -> PlaySession {
        switch mode {
        case .journey:
            let next = min(levelCount, save.data.highestLevelFinished + 1)
            return PlaySession(mode: .journey, level: next, seed: UInt32(clamping: next))
        case .daily:
            return PlaySession(mode: .daily, level: 0, seed: DayClock.seed(for: Date()))
        case .endless:
            return PlaySession(mode: .endless, level: 0, seed: UInt32.random(in: 1...UInt32.max))
        }
    }

    private func play(_ mode: GameMode) {
        tapFeel()
        route = .play(makeSession(mode))
    }

    /// R01 B-063: today's board is today's. An unfinished Daily Block of an earlier day is dropped (the board would
    /// not take it back anyway, see RowhouseBoardModel.savedState) and the player is told once, with one line.
    private func playDaily() {
        let mode: String = GameMode.daily.rawValue
        let today: Int = RowhouseGenerator.dayNumber(for: Date())
        var progress = save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
        if let open = progress.openGames[mode], open.day != today {
            progress.clearOpenGame(mode: mode)
            save.setValue(progress, key: RowhouseProgress.key)
            show(RHText.string("toast.newDay"))
        }
        play(.daily)
    }

    /// The tab bar's binding. Tapping the tab that is already open changes nothing (R01 B-029).
    private var tabSelection: Binding<RHTab> {
        return Binding(
            get: { tab },
            set: { (picked: RHTab) in
                guard picked != tab else { return }
                tab = picked
            }
        )
    }

    /// The world of the next street level: its sky stays behind the tabs (R01 B-029).
    private var tabWorld: Int {
        let next: Int = min(levelCount, max(1, save.data.highestLevelFinished + 1))
        return RowhouseStreet.world(of: next)
    }

    /// R01 B-003, DEBUG only: what the shell does when a result screen hands back a button.
    private func logResultRoute(_ action: String) {
        #if DEBUG
        let line: String = "[RESULT] shell action=\(action) route=\(routeName) isBusy=\(isBusy)"
        NSLog("%@", line)
        // R02 B-003 diag: what UIKit has on screen 1 s after the route change.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            for scene in UIApplication.shared.connectedScenes {
                guard let windowScene = scene as? UIWindowScene else { continue }
                for window in windowScene.windows {
                    var chain: [String] = []
                    var vc: UIViewController? = window.rootViewController
                    while let current = vc {
                        chain.append(String(describing: type(of: current)) + (current.isBeingDismissed ? "(dismissing)" : ""))
                        vc = current.presentedViewController
                    }
                    NSLog("[RESULT] window %@ key=%@ hidden=%@ level=%.0f chain=%@",
                          String(describing: type(of: window)), String(window.isKeyWindow), String(window.isHidden),
                          Double(window.windowLevel.rawValue), chain.joined(separator: " > "))
                }
            }
            NSLog("[RESULT] after 1 s route=%@", self.routeName)
        }
        #endif
    }

    private var routeName: String {
        switch route {
        case .splash: return "splash"
        case .onboarding: return "onboarding"
        case .tabs: return "tabs(\(tab.rawValue))"
        case .restart(let session): return "restart(\(session.mode.rawValue) \(session.level))"
        case .play(let session): return "play(\(session.mode.rawValue) \(session.level))"
        }
    }

    private func playLevel(_ level: Int) {
        tapFeel()
        let number = min(levelCount, max(1, level))
        route = .play(PlaySession(mode: .journey, level: number, seed: UInt32(clamping: number)))
    }

    /// "Start again" from pause: the next attempt number (a new deal on the same street level), a new Classic
    /// seed, or the same Daily Block from its start. The unfinished game is dropped, never resumed.
    private func restart(_ old: PlaySession) {
        RowhouseTrySkin.current = nil
        var progress = save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
        // The board counts the attempt at the first move, so a restart after playing deals new pieces.
        progress.clearOpenGame(mode: old.mode.rawValue)
        save.setValue(progress, key: RowhouseProgress.key)
        let fresh: PlaySession
        switch old.mode {
        case .endless:
            fresh = makeSession(.endless)
        case .journey, .daily:
            fresh = PlaySession(mode: old.mode, level: old.level, seed: old.seed)
        }
        route = .restart(fresh)
    }

    // MARK: Onboarding

    /// First start only. Players who already have progress from a build without onboarding go straight on.
    private var needsOnboarding: Bool {
        let progress = save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
        if progress.onboardingDone { return false }
        return save.data.highestLevelFinished == 0 && save.data.endlessRunsFinished == 0
    }

    private func finishOnboarding() {
        var progress = save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
        guard !progress.onboardingDone else { return }
        progress.onboardingDone = true
        save.setValue(progress, key: RowhouseProgress.key)
        services.analytics.log(.custom(name: "tutorial_done", params: [:]))
    }

    private var howToPlayCover: some View {
        OnboardingView(onFinish: {
            finishOnboarding()
            showsHowToPlay = false
        })
        .environment(\.theme, services.theme)
        .environmentObject(services)
        .environmentObject(services.economy)
        .environmentObject(services.store)
        .environmentObject(services.director)
        .environmentObject(services.consent)
        .environmentObject(services.save)
        .preferredColorScheme(.dark)
    }

    private func dropOpenGame(mode: String) {
        guard var progress = save.value(RowhouseProgress.self, key: RowhouseProgress.key),
              progress.openGames[mode] != nil else { return }
        progress.clearOpenGame(mode: mode)
        save.setValue(progress, key: RowhouseProgress.key)
    }

    // MARK: Street

    private var tabDots: Set<RHTab> {
        _ = dayTick
        return services.economy.isDailyDone() ? [] : [.daily]
    }

    /// The light the player owns and may use now (a pass light falls back to Candle when the pass ends).
    private var activeSkin: RHSkin {
        let chosen = RHSkin(rawValue: save.data.selectedSkin) ?? .candle
        if chosen.isPassOnly && !store.isPass { return .candle }
        return chosen
    }

    /// Evening and night (19:00-6:00) by the clock. Preview pictures are day unless launched with -night.
    private var isNightNow: Bool {
        if isPreviewMode {
            return ProcessInfo.processInfo.arguments.contains("-night")
        }
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 19 || hour < 6
    }

    private var streetModel: StreetModel {
        var model = StreetModel(
            coins: save.data.coins,
            currentLevel: min(levelCount + 1, save.data.highestLevelFinished + 1),
            stars: save.data.stars,
            classicBest: save.data.bestScores[GameMode.endless.rawValue] ?? 0,
            dailyStreak: services.economy.currentStreak(),
            dailyDoneToday: services.economy.isDailyDone(),
            giftAvailable: services.economy.isDailyGiftReady(),
            hasPass: store.isPass,
            skin: activeSkin.rawValue,
            isNight: isNightNow
        )
        // Set after init so the memberwise argument order does not matter. The gift sheet hides "Watch an ad".
        model.adAvailable = canWatchRewarded
        model.isGiftBusy = isBusy
        model.giftAmount = giftCoins
        _ = dayTick
        return model
    }

    private var streetScreen: some View {
        let model = streetModel
        return StreetScreen(
            model: model,
            tab: tabSelection,
            cardFor: { level in levelCard(level, currentLevel: model.currentLevel) },
            onPlayLevel: { level in playLevel(level) },
            onClassic: { play(.endless) },
            onDaily: {
                tapFeel()
                tab = .daily   // the month house first (R01 B-027)
            },
            onSettings: {
                tapFeel()
                showsSettings = true
            },
            onShop: { tab = .shop },
            onPass: { openPass(from: "street") },
            onGiftTake: { takeGift() },
            onGiftWatchAd: { watchGiftAd() },
            // One sign on screen while Settings is open (R01 B-036).
            hidesStreetSign: showsSettings,
            onSheetOpenChange: { open in streetSheetOpen = open }
        )
    }

    private func levelCard(_ level: Int, currentLevel: Int) -> LevelCardModel {
        let stars = save.data.stars[level] ?? 0
        if let found = RowhouseLevelBook.level(level) {
            return LevelCardModel(level: found, stars: stars, currentLevel: currentLevel)
        }
        return LevelCardModel(level: level, stars: stars, goals: [], isHard: level % 10 == 0, isReplay: level < currentLevel)
    }

    /// Pays today's gift once (Economy keeps the once-a-day key). The design's amount (50, 100 with the pass)
    /// is what the sheet promised, so it is topped up if the remote config pays less.
    /// What the gift sheet shows and payGift pays (R01 B-054): one function for both.
    private var giftCoins: Int {
        return DailyGiftSheet.coins(nextGiftCoins: services.economy.nextGiftCoins,
                                    rules: services.config.values.economy, hasPass: store.isPass)
    }

    private func payGift() -> Int {
        let economy = services.economy
        let promised = giftCoins
        let paid = economy.claimDailyGift()
        guard paid > 0 else { return 0 }
        if promised > paid {
            economy.addCoins(promised - paid, source: "daily_gift")
        }
        return max(paid, promised)
    }

    private func takeGift() {
        // R03 B-009: while the gift ad is starting, "Take" pays nothing (the ad pays once it is watched).
        guard !isBusy else { return }
        // R03 B-045: right after a cold launch the pass flag is the saved one until StoreKit answers. Wait for that
        // answer (the store gives up after 8 s and keeps the saved flag) so an ended pass does not pay the pass gift.
        guard store.hasCheckedEntitlements else {
            isBusy = true
            Task { @MainActor in
                while !store.hasCheckedEntitlements {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
                isBusy = false
                takeGift()
            }
            return
        }
        if payGift() > 0 {
            services.audio.play(.coin)
            show(RHText.string("gift.tomorrow"))
        }
    }

    private func watchGiftAd() {
        guard !isBusy else { return }
        isBusy = true
        Task { @MainActor in
            let outcome = await services.watchRewarded(.dailyGiftDouble)
            isBusy = false
            switch outcome {
            case .earned:
                let amount = payGift()
                if amount > 0 {
                    services.economy.addCoins(amount, source: "daily_gift_x2")
                    services.audio.play(.coin)
                }
            case .closedEarly:
                show(RHText.string("toast.adClosed"))
            case .notAvailable:
                show(RHText.string("toast.noAd"))
            }
        }
    }

    // MARK: Daily

    private var dailyScreen: some View {
        let now = Date()
        let calendar = DayClock.calendar
        let today = calendar.component(.day, from: now)
        let days = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        let monthPrefix = String(DayClock.key(for: now).prefix(8))
        var done: Set<Int> = []
        for key in save.data.dailyDoneKeys where key.hasPrefix(monthPrefix) {
            if let day = Int(key.dropFirst(8)) {
                done.insert(day)
            }
        }
        return DailyScreen(
            tab: tabSelection,
            tabDots: tabDots,
            coins: save.data.coins,
            dayOfMonth: today,
            daysInMonth: days,
            doneDays: done,
            streak: services.economy.currentStreak(),
            playedToday: services.economy.isDailyDone(),
            leadingBlanks: DailyScreen.mondayFirstBlanks(for: now, calendar: calendar),
            onPlay: { playDaily() },
            onCoins: { tab = .shop }
        )
    }

    // MARK: Shop

    private func price(_ kind: ProductKind) -> String? {
        return store.products[kind]?.displayPrice
    }

    private var shopScreen: some View {
        RHShopScreen(
            tab: tabSelection,
            tabDots: tabDots,
            coins: save.data.coins,
            passActive: store.isPass,
            removeAdsOwned: store.hasRemoveAds,
            removeAdsPrice: price(.removeAds),
            smallPackPrice: price(.coinsSmall),
            mediumPackPrice: price(.coinsMedium),
            largePackPrice: price(.coinsLarge),
            ownedSkins: Set(save.data.ownedSkins.compactMap { RHSkin(rawValue: $0) }),
            selectedSkin: activeSkin,
            freeCoinsAvailable: canWatchRewarded,
            onCoins: {},
            onSeePass: { openPass(from: "shop") },
            onBuy: { kind in buy(kind) },
            onFreeCoins: { watchFreeCoins() },
            onUseSkin: { skin in useSkin(skin) },
            onBuySkin: { skin in buySkin(skin) },
            onTrySkin: { skin in trySkin(skin) },
            adAvailable: canWatchRewarded,
            economyRules: services.config.values.economy
        )
        .onAppear {
            if store.products.isEmpty {
                Task { @MainActor in await store.loadProducts() }
            }
        }
    }

    private func buy(_ kind: ProductKind) {
        guard !store.isPurchasing else { return }
        Task { @MainActor in
            switch await store.buy(kind) {
            case .success:
                show(RHText.string(kind.isCoinPack ? "toast.thanksCoins" : "toast.thanksAds"))
            case .pending:
                show(RHText.string("toast.pending"))
            case .cancelled:
                break
            case .failed:
                show(RHText.string("toast.failed"))
            }
        }
    }

    private func watchFreeCoins() {
        guard !isBusy else { return }
        isBusy = true
        Task { @MainActor in
            let outcome = await services.watchRewarded(.freeCoins)
            isBusy = false
            switch outcome {
            case .earned:
                services.economy.addCoins(RowhouseRules.freeCoins, source: "free_coins")
                services.audio.play(.coin)
            case .closedEarly:
                show(RHText.string("toast.adClosed"))
            case .notAvailable:
                show(RHText.string("toast.noAd"))
            }
        }
    }

    private func useSkin(_ skin: RHSkin) {
        if skin.isPassOnly && !store.isPass {
            openPass(from: "skin")
            return
        }
        save.update { $0.selectedSkin = skin.rawValue }
    }

    private func buySkin(_ skin: RHSkin) {
        guard let price = skin.coinPrice else {
            openPass(from: "skin")
            return
        }
        if save.data.ownedSkins.contains(skin.rawValue) || price == 0 {
            useSkin(skin)
            return
        }
        guard services.economy.spendCoins(price, item: "skin_\(skin.rawValue)") else {
            show(RHText.string("toast.poor"))
            return
        }
        services.audio.play(.coin)
        save.update { data in
            if !data.ownedSkins.contains(skin.rawValue) {
                data.ownedSkins.append(skin.rawValue)
            }
            data.selectedSkin = skin.rawValue
        }
    }

    /// "Try once": an ad, then one Classic game with this light. Memory only (RowhouseTrySkin), never selectedSkin.
    private func trySkin(_ skin: RHSkin) {
        guard !isBusy else { return }
        isBusy = true
        Task { @MainActor in
            let outcome = await services.watchRewarded(.skinTryOut)
            isBusy = false
            switch outcome {
            case .earned:
                RowhouseTrySkin.current = skin.rawValue
                // A new game, not the one left open (R01 B-059).
                dropOpenGame(mode: GameMode.endless.rawValue)
                route = .play(makeSession(.endless))
            case .closedEarly:
                show(RHText.string("toast.adClosed"))
            case .notAvailable:
                show(RHText.string("toast.noAd"))
            }
        }
    }

    // MARK: Pass (paywall)

    private func openPass(from place: String) {
        services.analytics.log(.paywallShown(from: place))
        if store.products.isEmpty {
            Task { @MainActor in await store.loadProducts() }
        }
        showsPass = true
    }

    private var yearlyPerMonth: String {
        guard let product = store.products[.passYearly] else { return "…" }
        let monthly: Decimal = product.price / Decimal(12)
        return monthly.formatted(product.priceFormatStyle)
    }

    private var passScreen: some View {
        ZStack {
            PassScreen(
                yearlyPrice: price(.passYearly) ?? "…",
                monthlyPrice: price(.passMonthly) ?? "…",
                yearlyPerMonth: yearlyPerMonth,
                trialEligible: store.isTrialAvailable,
                plan: $passPlan,
                passActive: store.isPass,
                isBusy: store.isPurchasing,
                onSubscribe: { plan in subscribe(plan) },
                onRestore: { restore() },
                onTerms: { open(services.appConfig.termsURL) },
                onPrivacy: { open(services.appConfig.privacyURL) },
                onClose: { showsPass = false },
                trialDays: passTrialDays,
                savePercent: passSavePercent,
                pricesLoaded: store.products[.passYearly] != nil && store.products[.passMonthly] != nil,
                onRetryPrices: { Task { @MainActor in await store.loadProducts() } },
                economyRules: services.config.values.economy
            )
            RowhouseToastLayer(text: note)
        }
    }

    /// The yearly plan's free trial in days, nil when this account may not have it (or there is none).
    private var passTrialDays: Int? {
        guard store.isTrialAvailable,
              let offer = store.products[.passYearly]?.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        let value: Int = offer.period.value
        let days: Int
        switch offer.period.unit {
        case .day: days = value
        case .week: days = value * 7
        case .month: days = value * 30
        case .year: days = value * 365
        @unknown default: return nil
        }
        return days > 0 ? days : nil
    }

    /// How much the yearly plan saves against 12 monthly payments, rounded; nil when a price is missing.
    private var passSavePercent: Int? {
        guard let yearly = store.products[.passYearly]?.price,
              let monthly = store.products[.passMonthly]?.price else { return nil }
        let yearlyValue: Double = NSDecimalNumber(decimal: yearly).doubleValue
        let twelveMonths: Double = NSDecimalNumber(decimal: monthly).doubleValue * 12
        guard twelveMonths > 0, yearlyValue > 0 else { return nil }
        let percent: Int = Int(((1 - yearlyValue / twelveMonths) * 100).rounded())
        return percent > 0 ? percent : nil
    }

    private func subscribe(_ plan: RHPassPlan) {
        guard !store.isPass, !store.isPurchasing else { return }
        let kind: ProductKind = plan == .yearly ? .passYearly : .passMonthly
        Task { @MainActor in
            switch await store.buy(kind) {
            case .success:
                showsPass = false
                show(RHText.string("toast.thanksAds"))
            case .pending:
                show(RHText.string("toast.pending"))
            case .cancelled:
                break
            case .failed:
                show(RHText.string("toast.failed"))
            }
        }
    }

    private func restore() {
        guard !isRestoring else { return }
        isRestoring = true
        Task { @MainActor in
            let found = await store.restore()
            isRestoring = false
            guard found else {
                if store.wasRestoreCancelled { return }
                show(RHText.string("toast.restoreNone"))
                return
            }
            let key: String
            if store.isPass && store.hasRemoveAds {
                key = "toast.restoreBoth"
            } else if store.isPass {
                key = "toast.restorePass"
            } else {
                key = "toast.restoreAds"
            }
            show(RHText.string(key))
        }
    }

    // MARK: Settings

    /// The Language row is hidden (English only for now). Help, Privacy and Terms show only when Config.plist
    /// has a support address / link for them.
    private var settingsSheet: some View {
        RowhouseSettingsSheet(
            sound: setting(\.soundOn),
            music: setting(\.musicOn),
            vibration: setting(\.hapticsOn),
            liftHigh: liftHighBinding,
            reminder: reminderBinding,
            version: appVersion,
            onHowToPlay: {
                showsSettings = false
                showsHowToPlay = true
            },
            onHelp: helpAction,
            onPrivacy: linkAction(services.appConfig.privacyURL),
            // Only where Google says a privacy-options entry point is required (EU/UK and similar).
            onAdChoices: adChoicesAction,
            onTerms: linkAction(services.appConfig.termsURL),
            onRestore: { restore() },
            onClose: { showsSettings = false }
        )
    }

    /// "Ad choices" only when ConsentManager.needsPrivacyRow; nil hides the button.
    private var adChoicesAction: (() -> Void)? {
        guard consent.needsPrivacyRow else { return nil }
        let manager: ConsentManager = services.consent
        return {
            Task { @MainActor in await manager.showPrivacyOptions() }
        }
    }

    /// Opens Mail. Without a mail app the address is copied and shown (R01 B-028).
    private var helpAction: (() -> Void)? {
        guard let url = supportMailURL else { return nil }
        let address: String = services.appConfig.supportEmail
        return {
            openURL(url) { accepted in
                guard !accepted else { return }
                UIPasteboard.general.string = address
                show(RHText.string("toast.mailCopied", ["mail": address]))
            }
        }
    }

    /// nil (the button is hidden) when there is nothing to open.
    private func linkAction(_ url: URL?) -> (() -> Void)? {
        guard let url = url else { return nil }
        return { open(url) }
    }

    /// mailto: with the support address from Config.plist, nil when none is set.
    private var supportMailURL: URL? {
        let address = services.appConfig.supportEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty, address.contains("@") else { return nil }
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = address
        parts.queryItems = [URLQueryItem(name: "subject", value: "Rowhouse \(appVersion)")]
        return parts.url
    }

    private var appVersion: String {
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private func setting(_ path: WritableKeyPath<GameSettings, Bool>) -> Binding<Bool> {
        return Binding(
            get: { save.data.settings[keyPath: path] },
            set: { isOn in save.update { $0.settings[keyPath: path] = isOn } }
        )
    }

    /// R01 B-057: iOS may say no; then the switch stays off and the player reads why.
    private var reminderBinding: Binding<Bool> {
        return Binding(
            get: { save.data.settings.reminderOn },
            set: { isOn in
                guard isOn else {
                    services.notifications.turnOff()
                    return
                }
                Task { @MainActor in
                    let granted = await services.notifications.turnOn()
                    if !granted { show(RHText.string("toast.notifyOff")) }
                }
            }
        )
    }

    private var liftHighBinding: Binding<Bool> {
        return Binding(
            get: { (save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()).liftsHigh },
            set: { isOn in
                var progress = save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
                progress.liftsHigh = isOn
                save.setValue(progress, key: RowhouseProgress.key)
            }
        )
    }

    // MARK: Small things

    private func open(_ url: URL?) {
        guard let url = url else { return }
        openURL(url)
    }

    private func tapFeel() {
        services.audio.play(.button)
        services.haptics.tap()
    }

    private func show(_ text: String) {
        note = text
        UIAccessibility.post(notification: .announcement, argument: text)
        noteToken += 1
        let token = noteToken
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if token == noteToken { note = nil }
        }
    }
}
