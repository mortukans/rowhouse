import Combine
import Foundation

/// The one door between the game and ads. It collects the facts, asks AdPacer, shows the ad and remembers it.
/// Game code calls these methods and never talks to AdsManaging itself.
@MainActor
final class AdDirector: ObservableObject {
    @Published private(set) var isShowingAd = false
    @Published private(set) var isRewardedReady = false
    /// The game sets this true while a level or run is being played and false on the result screen and menus.
    /// The app-open ad never shows while it is true ("never during a game").
    @Published var isInGame: Bool = false

    let ads: AdsManaging
    private let store: Store
    private let config: RemoteConfig
    private let save: SaveStore
    private let analytics: AnalyticsLogging

    private var backgroundedAt: Date?

    /// Kept in the save file, so the pacing survives a relaunch. Writes only when a value really changes.
    private var history: AdHistory {
        get { return save.data.adHistory }
        set { save.update { $0.adHistory = newValue } }
    }

    init(ads: AdsManaging, store: Store, config: RemoteConfig, save: SaveStore, analytics: AnalyticsLogging) {
        self.ads = ads
        self.store = store
        self.config = config
        self.save = save
        self.analytics = analytics
        ads.onReadinessChange = { [weak self] in self?.updateReadiness() }
    }

    private func updateReadiness() {
        isRewardedReady = ads.isReady(.rewarded)
    }

    /// GameServices passes the ad's start and end on to this.
    func setShowingAd(_ showing: Bool) {
        isShowingAd = showing
    }

    // MARK: Facts

    /// The higher of the level being played and what is already finished.
    func progressLevel(currentLevel: Int?) -> Int {
        var progress = max(currentLevel ?? 0, save.data.highestLevelFinished)
        if config.values.ads.endlessRunsCountAsLevels {
            progress = max(progress, save.data.endlessRunsFinished)
        }
        return progress
    }

    private func makeContext(currentLevel: Int?) -> AdContext {
        return AdContext(
            progressLevel: progressLevel(currentLevel: currentLevel),
            now: Date().timeIntervalSince1970,
            isPass: store.isPass,
            hasRemoveAds: store.hasRemoveAds
        )
    }

    /// Call when a level starts and on every move.
    func notePlay() {
        history.recordPlay()
    }

    // MARK: Interstitial

    /// Call at the end of a level and wait for it, then make the result buttons tappable.
    /// For an endless game over, save the run first (Economy.recordEndlessRun).
    /// Returns true if an ad was really shown.
    @discardableResult
    /// True when levelEnded would show an interstitial now (rules allow it and one is loaded). The game lays its
    /// curtain before the ad covers the screen, so the board never flashes back when the ad closes (R01 B-021).
    func wouldShowInterstitial(_ trigger: AdTrigger, level: Int?) -> Bool {
        let context = makeContext(currentLevel: level)
        guard case .show = AdPacer.interstitial(trigger: trigger, context: context, history: history, rules: config.values.ads) else {
            return false
        }
        return ads.isReady(.interstitial)
    }

    func levelEnded(_ trigger: AdTrigger, level: Int?) async -> Bool {
        let context = makeContext(currentLevel: level)
        history.clampFutureTimes(now: context.now)
        let decision = AdPacer.interstitial(
            trigger: trigger, context: context, history: history, rules: config.values.ads)
        // Every finished game counts toward gamesBetweenInterstitials; a revive does not end the game.
        let endsGame: Bool = trigger == .levelWon || trigger == .levelFailed || trigger == .endlessGameOver
        #if DEBUG
        let reviewDecidedAt: String = ReviewTools.seconds()
        let reviewMode: String = reviewModeName(level: level, trigger: trigger)
        #endif
        switch decision {
        case .skip(let reason):
            #if DEBUG
            reviewLog("interstitial", level: level, mode: reviewMode, result: "skipped",
                      reason: reviewWhy(reason, context: context) + " trigger=\(trigger.rawValue)", at: reviewDecidedAt)
            #endif
            analytics.log(.adSkipped(kind: FullScreenAdKind.interstitial.rawValue, reason: reason.rawValue))
            if endsGame { history.recordGameWithoutInterstitial() }
            return false
        case .show:
            let shown = await ads.showInterstitial()
            #if DEBUG
            reviewLog("interstitial", level: level, mode: reviewMode, result: shown ? "shown" : "skipped",
                      reason: (shown ? "allowed (rules passed: \(reviewSpacing(context)))" : "noAdLoaded (rules allowed, no interstitial was ready)")
                        + " trigger=\(trigger.rawValue)", at: reviewDecidedAt)
            #endif
            if shown {
                history.recordInterstitial(at: Date().timeIntervalSince1970)
                analytics.log(.adShown(kind: FullScreenAdKind.interstitial.rawValue, placement: trigger.rawValue))
            } else {
                analytics.log(.adNotReady(kind: FullScreenAdKind.interstitial.rawValue))
                if endsGame { history.recordGameWithoutInterstitial() }
            }
            return shown
        }
    }

