import StoreKit
import SwiftUI

/// Rowhouse's copy of GameKitLite's PlayScreen (AppShell.swift). The calls and their order are the kit's:
/// begin(), handle(report), finishWin (sleep 1.2 s, director.levelEnded, askConsentIfDue, reminder or result,
/// review prompt), finishFail, revive through watchRewarded, doubleCoins. Only the looks are Rowhouse's.
/// Differences, on purpose:
/// - the revive offer has a second way, 100 coins, and comes once per game in every mode (M4);
/// - finishFail skips director.levelEnded when the game was revived (session.revives > 0) (M5);
/// - Classic pays RowhouseRules.classicCoins at game over, the Daily Block pays RowhouseRules.dailyCoins once a day (M4);
/// - "Something new" cards at the twist levels, once per key;
/// - an empty helper opens HelperSheet ("Watch an ad for 1" / "Buy 1"), through RowhousePlayBridge (M4);
/// - "Start again" from pause is its own route (`restart`): the shell counts the attempt and deals anew.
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
        /// RowhousePlayStats at the moment the game ended.
        var housesPlaced: Int = 0
        var linesLit: Int = 0
    }

    private enum Overlay: Equatable {
        case none
        case paused
        case twist(String)
        /// A helper with 0 left was tapped. The save key: "undo", "hint", "crane", "van".
        case helper(String)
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
    /// Set by the first "leave" tap (Next, Play again, Try again, Back to street, Start again, Home). Later taps are
    /// ignored; the route change replaces this screen (new id), which starts with a fresh false.
    @State private var isLeaving = false
    /// onAppear comes again when a full screen ad closes. The game begins only once (R01 B-004).
    @State private var didBegin = false
    /// Set while the end of a game runs. An ad that opens then leaves a plain curtain behind it (R01 B-021).
    @State private var isEnding = false
    @State private var showsCurtain = false

    private let board: (PlaySession, Bool) -> Board
    private let next: () -> Void
    private let retry: () -> Void
    private let restart: () -> Void
    private let goHome: () -> Void

    /// - Parameters:
    ///   - retry: "Try again" after a lost level. The board has already counted the attempt.
    ///   - restart: "Start again" from pause. The game was not finished, so the shell counts the attempt.
    init(
        session: PlaySession,
        board: @escaping (PlaySession, Bool) -> Board,
        next: @escaping () -> Void,
        retry: @escaping () -> Void,
        restart: @escaping () -> Void,
        goHome: @escaping () -> Void
    ) {
        _session = ObservedObject(wrappedValue: session)
        self.board = board
        self.next = next
        self.retry = retry
        self.restart = restart
        self.goHome = goHome
        #if DEBUG
        // -preview pictures (R02): the card is the screen's starting state. Opened later from a task it was reset
        // to "no card" right after it was drawn, so the pictures had no cards.
        if let wanted = PreviewRouter.playExtra(for: session) {
            switch wanted {
            case .pause:
                _overlay = State(initialValue: .paused)
            case .helper(let key):
                _overlay = State(initialValue: .helper(key))
            case .twist(let key):
                _overlay = State(initialValue: .twist(key))
            case .revive(let score, let goals):
                RowhousePlayStats.goalsLeft = goals
                session.reportFail(score: score)
                _overlay = State(initialValue: .reviveOffer)
            case .lost(let goals):
                RowhousePlayStats.goalsLeft = goals
                _overlay = State(initialValue: .result(EndInfo(didWin: false, stars: 0, coins: 0, score: 0)))
            case .win(let stars, let coins, let houses):
                var info = EndInfo(didWin: true, stars: stars, coins: coins, score: 0)
                info.housesPlaced = houses
                info.unlock = RowhousePlayScreen.previewUnlock(level: session.level)
                _overlay = State(initialValue: .result(info))
            case .classicOver(let score, let best, let lines, let parties, let houses, let coins):
                var info = EndInfo(didWin: false, stars: 0, coins: coins, score: score)
                info.best = best
                info.isNewBest = true
                info.parties = parties
                info.linesLit = lines
                info.housesPlaced = houses
                _overlay = State(initialValue: .result(info))
            }
        }
        #endif
    }

    /// The board stops for overlays, for ads and when the app is not in front.
    private var isBoardPaused: Bool {
        #if DEBUG
        // -preview captures: apps started by `simctl launch` on the review Mac can stay "inactive" for SwiftUI,
        // which froze every board after its first frames (R02 capture diag). Captures only; play is unchanged.
        if PreviewRouter.launch != nil { return director.isShowingAd }
        #endif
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
                        // R01-05: no live ad under an open sheet or a result.
                        .opacity(overlay == .none ? 1 : 0)
                        .allowsHitTesting(overlay == .none)
                }

                // The board's HUD leaves this 44 x 44 slot free, level with the middle of its card (top 4, 62 high).
                RHRoundButton(icon: "ic_pause", fallback: "pause.fill", size: 44, square: true, action: pauseTapped)
                    .frame(width: 44, height: 44)
                    .padding(.leading, 12)
                    .padding(.top, 13 + PlayTopGap.extra)
                    .accessibilityLabel("Pause")
                    .accessibilityIdentifier("pause")

                if showsCurtain {
                    RH.bg.ignoresSafeArea()
                }

                // Under the curtain the old sheet ("No room left") must not draw again when the ad closes (R01 B-020).
                overlayLayer
                    .opacity(showsCurtain ? 0 : 1)
                    .disabled(isBusy || isLeaving)

                RowhouseToastLayer(text: note)
            }
            .onAppear {
                if geometry.size.width > 0 { bannerHeight = reserved }
            }
        }
        .onAppear(perform: begin)
        #if DEBUG
        .task { await runPreview() }
        #endif
        .onDisappear(perform: end)
        .onChange(of: session.report) { _, report in
            guard let report = report else { return }
            Task { @MainActor in await handle(report) }
        }
        .onChange(of: director.isShowingAd) { _, isShowing in
            if isShowing && isEnding && !hasResult { showsCurtain = true }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, overlay == .none, session.report == nil {
                overlay = .paused
            }
        }
        #if DEBUG
        // R01 B-003: every change of the three values, so a stuck isBusy / isLeaving shows in the log.
        .onChange(of: isBusy) { _, _ in logResultTap("state.isBusy") }
        .onChange(of: isLeaving) { _, _ in logResultTap("state.isLeaving") }
        .onChange(of: overlay) { _, _ in logResultTap("state.route") }
        // R02 A2 (-endProbe pause): the robot's winning drop posts this; the same call as a player's Pause tap.
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("RowhouseReviewPause"))) { _ in
            let accepted: Bool = overlay == .none && session.report == nil
            ReviewTools.log("[ROBOT] endProbe pause received t=\(ReviewTools.seconds()) wouldOpenPause=\(accepted) hasReport=\(session.report != nil)")
            pauseTapped()
        }
        #endif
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
                // Leaving pause never shows an ad (money rules): these only change the route.
                onResume: { overlay = .none },
                onRestart: { leaveOnce(restart) },
                onHome: { leaveOnce(goHome) }
            )
        case .twist(let key):
            twistCard(key)
        case .helper(let key):
            helperSheet(key)
        case .reviveOffer:
            reviveSheet
        case .reminder(let info):
            ReminderOfferSheet(
                onYes: {
                    Task { @MainActor in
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

    @ViewBuilder
    private func helperSheet(_ key: String) -> some View {
        if let kind = HelperKind(rawValue: key) {
            let price = helperPrice(kind)
            HelperSheet(
                kind: kind,
                price: price,
                canAfford: economy.canAfford(price),
                adAvailable: canWatchRewarded,
                onWatchAd: { Task { @MainActor in await watchHelperAd(kind) } },
                onBuy: { buyHelper(kind) },
                onClose: { closeHelper() }
            )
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
            onWatchAd: {
                logResultTap("noRoom.watchAd")
                Task { @MainActor in await revive() }
            },
            onPayCoins: {
                logResultTap("noRoom.payCoins")
                reviveWithCoins()
            },
            onEndGame: {
                logResultTap("noRoom.endGame")
                Task { @MainActor in await finishFail() }
            }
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
                housesPlaced: info.housesPlaced,
                coins: didDouble ? info.coins * 2 : info.coins,
                isHard: session.mode == .journey && RowhouseLevelBook.isHard(session.level),
                unlock: info.unlock,
                streetStars: session.mode == .journey ? save.data.stars : [:],
                skin: activeSkin,
                canDouble: canDouble(info.coins),
                onDouble: {
                    logResultTap("win.double")
                    Task { @MainActor in await doubleCoins(info.coins) }
                },
                onNext: {
                    logResultTap("win.next")
                    leaveResult(next)
                }
            )
        } else if session.mode == .endless {
            ClassicOverScreen(
                score: info.score,
                best: info.best,
                isNewBest: info.isNewBest,
                linesLit: info.linesLit,
                streetParties: info.parties,
                bonusCoins: info.coins,
                canDouble: canDouble(info.coins),
                onPlayAgain: {
                    logResultTap("classic.playAgain")
                    leaveResult(next)
                },
                onDouble: {
                    logResultTap("classic.double")
                    Task { @MainActor in await doubleCoins(info.coins) }
                },
                onStreet: {
                    logResultTap("classic.street")
                    leaveResult(goHome)
                }
            )
        } else {
            // A retry deals new pieces on the same board (the board counts the attempt).
            LostSheet(
                onTryAgain: {
                    logResultTap("lightsOut.tryAgain")
                    leaveResult(retry)
                },
                onHome: {
                    logResultTap("lightsOut.backToStreet")
                    leaveResult(goHome)
                }
            )
        }
    }

    /// R03-10-014: a double tap must not deal two games (or count two attempts).
    private func leaveOnce(_ action: () -> Void) {
        guard !isLeaving, !isBusy else { return }
        isLeaving = true
        action()
    }

    private var hasResult: Bool {
        if case .result = overlay { return true }
        return false
    }

    /// From a result screen. The consent questions come here, after the player has seen the result, and not between
    /// the last drop and the win (R01 B-005). The next level then gives the first ad time to load (B-023).
    private func leaveResult(_ action: @escaping () -> Void) {
        guard !isLeaving, !isBusy else {
            logResultTap("leave.ignored")
            return
        }
        isLeaving = true
        // R02 N-01: with no question due, leave right here, in the tap's own update, as Pause does. Leaving from
        // a Task left the old result on screen (Classic "Street") although the tabs were already built.
        if !services.isConsentDue(currentLevel: session.journeyLevel) {
            logResultTap("leave.direct")
            action()
            return
        }
        // R01 B-003 / R02 N-01: the route change must run on the main actor. After the consent await it could
        // resume elsewhere; the tabs were then built (VoiceOver saw them) but the screen kept the old result
        // until the next touch.
        Task { @MainActor in
            await services.askConsentIfDue(currentLevel: session.journeyLevel)
            #if DEBUG
            NSLog("[RESULT] leave.main=%@", String(Thread.isMainThread))
            #endif
            logResultTap("leave.consentDone")
            action()
        }
    }

    /// R01 B-003, DEBUG only: the state at every tap on a result screen (win, Lights out, Classic over, No room left).
    /// A tap that never reaches here was swallowed by `.disabled(isBusy || isLeaving)`; the onChange lines below show that.
    private func logResultTap(_ button: String) {
        #if DEBUG
        let line: String = "[RESULT] tap=\(button) isBusy=\(isBusy) isLeaving=\(isLeaving) route=\(overlayName) "
            + "mode=\(session.mode.rawValue) level=\(session.level) adOpen=\(director.isShowingAd)"
        NSLog("%@", line)
        #endif
    }

    /// The play screen's own route: which sheet or result is up.
    private var overlayName: String {
        switch overlay {
        case .none: return "board"
        case .paused: return "paused"
        case .twist(let key): return "twist(\(key))"
        case .helper(let key): return "helper(\(key))"
        case .reviveOffer: return "noRoomLeft"
        case .reminder: return "reminder"
        case .result(let info):
            if info.didWin { return "result(win)" }
            return session.mode == .endless ? "result(classicOver)" : "result(lightsOut)"
        }
    }

    /// The chosen window light. A pass light falls back to Candle when the pass has ended (R01 B-046).
    private var activeSkin: String {
        guard let chosen = RHSkin(rawValue: save.data.selectedSkin) else { return RHSkin.candle.rawValue }
        if chosen.isPassOnly && !services.store.isPass { return RHSkin.candle.rawValue }
        return chosen.rawValue
    }

    private func canDouble(_ coins: Int) -> Bool {
        return coins > 0 && !didDouble && canWatchRewarded
    }

    /// A rewarded button is only shown when an ad can really come; otherwise the sheet says so in one line.
    private var canWatchRewarded: Bool {
        return services.config.values.ads.rewardedEnabled
            && (director.isRewardedReady || services.consent.canAskFirst)
    }

    private var canWatchReviveAd: Bool {
        guard canWatchRewarded else { return false }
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
        let chosen: String = activeSkin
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
        UIAccessibility.post(notification: .announcement, argument: text)
        noteToken += 1
        let token = noteToken
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if token == noteToken { note = nil }
        }
    }

    // MARK: Flow (kit order)

    private func begin() {
        let director = services.director
        // R03-10-015: no app-open ad over a board. The shell also sets this from the route (and clears it when the
        // route leaves play); not cleared in onDisappear, because "Next" may run the old onDisappear after the new onAppear.
        director.isInGame = true
        RowhousePlayBridge.attach(owner: ObjectIdentifier(session)) { key in
            helperEmpty(key)
        }
        guard !didBegin else { return }
        didBegin = true
        session.onMove = { [weak director] in director?.notePlay() }
        director.notePlay()
        services.haptics.prepare()
        services.analytics.log(.levelStarted(mode: session.mode.rawValue, level: session.level))
        RowhousePlayStats.reset()
        scheduleTwistIfDue()
        #if DEBUG
        ReviewTools.notePlay(mode: session.mode, level: session.level)
        #endif
    }

    #if DEBUG
    /// -preview -screen only (PreviewRouter): the sheet or result of the picture, once the board has built
    /// (an overlay pauses the SpriteView, so it must not come in the middle of the build animation).
    /// Runs as the view's own `.task` (R02): an unstructured Task wrote the card into a screen that was no longer
    /// the one shown, so the preview pictures had no cards.
    private func runPreview() async {
        guard let wanted = PreviewRouter.playExtra(for: session) else { return }
        do {
            try await Task.sleep(nanoseconds: 3_500_000_000)
        } catch {
            return
        }
        do {
            guard overlay == .none, !isLeaving else { return }
            switch wanted {
            case .pause:
                overlay = .paused
            case .helper(let key):
                overlay = .helper(key)
            case .twist(let key):
                overlay = .twist(key)
            case .revive(let score, let goals):
                RowhousePlayStats.goalsLeft = goals
                // The real way: the report makes handle() offer the revive.
                session.reportFail(score: score)
            case .lost(let goals):
                RowhousePlayStats.goalsLeft = goals
                overlay = .result(EndInfo(didWin: false, stars: 0, coins: 0, score: 0))
            case .win(let stars, let coins, let houses):
                var info = EndInfo(didWin: true, stars: stars, coins: coins, score: 0)
                info.housesPlaced = houses
                info.unlock = unlockFor(level: session.level)
                overlay = .result(info)
            case .classicOver(let score, let best, let lines, let parties, let houses, let coins):
                var info = EndInfo(didWin: false, stars: 0, coins: coins, score: score)
                info.best = best
                info.isNewBest = true
                info.parties = parties
                info.linesLit = lines
                info.housesPlaced = houses
                overlay = .result(info)
            }
        }
    }
    #endif

    private func end() {
        RowhousePlayBridge.detach(owner: ObjectIdentifier(session))
    }

    // MARK: Helpers (18_helper_sheet)

    private func helperPrice(_ kind: HelperKind) -> Int {
        return kind.price(rules: services.config.values.economy)
    }

    private func helperPlacement(_ kind: HelperKind) -> RewardedPlacement {
        return kind == .hint ? .hint : .booster
    }

    /// The board asks for more of a helper the player has none of. The board pauses while the sheet is up.
    private func helperEmpty(_ key: String) {
        guard overlay == .none, session.report == nil, !isBusy,
              let kind = HelperKind(rawValue: key) else { return }
        if canWatchRewarded {
            services.analytics.log(.rewardedOffered(placement: helperPlacement(kind).rawValue))
        }
        overlay = .helper(kind.rawValue)
    }

    private func closeHelper() {
        guard !isBusy, case .helper = overlay else { return }
        overlay = .none
    }

    private func watchHelperAd(_ kind: HelperKind) async {
        guard !isBusy, overlay == .helper(kind.rawValue) else { return }
        isBusy = true
        defer { isBusy = false }
        switch await services.watchRewarded(helperPlacement(kind)) {
        case .earned:
            grantHelper(kind, source: "ad")
        case .closedEarly:
            show(RHText.string("toast.adClosed"))
        case .notAvailable:
            show(RHText.string("toast.noAd"))
        }
    }

    private func buyHelper(_ kind: HelperKind) {
        guard !isBusy, overlay == .helper(kind.rawValue) else { return }
        guard economy.spendCoins(helperPrice(kind), item: kind.rawValue) else {
            show(RHText.string("toast.poor"))
            return
        }
        services.audio.play(.coin)
        grantHelper(kind, source: "coins")
    }

    /// - Parameter source: how it was got, for `helper_got` (R01 B-053): "ad" or "coins".
    private func grantHelper(_ kind: HelperKind, source: String) {
        economy.addBooster(kind.rawValue)
        services.analytics.log(.custom(name: "helper_got", params: ["kind": kind.rawValue, "source": source]))
        note = nil
        if overlay == .helper(kind.rawValue) { overlay = .none }
        RowhousePlayBridge.granted(kind.rawValue)
    }

    private func scheduleTwistIfDue() {
        guard session.mode == .journey, RowhouseTwists.levels.contains(session.level),
              let key = RowhouseLevelBook.level(session.level)?.twist, key != "lines",
              !progress.seenTwists.contains(key) else { return }
        Task { @MainActor in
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
            // The windows go dark first. The board has saved the lost game, so nothing is lost if iOS ends the app here.
            try? await Task.sleep(nanoseconds: 1_600_000_000)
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
        isEnding = true
        // Taken at once: an ad may come in between (R01 B-004).
        let housesPlaced: Int = RowhousePlayStats.housesPlaced
        let linesLit: Int = RowhousePlayStats.linesLit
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
            // R03-10-025: the win counts for the board's own day (the day it was dealt), also when it is won
            // after midnight. The board picks its day from session.startedAt too (RowhouseBoardModel).
            let boardDay: Date = session.startedAt
            let isFirstToday = !economy.isDailyDone(now: boardDay)
            economy.recordDailyWin(now: boardDay)
            if isFirstToday {
                coins = RowhouseRules.dailyCoins
                economy.addCoins(coins, source: "daily_block")
            }
            services.notifications.reschedule()
        case .endless:
            economy.recordEndlessRun(mode: session.mode.rawValue, score: score)
        }

        services.save.flush()

        // The last line still lights up (0.95 s), then the win sound.
        try? await Task.sleep(nanoseconds: 950_000_000)
        services.audio.play(.win)
        services.haptics.success()
        // Let the board celebrate, then the ad (if the rules allow one), then the buttons.
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        if director.wouldShowInterstitial(.levelWon, level: session.journeyLevel) { showsCurtain = true }
        let sawAd = await director.levelEnded(.levelWon, level: session.journeyLevel)

        var info = EndInfo(didWin: true, stars: stars, coins: coins, score: score, unlock: unlock)
        info.housesPlaced = housesPlaced
        info.linesLit = linesLit
        if session.mode == .daily, services.notifications.shouldOfferReminder() {
            overlay = .reminder(info)
        } else {
            overlay = .result(info)
        }
        showsCurtain = false
        askForReviewIfRight(stars: stars, sawAd: sawAd)
    }

    private func unlockFor(level: Int) -> WinUnlock? {
        return RowhousePlayScreen.previewUnlock(level: level)
    }

    /// The resident or landmark a first win on this plot brings (also used by the -preview pictures).
    static func previewUnlock(level: Int) -> WinUnlock? {
        if let resident = RHTown.residents.first(where: { $0.moveInLevel == level }) {
            return .resident(name: resident.name, portrait: resident.portrait)
        }
        // One on every 10th plot, a cycle of seven (R01 B-015).
        if level % 10 == 0, !RHTown.landmarks.isEmpty {
            return .landmark(name: RHTown.landmarks[(level / 10 - 1) % RHTown.landmarks.count].name)
        }
        return nil
    }

    private func finishFail() async {
        guard case .some(.failed(let score)) = session.report, !isBusy else { return }
        isBusy = true
        isEnding = true
        // Given up: from here on the lost board does not come back.
        var given = progress
        given.clearOpenGame(mode: session.mode.rawValue)
        save.setValue(given, key: RowhouseProgress.key)
        services.analytics.log(.levelFailed(
            mode: session.mode.rawValue, level: session.level, seconds: session.secondsPlayed))
        var info = EndInfo(didWin: false, stars: 0, coins: 0, score: score)
        info.housesPlaced = RowhousePlayStats.housesPlaced
        info.linesLit = RowhousePlayStats.linesLit
        if session.mode == .daily {
            economy.recordDailyLoss()
        }
        if session.mode == .endless {
            let isBest = economy.recordEndlessRun(mode: session.mode.rawValue, score: score)
            let coins = RowhouseRules.classicCoins(score: score)
            economy.addCoins(coins, source: "classic")
            info.coins = coins
            info.isNewBest = isBest
            info.best = max(score, save.data.bestScores[session.mode.rawValue] ?? 0)
            info.parties = RowhousePlayStats.parties
        }
        services.save.flush()
        // Money rules: no forced ad for a revived level. A Classic run is long, so its end may show one (R01 B-011);
        // the 60 seconds after a rewarded ad still hold.
        if session.revives == 0 || session.mode == .endless {
            let failTrigger: AdTrigger = session.mode == .endless ? .endlessGameOver : .levelFailed
            if director.wouldShowInterstitial(failTrigger, level: session.journeyLevel) { showsCurtain = true }
            await director.levelEnded(session.mode == .endless ? .endlessGameOver : .levelFailed, level: session.journeyLevel)
        }
        note = nil
        overlay = .result(info)
        showsCurtain = false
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
            show(RHText.string("toast.adClosed"))
        case .notAvailable:
            show(RHText.string("toast.noAd"))
        }
    }

    private func reviveWithCoins() {
        guard !isBusy, overlay == .reviveOffer else { return }
        guard economy.spendCoins(RowhouseRules.reviveCoins, item: "revive") else {
            show(RHText.string("toast.poor"))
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
            show(RHText.string("toast.moreCoins", n: amount))
        case .closedEarly:
            show(RHText.string("toast.adClosed"))
        case .notAvailable:
            show(RHText.string("toast.noAd"))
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
