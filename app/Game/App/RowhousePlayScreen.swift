import StoreKit
import SwiftUI

/// Rowhouse's copy of GameKitLite's PlayScreen (AppShell.swift). The calls and their order are the kit's:
/// begin(), handle(report), finishWin (sleep 1.2 s, director.levelEnded, askConsentIfDue, reminder or result,
/// review prompt), finishFail, revive through watchRewarded, doubleCoins. Only the looks are Rowhouse's.
/// Differences, on purpose:
/// - the revive offer has a second way, 100 coins, and comes once per game in every mode (M4);
/// - finishFail skips director.levelEnded when the game was revived (session.revives > 0) (M5);
/// - Classic pays RowhouseRules.classicCoins at game over, the Daily Block pays RowhouseRules.dailyCoins once a day (M4);
/// - "Something new" cards at the twist levels, once per key.
struct RowhousePlayScreen<Board: View>: View {
    struct EndInfo: Equatable {
        var didWin: Bool
        var stars: Int
        var coins: Int
        var score: Int
        var best: Int = 0
        var isNewBest: Bool = false
        var parties: Int = 0
        var unlock: WinUnlock? = nil
    }

    private enum Overlay: Equatable {
        case none
        case paused
        case twist(String)
        case reviveOffer
        case reminder(EndInfo)
        case result(EndInfo)
    }

    @EnvironmentObject private var services: GameServices
    @EnvironmentObject private var director: AdDirector
    @EnvironmentObject private var economy: Economy
    @EnvironmentObject private var save: SaveStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview

    @ObservedObject private var session: PlaySession
    @State private var overlay: Overlay = .none
    @State private var bannerHeight: CGFloat?
    @State private var isBusy = false
    @State private var didDouble = false
    @State private var note: String?
    @State private var noteToken = 0
    @State private var partiesAtStart = 0

    private let board: (PlaySession, Bool) -> Board
    private let next: () -> Void
    private let retry: () -> Void
    private let goHome: () -> Void

    init(
        session: PlaySession,
        board: @escaping (PlaySession, Bool) -> Board,
        next: @escaping () -> Void,
        retry: @escaping () -> Void,
        goHome: @escaping () -> Void
    ) {
        _session = ObservedObject(wrappedValue: session)
        self.board = board
        self.next = next
        self.retry = retry
        self.goHome = goHome
    }

    /// The board stops for overlays, for ads and when the app is not in front.
    private var isBoardPaused: Bool {
        return overlay != .none || director.isShowingAd || scenePhase != .active
    }