    // MARK: Rewarded

    /// Give the reward only for `.earned`. Start it only from a button that names the reward.
    func watchRewarded(_ placement: RewardedPlacement) async -> RewardedOutcome {
        #if DEBUG
        let reviewDecidedAt: String = ReviewTools.seconds()
        let reviewMode: String = reviewModeName(level: nil, trigger: nil)
        #endif
        guard AdPacer.rewarded(rules: config.values.ads).shouldShow else {
            #if DEBUG
            reviewLog("rewarded", level: nil, mode: reviewMode, result: "skipped",
                      reason: "disabledRemotely (rewarded switched off in remote config) placement=\(placement.rawValue)",
                      at: reviewDecidedAt)
            #endif
            return .notAvailable
        }
        await waitForRewardedAd(seconds: 5)
        let outcome = await ads.showRewarded()
        #if DEBUG
        switch outcome {
        case .earned:
            reviewLog("rewarded", level: nil, mode: reviewMode, result: "shown",
                      reason: "playerChose (watched to the end, reward earned) placement=\(placement.rawValue)", at: reviewDecidedAt)
        case .closedEarly:
            reviewLog("rewarded", level: nil, mode: reviewMode, result: "shown",
                      reason: "playerChose (closed early, no reward) placement=\(placement.rawValue)", at: reviewDecidedAt)
        case .notAvailable:
            reviewLog("rewarded", level: nil, mode: reviewMode, result: "skipped",
                      reason: "noAdLoaded (no rewarded ad ready after waiting 3 s) placement=\(placement.rawValue)", at: reviewDecidedAt)
        }
        #endif
        switch outcome {
        case .earned, .closedEarly:
            history.recordRewarded(at: Date().timeIntervalSince1970)
            analytics.log(.adShown(kind: FullScreenAdKind.rewarded.rawValue, placement: placement.rawValue))
            analytics.log(.rewardedFinished(placement: placement.rawValue, earned: outcome == .earned))
        case .notAvailable:
            analytics.log(.adNotReady(kind: FullScreenAdKind.rewarded.rawValue))
        }
        return outcome
    }

    /// Right after the consent flow the SDK is still starting and loading, so give the ad a moment to arrive.
    /// Sleeps in 100 ms steps; the main actor stays free in between.
    private func waitForRewardedAd(seconds: Double) async {
        var waited: Double = 0
        while !ads.isReady(.rewarded), waited < seconds, !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 100_000_000)
            waited += 0.1
        }
        updateReadiness()
    }

    func canOfferEndlessContinue(usedThisRun: Int) -> Bool {
        return AdPacer.endlessContinue(usedThisRun: usedThisRun, rules: config.values.ads).shouldShow
    }

    // MARK: App open

    func appDidEnterBackground() {
        backgroundedAt = Date()
    }

    /// Call when the scene becomes active. Does nothing on a cold launch, because `backgroundedAt` is then empty.
    func appDidBecomeActive() async {
        guard let leftAt = backgroundedAt else {
            #if DEBUG
            reviewLog("appOpen", level: nil, mode: reviewModeName(level: nil, trigger: nil), result: "skipped",
                      reason: "appLaunch (became active without a background before: cold launch never shows an ad)")
            #endif
            return
        }
        backgroundedAt = nil
        guard !isInGame, !ads.isShowingFullScreenAd else {
            #if DEBUG
            reviewLog("appOpen", level: nil, mode: reviewModeName(level: nil, trigger: nil), result: "skipped",
                      reason: isInGame ? "inGame (never over a board)" : "fullScreenAdShowing (another ad is on screen)")
            #endif
            return
        }
        let now = Date()
        let context = makeContext(currentLevel: nil)
        history.clampFutureTimes(now: context.now)
        let decision = AdPacer.appOpen(
            awaySeconds: now.timeIntervalSince(leftAt),
            dayNumber: DayClock.dayNumber(of: now, installedAt: save.data.installedAt),
            context: context,
            history: history,
            rules: config.values.ads
        )
        #if DEBUG
        let reviewDecidedAt: String = ReviewTools.seconds()
        let reviewMode: String = reviewModeName(level: nil, trigger: nil)
        #endif
        guard decision.shouldShow, !isInGame else {
            #if DEBUG
            if case .skip(let reason) = decision {
                reviewLog("appOpen", level: nil, mode: reviewMode, result: "skipped",
                          reason: reviewWhy(reason, context: context,
                                            away: now.timeIntervalSince(leftAt),
                                            day: DayClock.dayNumber(of: now, installedAt: save.data.installedAt)),
                          at: reviewDecidedAt)
            } else {
                reviewLog("appOpen", level: nil, mode: reviewMode, result: "skipped",
                          reason: "inGame (a board opened while deciding)", at: reviewDecidedAt)
            }
            #endif
            return
        }
        let shown = await ads.showAppOpen()
        #if DEBUG
        reviewLog("appOpen", level: nil, mode: reviewMode, result: shown ? "shown" : "skipped",
                  reason: shown ? "allowed (away \(Int(now.timeIntervalSince(leftAt))) s, \(reviewSpacing(context)))"
                    : "noAdLoaded (rules allowed, no app-open ad was ready)", at: reviewDecidedAt)
        #endif
        if shown {
            history.recordAppOpen(at: Date().timeIntervalSince1970)
            analytics.log(.adShown(kind: FullScreenAdKind.appOpen.rawValue, placement: "return"))
        } else {
            analytics.log(.adNotReady(kind: FullScreenAdKind.appOpen.rawValue))
        }
    }

    // MARK: Banner

    func showsBanner(currentLevel: Int?) -> Bool {
        #if DEBUG
        reviewLogBanner(currentLevel: currentLevel)
        #endif
        return AdPacer.banner(context: makeContext(currentLevel: currentLevel), rules: config.values.ads).shouldShow
    }

    /// Space to keep free under the board. Read it once when the play screen opens and keep it for that level.
    func reservedBannerHeight(width: CGFloat) -> CGFloat {
        guard AdPacer.reservesBannerSpace(isPass: store.isPass, hasRemoveAds: store.hasRemoveAds) else { return 0 }
        return ads.bannerHeight(forWidth: width)
    }
    #if DEBUG
    // MARK: R01 review tooling (-adlog, docs/review/R01-CONTRACT.md). Logging only: no decision reads anything here.

    /// The banner is asked on every redraw of the play screen, so only a changed answer is logged.
    private static var reviewLastBanner: String = ""

    private func reviewLogBanner(currentLevel: Int?) {
        guard ReviewTools.logsAds else { return }
        let context = makeContext(currentLevel: currentLevel)
        let decision = AdPacer.banner(context: context, rules: config.values.ads)
        let mode: String = reviewModeName(level: currentLevel, trigger: nil)
        let key: String = "\(currentLevel ?? -1) \(mode) \(decision)"
        guard key != Self.reviewLastBanner else { return }
        Self.reviewLastBanner = key
        switch decision {
        case .show:
            reviewLog("banner", level: currentLevel, mode: mode, result: "shown",
                      reason: "allowed (progress \(context.progressLevel) >= bannerFromLevel \(config.values.ads.bannerFromLevel); the slot asks the SDK for a banner)")
        case .skip(let reason):
            reviewLog("banner", level: currentLevel, mode: mode, result: "skipped", reason: reviewWhy(reason, context: context))
        }
    }

    /// journey when a level is known, classic for an endless game over, else the mode of the board on screen
    /// (daily or classic), or menu when no board is open.
    private func reviewModeName(level: Int?, trigger: AdTrigger?) -> String {
        if trigger == .endlessGameOver { return "classic" }
        if level != nil { return "journey" }
        return isInGame ? ReviewTools.playMode : "menu"
    }

    private func reviewLog(_ kind: String, level: Int?, mode: String, result: String, reason: String, at time: String? = nil) {
        guard ReviewTools.logsAds else { return }
        let shownLevel: Int = level ?? (isInGame ? ReviewTools.playLevel : nil) ?? progressLevel(currentLevel: nil)
        ReviewTools.log("[ADS] t=\(time ?? ReviewTools.seconds()) level=\(shownLevel) mode=\(mode) kind=\(kind) result=\(result) reason=\(reason)")
    }

    /// Where the spacing rules stand now (for a "shown" line).
    private func reviewSpacing(_ context: AdContext) -> String {
        let since: String = history.lastFullScreenAt.map { "\(Int(context.now - $0)) s" } ?? "never"
        let gap: Int = Int(AdPacer.requiredGap(progressLevel: context.progressLevel, rules: config.values.ads))
        return "progress \(context.progressLevel), last full-screen ad \(since) ago, gap \(gap) s"
    }

    /// The real AdPacer branch, in words, with the numbers it compared.
    private func reviewWhy(_ reason: AdSkipReason, context: AdContext, away: TimeInterval? = nil, day: Int? = nil) -> String {
        let rules: AdRules = config.values.ads
        let past: AdHistory = history
        switch reason {
        case .midLevel:
            return "midLevel (never in the middle of a level)"
        case .appLaunch:
            return "appLaunch (never on a cold launch)"
        case .levelContinues:
            return "levelContinues (revived, the level goes on)"
        case .pass:
            return "pass (pass owner: no ads)"
        case .removeAds:
            return "removeAds (Remove Ads owner)"
        case .disabledRemotely:
            return "disabledRemotely (switched off in remote config)"
        case .goodwillLevels:
            return "goodwillLevels (first levels free: progress \(context.progressLevel) < firstAdLevel \(rules.firstAdLevel))"
        case .twoInARow:
            return "twoInARow (no play since the last full-screen ad)"
        case .afterRewarded:
            let since: String = past.lastRewardedAt.map { "\(Int(context.now - $0))" } ?? "?"
            return "afterRewarded (cooldown: \(since) s since a rewarded ad < \(Int(rules.afterRewardedGapSeconds)) s)"
        case .tooSoon:
            let since: String = past.lastFullScreenAt.map { "\(Int(context.now - $0))" } ?? "?"
            let gap: Int = Int(AdPacer.requiredGap(progressLevel: context.progressLevel, rules: rules))
            return "tooSoon (cooldown: \(since) s since the last full-screen ad < \(gap) s)"
        case .tooFewGames:
            let games: Int = (past.gamesSinceLastInterstitial ?? 0) + 1
            let need: Int = AdPacer.requiredGames(progressLevel: context.progressLevel, rules: rules)
            return "tooFewGames (\(games) finished games since the last interstitial < \(need))"
        case .belowBannerLevel:
            return "belowBannerLevel (progress \(context.progressLevel) < bannerFromLevel \(rules.bannerFromLevel))"
        case .tooEarlyInLife:
            return "tooEarlyInLife (install day \(day ?? 0) < appOpenFromDay \(rules.appOpenFromDay))"
        case .notAwayLongEnough:
            return "notAwayLongEnough (away \(Int(away ?? 0)) s < \(Int(rules.appOpenAwaySeconds)) s)"
        case .continueLimit:
            return "continueLimit (keep-going offers used up this run)"
        }
    }
    #endif
}