    var body: some View {
        GeometryReader { geometry in
            // Fixed when the screen opens, so buying "Remove ads" in the middle of a level moves nothing.
            let reserved: CGFloat = bannerHeight ?? director.reservedBannerHeight(width: geometry.size.width)
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    board(session, isBoardPaused)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    BannerSlot(level: session.journeyLevel, width: geometry.size.width, height: reserved)
                }

                // The board's HUD leaves this 44 x 44 slot free.
                RHRoundButton(icon: "ic_pause", fallback: "pause.fill", size: 44, action: pauseTapped)
                    .frame(width: 44, height: 44)
                    .padding(.leading, 12)
                    .padding(.top, 11)
                    .accessibilityLabel("Pause")

                overlayLayer
                    .disabled(isBusy)

                RowhouseToastLayer(text: note)
            }
            .onAppear {
                if geometry.size.width > 0 { bannerHeight = reserved }
            }
        }
        .onAppear(perform: begin)
        .onChange(of: session.report) { _, report in
            guard let report = report else { return }
            Task { await handle(report) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, overlay == .none, session.report == nil {
                overlay = .paused
            }
        }
    }

    private func pauseTapped() {
        guard overlay == .none, session.report == nil else { return }
        services.audio.play(.button)
        services.haptics.tap()
        overlay = .paused
    }

    // MARK: Overlays

    @ViewBuilder
    private var overlayLayer: some View {
        switch overlay {
        case .none:
            EmptyView()
        case .paused:
            PauseSheet(
                sound: setting(\.soundOn),
                music: setting(\.musicOn),
                vibration: setting(\.hapticsOn),
                onResume: { overlay = .none },
                onRestart: { retry() },
                onHome: { goHome() }
            )
        case .twist(let key):
            twistCard(key)
        case .reviveOffer:
            reviveSheet
        case .reminder(let info):
            ReminderOfferSheet(
                onYes: {
                    Task {
                        await services.notifications.turnOn()
                        overlay = .result(info)
                    }
                },
                onNo: {
                    services.notifications.declineReminder()
                    overlay = .result(info)
                }
            )
        case .result(let info):
            resultView(info)
        }
    }

    @ViewBuilder
    private func twistCard(_ key: String) -> some View {
        if let card = TwistCardSheet(twist: key, colour: twistColour, onGotIt: { closeTwist(key) }) {
            card
        } else {
            EmptyView()
        }
    }

    /// The colour of the first "colour" goal, for the colour twist picture.
    private var twistColour: Int {
        guard let level = RowhouseLevelBook.level(session.level) else { return 1 }
        for goal in level.goals where goal.t == "colour" {
            return goal.k
        }
        return 1
    }

    private var reviveSheet: some View {
        let left: [(icon: String, count: Int)] = RowhousePlayStats.goalsLeft
            .filter { $0.need > $0.got }
            .map { goal -> (icon: String, count: Int) in
                return (icon: RowhouseStreet.goalIcon(goal).base, count: goal.need - goal.got)
            }
        return ReviveSheet(
            goalsLeft: left,
            score: reportScore,
            coinPrice: RowhouseRules.reviveCoins,
            canAffordCoins: economy.canAfford(RowhouseRules.reviveCoins),
            adAvailable: canWatchReviveAd,
            onWatchAd: { Task { await revive() } },
            onPayCoins: { reviveWithCoins() },
            onEndGame: { Task { await finishFail() } }
        )
    }

    @ViewBuilder
    private func resultView(_ info: EndInfo) -> some View {
        if info.didWin {
            WinScreen(
                houseNumber: houseNumber,
                streetName: session.mode == .daily ? "Daily Block" : RowhouseStreet.worldName(world),
                world: world,
                stars: info.stars,
                houseTiles: houseTiles,
                housesPlaced: RowhousePlayStats.housesPlaced,
                coins: didDouble ? info.coins * 2 : info.coins,
                isHard: session.mode == .journey && RowhouseLevelBook.isHard(session.level),
                unlock: info.unlock,
                canDouble: canDouble(info.coins),
                onDouble: { Task { await doubleCoins(info.coins) } },
                onNext: { next() }
            )
        } else if session.mode == .endless {
            ClassicOverScreen(
                score: info.score,
                best: info.best,
                isNewBest: info.isNewBest,
                linesLit: RowhousePlayStats.linesLit,
                streetParties: info.parties,
                bonusCoins: info.coins,
                canDouble: canDouble(info.coins),
                onPlayAgain: { next() },
                onDouble: { Task { await doubleCoins(info.coins) } },
                onStreet: { goHome() }
            )
        } else {
            // A retry deals new pieces on the same board (the board counts the attempt).
            LostSheet(onTryAgain: { retry() }, onHome: { goHome() })
        }
    }

    private func canDouble(_ coins: Int) -> Bool {
        return coins > 0 && !didDouble && director.isRewardedReady && services.config.values.ads.rewardedEnabled
    }

    private var canWatchReviveAd: Bool {
        guard services.config.values.ads.rewardedEnabled, director.isRewardedReady else { return false }
        if session.mode == .endless {
            return director.canOfferEndlessContinue(usedThisRun: session.revives)
        }
        return true
    }

    private var reportScore: Int {
        if case .some(.failed(let score)) = session.report { return score }
        return 0
    }

    // MARK: Win screen facts

    private var world: Int {
        if session.mode == .journey { return RowhouseStreet.world(of: session.level) }
        return RowhouseStreet.world(of: save.data.highestLevelFinished + 1)
    }

    private var houseNumber: Int {
        if session.mode == .journey { return session.level }
        return DayClock.calendar.component(.day, from: session.startedAt)
    }

    /// Bottom to top, lit, in the chosen window light.
    private var houseTiles: [String] {
        let house: StreetHouse = RowhouseStreet.houseOf(max(1, houseNumber))
        let chosen: String = save.data.selectedSkin.isEmpty ? "candle" : save.data.selectedSkin
        var tiles: [String] = []
        for k in 0..<max(1, house.storeys) {
            let kind: String = RowhouseStreet.storeyKind(k, of: house.storeys)
            tiles.append(RowhouseStreet.tileName(colour: house.colour, kind: kind, lit: true, skin: chosen))
        }
        return tiles
    }

    // MARK: Save helpers

    private func setting(_ path: WritableKeyPath<GameSettings, Bool>) -> Binding<Bool> {
        return Binding(
            get: { save.data.settings[keyPath: path] },
            set: { isOn in save.update { $0.settings[keyPath: path] = isOn } }
        )
    }

    private var progress: RowhouseProgress {
        return save.value(RowhouseProgress.self, key: RowhouseProgress.key) ?? RowhouseProgress()
    }

    private func show(_ text: String) {
        note = text
        noteToken += 1
        let token = noteToken
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if token == noteToken { note = nil }
        }
    }

    // MARK: Flow (kit order)

    private func begin() {
        let director = services.director
        session.onMove = { [weak director] in director?.notePlay() }
        director.notePlay()
        services.haptics.prepare()
        services.analytics.log(.levelStarted(mode: session.mode.rawValue, level: session.level))
        RowhousePlayStats.reset()
        partiesAtStart = progress.parties
        scheduleTwistIfDue()
    }

    private func scheduleTwistIfDue() {
        guard session.mode == .journey, RowhouseTwists.levels.contains(session.level),
              let key = RowhouseLevelBook.level(session.level)?.twist, key != "line",
              !progress.seenTwists.contains(key) else { return }
        Task {
            // The prototype lets the board appear first.
            try? await Task.sleep(nanoseconds: 500_000_000)
            if overlay == .none, session.report == nil {
                overlay = .twist(key)
            }
        }
    }

    private func closeTwist(_ key: String) {
        var copy = progress
        if !copy.seenTwists.contains(key) {
            copy.seenTwists.append(key)
            save.setValue(copy, key: RowhouseProgress.key)
        }
        if overlay == .twist(key) { overlay = .none }
    }

    private func handle(_ report: PlaySession.Report) async {
        switch report {
        case .won(let stars, let score):
            await finishWin(stars: stars, score: score)
        case .failed:
            services.audio.play(.fail)
            services.haptics.mistake()
            if canRevive {
                services.analytics.log(.rewardedOffered(placement: revivePlacement.rawValue))
                overlay = .reviveOffer
            } else {
                await finishFail()
            }
        }
    }

    private var revivePlacement: RewardedPlacement {
        return session.mode == .endless ? .endlessContinue : .revive
    }

    /// Once per game in every mode. The coin way is always there, so the offer does not depend on an ad.
    private var canRevive: Bool {
        return session.revives == 0
    }

    private func finishWin(stars: Int, score: Int) async {
        services.audio.play(.win)
        services.haptics.success()
        services.analytics.log(.levelWon(
            mode: session.mode.rawValue, level: session.level, stars: stars, seconds: session.secondsPlayed))

        var coins = 0
        var unlock: WinUnlock?
        switch session.mode {
        case .journey:
            let isFirstWin = save.data.stars[session.level] == nil
            coins = economy.recordJourneyWin(level: session.level, stars: stars)
            if isFirstWin { unlock = unlockFor(level: session.level) }
        case .daily:
            let isFirstToday = !economy.isDailyDone()
            economy.recordDailyWin()
            if isFirstToday {
                coins = RowhouseRules.dailyCoins
                economy.addCoins(coins, source: "daily_block")
            }
            services.notifications.reschedule()
        case .endless:
            economy.recordEndlessRun(mode: session.mode.rawValue, score: score)
        }

        // Let the board celebrate, then the ad (if the rules allow one), then the buttons.
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        let sawAd = await director.levelEnded(.levelWon, level: session.journeyLevel)
        await services.askConsentIfDue(currentLevel: session.journeyLevel)

        let info = EndInfo(didWin: true, stars: stars, coins: coins, score: score, unlock: unlock)
        if session.mode == .daily, services.notifications.shouldOfferReminder() {
            overlay = .reminder(info)
        } else {
            overlay = .result(info)
        }
        askForReviewIfRight(stars: stars, sawAd: sawAd)
    }

    private func unlockFor(level: Int) -> WinUnlock? {
        if let resident = RHTown.residents.first(where: { $0.moveInLevel == level }) {
            return .resident(name: resident.name, portrait: resident.portrait)
        }
        if let mark = RHTown.landmarks.first(where: { $0.builtAtLevel == level }) {
            return .landmark(name: mark.name)
        }
        return nil
    }

    private func finishFail() async {
        guard case .some(.failed(let score)) = session.report, !isBusy else { return }
        isBusy = true
        services.analytics.log(.levelFailed(
            mode: session.mode.rawValue, level: session.level, seconds: session.secondsPlayed))
        var info = EndInfo(didWin: false, stars: 0, coins: 0, score: score)
        if session.mode == .endless {
            let isBest = economy.recordEndlessRun(mode: session.mode.rawValue, score: score)
            let coins = RowhouseRules.classicCoins(score: score)
            economy.addCoins(coins, source: "classic")
            info.coins = coins
            info.isNewBest = isBest
            info.best = max(score, save.data.bestScores[session.mode.rawValue] ?? 0)
            info.parties = max(0, progress.parties - partiesAtStart)
        }
        // Money rules: no forced ad for a game that was revived (by ad or by coins).
        if session.revives == 0 {
            await director.levelEnded(session.mode == .endless ? .endlessGameOver : .levelFailed, level: session.journeyLevel)
        }
        await services.askConsentIfDue(currentLevel: nil)
        note = nil
        overlay = .result(info)
        isBusy = false
    }

    private func revive() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        switch await services.watchRewarded(revivePlacement) {
        case .earned:
            services.analytics.log(.levelRevived(mode: session.mode.rawValue, level: session.level))
            note = nil
            overlay = .none
            session.revive()
        case .closedEarly:
            show("The ad was closed early, so there is no reward.")
        case .notAvailable:
            show("No ad is available right now.")
        }
    }

    private func reviveWithCoins() {
        guard !isBusy, overlay == .reviveOffer else { return }
        guard economy.spendCoins(RowhouseRules.reviveCoins, item: "revive") else {
            show("Not enough coins.")
            return
        }
        services.audio.play(.coin)
        services.analytics.log(.levelRevived(mode: session.mode.rawValue, level: session.level))
        note = nil
        overlay = .none
        session.revive()
    }

    private func doubleCoins(_ amount: Int) async {
        guard !isBusy, !didDouble else { return }
        isBusy = true
        defer { isBusy = false }
        switch await services.watchRewarded(.doubleCoins) {
        case .earned:
            didDouble = true
            economy.addCoins(amount, source: "double_coins")
            services.audio.play(.coin)
            show("You got \(amount) more coins.")
        case .closedEarly:
            show("The ad was closed early, so there is no reward.")
        case .notAvailable:
            show("No ad is available right now.")
        }
    }

    private func askForReviewIfRight(stars: Int, sawAd: Bool) {
        guard session.mode == .journey else { return }
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let save = services.save
        let facts = ReviewPrompt.Facts(
            didWin: true,
            stars: stars,
            level: session.level,
            dayNumber: DayClock.dayNumber(of: Date(), installedAt: save.data.installedAt),
            adWasJustShown: sawAd,
            lastAskedAt: save.data.lastReviewAskAt,
            lastAskedVersion: save.data.lastReviewVersion,
            currentVersion: version,
            now: Date()
        )
        guard ReviewPrompt.shouldAsk(facts, rules: services.config.values.review) else { return }
        save.update { data in
            data.lastReviewAskAt = Date()
            data.lastReviewVersion = version
        }
        services.analytics.log(.reviewAsked(level: session.level))
        requestReview()
    }
}
