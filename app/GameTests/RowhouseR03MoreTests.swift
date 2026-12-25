import XCTest

/// GameMode raw value (PlaySession.swift is app code, not in this target).
private let moreDaily: String = "daily"

/// Counts what an AdSlot does: loads asked of the "SDK" and readiness changes sent to the director.
@MainActor
private final class SlotProbe {
    var loads: Int = 0
    var changes: Int = 0
    var errors: Int = 0
    /// The first `failFirst` loads throw, like an SDK with no ad yet.
    var failFirst: Int = 0
    /// Called inside the slot's own onChange.
    var onChange: (() -> Void)?
}

private struct NoAdYet: Error {}

/// R03, second batch: rows of review-R02/ISSUES.csv that were NOT TESTED, as far as this target reaches them.
///
/// Real here: AdPacer, AdRules, RemoteConfig (bundled file + a "debug" file with other numbers), AdSlot, Economy,
/// SaveStore, DayClock, RowhouseGenerator.dayNumber, RowhouseProgress.
/// NOT here: AdDirector, ConsentManager, AdMobAdsManager, Notifications and every view (StoreKit, UMP, AdMob,
/// UserNotifications, SwiftUI). Where a rule lives there, its few lines are COPIED below (marked COPY, with the place
/// they come from); if that code changes, change the copy too.
@MainActor
final class RowhouseR03MoreTests: XCTestCase {

    // MARK: Helpers

    private func makeFolder() -> URL {
        return FileManager.default.temporaryDirectory.appendingPathComponent("r03more-\(UUID().uuidString)")
    }

    /// The bundled Resources/remote_config.json, as a dictionary.
    private func bundledConfigObject() throws -> [String: Any] {
        let data: Data = try RowhouseTestData.data("remote_config")
        return try XCTUnwrap(RemoteConfig.dictionary(from: data), "remote_config.json is not a JSON object")
    }

    /// What RemoteConfig.init / refresh make of the bundled file with `override` on top (same static helpers).
    private func configValues(_ override: [String: Any] = [:]) throws -> RemoteConfigValues {
        let merged: [String: Any] = RemoteConfig.merge(try bundledConfigObject(), with: override)
        let decoded: RemoteConfigValues = try XCTUnwrap(RemoteConfig.decode(merged), "config does not decode")
        return decoded.sanitised()
    }

    /// A real RemoteConfig whose "bundle" is a temp folder holding the bundled file with `override` merged in:
    /// the same as a Debug build shipping a remote_config.json with other numbers.
    private func makeConfig(_ override: [String: Any]) throws -> RemoteConfig {
        let folder: URL = makeFolder()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let merged: [String: Any] = RemoteConfig.merge(try bundledConfigObject(), with: override)
        let data: Data = try JSONSerialization.data(withJSONObject: merged)
        try data.write(to: folder.appendingPathComponent("remote_config.json"))
        let bundle: Bundle = try XCTUnwrap(Bundle(url: folder), "temp folder is not usable as a bundle")
        return RemoteConfig(bundle: bundle, hostedURL: nil)
    }

    /// A local wall-clock time in the calendar the game uses (DayClock: Gregorian, phone time zone).
    private func local(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) throws -> Date {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = hour
        parts.minute = minute
        parts.second = second
        return try XCTUnwrap(DayClock.calendar.date(from: parts))
    }

    /// Polls `condition` on the main actor (the slot's load Task runs in between) until true or `seconds` pass.
    private func waitUntil(seconds: Double, _ condition: () -> Bool) async -> Bool {
        let end: Date = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() > end { return false }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return true
    }

    private func makeSlot(lifetime: TimeInterval, probe: SlotProbe) -> AdSlot<Int> {
        return AdSlot<Int>(
            lifetime: lifetime,
            loader: {
                probe.loads += 1
                if probe.loads <= probe.failFirst { throw NoAdYet() }
                return probe.loads
            },
            onError: { _ in probe.errors += 1 },
            onChange: {
                probe.changes += 1
                probe.onChange?()
            }
        )
    }

    /// Asks for an ad and runs `work` in the very call in which the slot says "ready". A short-lived ad cannot get old
    /// in between, however late a slow machine polls. False when no ad got ready.
    private func whenReady(_ slot: AdSlot<Int>, _ probe: SlotProbe, ask: () -> Void,
                           work: @escaping () -> Void = {}) async -> Bool {
        probe.onChange = {
            guard slot.isReady else { return }
            probe.onChange = nil
            work()
        }
        ask()
        return await waitUntil(seconds: 20) { probe.onChange == nil }
    }

    /// COPY of the app-open slot lifetime in AdMobAdsManager.makeSlots (`4 * hour`).
    private let appOpenAdLifetime: TimeInterval = 4 * 3_600

    /// COPY of RowhouseShell.isInGameRoute (R01 B-058): the flags and the route kinds that count as "in game".
    private func isInGameRoute(showsHowToPlay: Bool, showsPass: Bool, showsSettings: Bool, routeIsBoard: Bool) -> Bool {
        if showsHowToPlay || showsPass || showsSettings { return true }
        return routeIsBoard
    }

    /// COPY of the order in AdDirector.appDidBecomeActive: `guard !isInGame` comes before the pacer is asked.
    private func appOpenShows(isInGame: Bool, decision: AdDecision) -> Bool {
        guard !isInGame else { return false }
        return decision.shouldShow
    }

    /// COPY of canWatchRewarded in RowhouseShell / RowhousePlayScreen (R01 B-006).
    private func canWatchRewarded(rules: AdRules, isRewardedReady: Bool, canAskFirst: Bool) -> Bool {
        return rules.rewardedEnabled && (isRewardedReady || canAskFirst)
    }

    /// COPY of the pass-light fallback (RowhousePlayScreen.activeSkin, RowhouseShell.activeSkin,
    /// RowhouseBoardModel.windowLight, OnboardingModel) with RHSkin.isPassOnly = "no coin price in RowhouseRules.skins".
    private func activeSkin(selected: String, isPass: Bool) -> String {
        guard let entry = RowhouseRules.skins.first(where: { $0.id == selected }) else { return "candle" }
        if entry.price == nil && !isPass { return "candle" }
        return entry.id
    }

    /// RowhouseBoardModel.savedState(): the real rule.
    private func restorable(_ progress: RowhouseProgress, mode: String, level: Int, day: Int) -> RowhouseState? {
        return progress.restorable(mode: mode, level: level, day: day)
    }

    /// COPY of RowhouseShell.playDaily(): an open Daily of another day is dropped and the toast shows. Returns true
    /// when the toast would show.
    private func playDaily(_ progress: inout RowhouseProgress, now: Date) -> Bool {
        let today: Int = RowhouseGenerator.dayNumber(for: now, calendar: DayClock.calendar)
        if let open = progress.openGames[moreDaily], open.day != today {
            progress.clearOpenGame(mode: moreDaily)
            return true
        }
        return false
    }

    /// COPY of DailyGiftSheet.coins(nextGiftCoins:rules:hasPass:) (R01 B-054).
    private func giftShown(nextGiftCoins: Int, rules: EconomyRules, hasPass: Bool) -> Int {
        return hasPass ? max(nextGiftCoins, rules.passDailyCoins) : nextGiftCoins
    }

    // MARK: R01-01 app-open ad

    /// R01-01: the bundled away time is shorter than the app-open ad's 4 h lifetime, so an ad loaded before leaving
    /// can still be shown on return (with away = lifetime it never could). Day 2 counts from the install day.
    func testR01_01_bundledAwayTimeLeavesAWindowBeforeTheAdExpires() throws {
        let values: RemoteConfigValues = try configValues()
        XCTAssertEqual(values.ads.appOpenAwaySeconds, 7_200)
        XCTAssertLessThan(values.ads.appOpenAwaySeconds, appOpenAdLifetime, "away time must be shorter than the ad lifetime")
        XCTAssertEqual(values.ads.appOpenFromDay, 2)

        let installed: Date = try local(2026, 12, 23, 10, 0)
        XCTAssertEqual(DayClock.dayNumber(of: try local(2026, 12, 23, 23, 0), installedAt: installed), 1)
        XCTAssertEqual(DayClock.dayNumber(of: try local(2026, 12, 24, 0, 30), installedAt: installed), 2)
    }

    /// R01-01: a Debug config with 1800 s away flows through RemoteConfig and the pacer. Day 2, progress 10: an
    /// app-open ad after 1800 s away, none after 1799 s, none on the install day, none in the first levels.
    /// 120 s is guarded up to 1800 s (sanitised). After more than 4 h the rules still say yes (the ad itself may
    /// have expired: see testR01_02_expiredAdIsNotHandedOutAndIsReloadedOnReturn, "no ad, no freeze").
    func testR01_01_debugAwayTimeOf1800SecondsOnDay2() throws {
        let ads: [String: Any] = ["appOpenAwaySeconds": 1_800]
        let rules: AdRules = try configValues(["ads": ads]).ads
        XCTAssertEqual(rules.appOpenAwaySeconds, 1_800)
        let tooShort: [String: Any] = ["appOpenAwaySeconds": 120]
        XCTAssertEqual(try configValues(["ads": tooShort]).ads.appOpenAwaySeconds, 1_800, "guarded to 1800 s")

        let now: TimeInterval = 2_000_000_000
        let context = AdContext(progressLevel: 10, now: now, isPass: false, hasRemoveAds: false)
        var history = AdHistory()
        history.recordInterstitial(at: now - 3_000)
        history.recordPlay()

        func open(_ away: TimeInterval, day: Int, progress: Int = 10) -> AdDecision {
            var asked: AdContext = context
            asked.progressLevel = progress
            return AdPacer.appOpen(awaySeconds: away, dayNumber: day, context: asked, history: history, rules: rules)
        }
        XCTAssertEqual(open(1_800, day: 2), .show)
        XCTAssertEqual(open(1_799, day: 2), .skip(.notAwayLongEnough))
        XCTAssertEqual(open(1_800, day: 1), .skip(.tooEarlyInLife))
        XCTAssertEqual(open(1_800, day: 2, progress: 3), .skip(.goodwillLevels))
        XCTAssertEqual(open(4 * 3_600 + 60, day: 2), .show)
        XCTAssertEqual(AdPacer.appOpen(awaySeconds: nil, dayNumber: 2, context: context, history: history, rules: rules),
                       .skip(.appLaunch), "cold launch never")
    }

    // MARK: R01-02 ad lifetime

    /// R01-02 (Debug lifetime, shortened to 1 s): an ad older than its lifetime is not ready and not handed out
    /// (take() is nil: no ad, nothing waits), and refreshExpired() on return loads a new one, so the ad button
    /// comes back. Readiness changes reach the director (onChange). Nothing here has to happen within the lifetime:
    /// "ready" is read inside onChange (whenReady), and a late look only finds the ad older.
    func testR01_02_expiredAdIsNotHandedOutAndIsReloadedOnReturn() async throws {
        let lifetime: TimeInterval = 1
        let probe = SlotProbe()
        let slot: AdSlot<Int> = makeSlot(lifetime: lifetime, probe: probe)
        let askedAt = Date()
        let loaded: Bool = await whenReady(slot, probe, ask: { slot.loadIfNeeded() })
        XCTAssertTrue(loaded, "first ad never loaded, or the director did not hear that it is ready")
        XCTAssertEqual(probe.loads, 1)
        let changesAfterLoad: Int = probe.changes
        XCTAssertGreaterThan(changesAfterLoad, 0, "the director must hear that an ad is ready")

        let expired: Bool = await waitUntil(seconds: 20) { !slot.isReady }
        XCTAssertTrue(expired, "an ad past its lifetime is not ready")
        XCTAssertGreaterThanOrEqual(Date().timeIntervalSince(askedAt), lifetime, "not ready before its lifetime ended")
        XCTAssertEqual(probe.loads, 1)

        var taken: [Int?] = []
        let reloaded: Bool = await whenReady(slot, probe, ask: { slot.refreshExpired() }, work: {
            taken = [slot.take(), slot.take()]
        })
        XCTAssertTrue(reloaded, "the expired ad was not replaced")
        XCTAssertEqual(probe.loads, 2)
        XCTAssertGreaterThan(probe.changes, changesAfterLoad)
        XCTAssertEqual(taken, [2, nil], "the new ad is handed out, once")

        // Expired and asked for directly (app-open after more than its lifetime away): nothing, at once.
        let third: Bool = await whenReady(slot, probe, ask: { slot.loadIfNeeded() })
        XCTAssertTrue(third)
        let thirdExpired: Bool = await waitUntil(seconds: 20) { !slot.isReady }
        XCTAssertTrue(thirdExpired)
        XCTAssertNil(slot.take(), "an expired ad is never shown")
        let fourth: Bool = await whenReady(slot, probe, ask: { slot.loadIfNeeded() })
        XCTAssertTrue(fourth, "the next ask loads a fresh one")
        XCTAssertEqual(probe.loads, 4)
    }

    /// R01-02: while the app stays open, a loaded ad is swapped for a new one before it expires (AdSlot
    /// scheduleRefresh: lifetime - 60 s, at least 30 s). Lifetime 31 s: the refresh comes at 30 s and the slot is
    /// ready the whole time. Slow on purpose (about 30 s).
    func testR01_02_loadedAdIsSwappedBeforeItExpires() async throws {
        let probe = SlotProbe()
        let slot: AdSlot<Int> = makeSlot(lifetime: 31, probe: probe)
        slot.loadIfNeeded()
        let loaded: Bool = await waitUntil(seconds: 2) { slot.isReady }
        XCTAssertTrue(loaded)
        XCTAssertEqual(probe.loads, 1)

        let swapped: Bool = await waitUntil(seconds: 40) { probe.loads >= 2 && slot.isReady }
        XCTAssertTrue(swapped, "the ad was not refreshed before its lifetime ended")
        XCTAssertEqual(probe.loads, 2)
        XCTAssertTrue(slot.isReady)
        XCTAssertEqual(slot.take(), 2, "the fresh ad is the one handed out")
    }

    // MARK: B-006 consent and rewarded offers

    /// B-006 (Daily-only and Classic-only players): the consent questions are due after the third finished game of
    /// any kind. Three Daily Blocks won on three days (Economy.recordDailyWin) or three Classic runs ended
    /// (Economy.recordEndlessRun), with no street level, make it due; two do not. Uses the real rule
    /// RemoteConfigValues.isConsentDue that GameServices.isConsentDue / askConsentIfDue call.
    func testB006_consentIsDueAfterTheThirdDailyOrClassicGame() throws {
        let config: RemoteConfig = try makeConfig([:])
        let values: RemoteConfigValues = config.values
        XCTAssertEqual(values.consentAfterLevel, 3)

        // Daily only.
        let dailySave = SaveStore(folder: makeFolder())
        let dailyEconomy = Economy(save: dailySave, config: config, analytics: ConsoleAnalytics())
        func dailyDue() -> Bool {
            return values.isConsentDue(progressLevel: dailySave.data.highestLevelFinished,
                                       dailyBlocksDone: dailySave.data.dailyDoneKeys.count,
                                       classicRunsDone: dailySave.data.endlessRunsFinished)
        }
        XCTAssertFalse(dailyDue())
        dailyEconomy.recordDailyWin(now: try local(2026, 12, 20, 12, 0))
        dailyEconomy.recordDailyWin(now: try local(2026, 12, 20, 18, 0)) // same day: counted once
        dailyEconomy.recordDailyWin(now: try local(2026, 12, 21, 12, 0))
        XCTAssertEqual(dailySave.data.dailyDoneKeys.count, 2)
        XCTAssertFalse(dailyDue(), "two Daily Blocks: not yet")
        dailyEconomy.recordDailyWin(now: try local(2026, 12, 22, 12, 0))
        XCTAssertTrue(dailyDue(), "third Daily Block: the questions come")

        // Classic only.
        let classicSave = SaveStore(folder: makeFolder())
        let classicEconomy = Economy(save: classicSave, config: config, analytics: ConsoleAnalytics())
        func classicDue() -> Bool {
            return values.isConsentDue(progressLevel: classicSave.data.highestLevelFinished,
                                       dailyBlocksDone: classicSave.data.dailyDoneKeys.count,
                                       classicRunsDone: classicSave.data.endlessRunsFinished)
        }
        classicEconomy.recordEndlessRun(mode: "endless", score: 100)
        classicEconomy.recordEndlessRun(mode: "endless", score: 50)
        XCTAssertFalse(classicDue(), "two Classic runs: not yet")
        classicEconomy.recordEndlessRun(mode: "endless", score: 10)
        XCTAssertTrue(classicDue(), "third Classic run: the questions come")

        // Street only: after level 3, not after level 2.
        XCTAssertFalse(values.isConsentDue(progressLevel: 2, dailyBlocksDone: 0, classicRunsDone: 0))
        XCTAssertTrue(values.isConsentDue(progressLevel: 3, dailyBlocksDone: 0, classicRunsDone: 0))
        // Mixed games do not add up (highest count wins), as in the app.
        XCTAssertFalse(values.isConsentDue(progressLevel: 1, dailyBlocksDone: 1, classicRunsDone: 1))
    }

    /// B-006 (level 1, hints used up): rewarded ads have no first-levels rule and stay on with the pass, so the
    /// "Watch an ad" button shows before consent while the questions can still be asked first (COPY of
    /// canWatchRewarded), and hides only when rewarded is switched off remotely or no ad can come.
    func testB006_rewardedOfferIsThereBeforeConsentOnLevel1() throws {
        let rules: AdRules = try configValues().ads
        XCTAssertEqual(AdPacer.rewarded(rules: rules), .show)
        XCTAssertTrue(canWatchRewarded(rules: rules, isRewardedReady: false, canAskFirst: true), "before consent")
        XCTAssertTrue(canWatchRewarded(rules: rules, isRewardedReady: true, canAskFirst: false), "after consent, ad loaded")
        XCTAssertFalse(canWatchRewarded(rules: rules, isRewardedReady: false, canAskFirst: false), "no ad can come")
        let off: [String: Any] = ["rewardedEnabled": false]
        let offRules: AdRules = try configValues(["ads": off]).ads
        XCTAssertEqual(AdPacer.rewarded(rules: offRules), .skip(.disabledRemotely))
        XCTAssertFalse(canWatchRewarded(rules: offRules, isRewardedReady: true, canAskFirst: true))
    }

    // MARK: B-023 first interstitial after level 4

    /// B-023: with the bundled numbers the consent questions (and with them the ad SDK start) come after level 3,
    /// a whole level before the first interstitial is allowed: level 3 end skips (first levels free), level 4 end
    /// shows on a fresh history.
    func testB023_consentComesOneLevelBeforeTheFirstInterstitial() throws {
        let values: RemoteConfigValues = try configValues()
        XCTAssertLessThan(values.consentAfterLevel, values.ads.firstAdLevel)
        XCTAssertTrue(values.isConsentDue(progressLevel: values.ads.firstAdLevel - 1, dailyBlocksDone: 0, classicRunsDone: 0))

        let now: TimeInterval = 2_000_000_000
        let fresh = AdHistory()
        let level3 = AdContext(progressLevel: 3, now: now, isPass: false, hasRemoveAds: false)
        let level4 = AdContext(progressLevel: 4, now: now, isPass: false, hasRemoveAds: false)
        XCTAssertEqual(AdPacer.interstitial(trigger: .levelWon, context: level3, history: fresh, rules: values.ads),
                       .skip(.goodwillLevels))
        XCTAssertEqual(AdPacer.interstitial(trigger: .levelWon, context: level4, history: fresh, rules: values.ads),
                       .show)
    }

    /// B-023: the interstitial slot starts loading as soon as ads are allowed (setEnabled(true), as
    /// AdMobAdsManager.setForcedAdsAllowed does), and a first load that fails (no ad yet right after the SDK
    /// start) is retried on its own after 4 s, so the slot is filled by the end of level 4 without another call.
    func testB023_slotFillsItselfAfterEnableAndAfterAFailedFirstLoad() async throws {
        let probe = SlotProbe()
        probe.failFirst = 1
        let slot: AdSlot<Int> = makeSlot(lifetime: 3_600, probe: probe)
        slot.setEnabled(false)
        slot.loadIfNeeded()
        try await Task.sleep(nanoseconds: 200_000_000)
        XCTAssertEqual(probe.loads, 0, "nothing loads while ads are not allowed")

        slot.setEnabled(true)
        let failedOnce: Bool = await waitUntil(seconds: 2) { probe.errors == 1 }
        XCTAssertTrue(failedOnce)
        XCTAssertFalse(slot.isReady)

        let filled: Bool = await waitUntil(seconds: 7) { slot.isReady }
        XCTAssertTrue(filled, "the slot did not retry after the failed first load")
        XCTAssertEqual(probe.loads, 2)
        XCTAssertEqual(slot.take(), 2)
    }

    // MARK: B-046 pass light after the pass ended

    /// B-046 (COPY of the fallback used by the play screen / Win screen, shell, board and How to play): a pass-only
    /// light (no coin price) falls back to Candle without the pass; coin lights and Candle stay; with the pass it stays.
    func testB046_passLightFallsBackToCandleWhenThePassEnds() {
        let passOnly: [String] = RowhouseRules.skins.filter { $0.price == nil }.map { $0.id }
        XCTAssertFalse(passOnly.isEmpty, "no pass-only light in RowhouseRules.skins")
        for id in passOnly {
            XCTAssertEqual(activeSkin(selected: id, isPass: false), "candle", "\(id) after the pass ended")
            XCTAssertEqual(activeSkin(selected: id, isPass: true), id, "\(id) with the pass")
        }
        for entry in RowhouseRules.skins where entry.price != nil {
            XCTAssertEqual(activeSkin(selected: entry.id, isPass: false), entry.id)
        }
        XCTAssertEqual(activeSkin(selected: "", isPass: false), "candle")
        XCTAssertEqual(activeSkin(selected: "unknown", isPass: true), "candle")
    }

    // MARK: B-052 midnight while open

    /// B-052: the answers the Street and Daily tabs re-read on NSCalendarDayChanged flip at local midnight: at
    /// 23:59 the gift is taken and the Daily is done; one minute after midnight the gift is ready and the Daily dot
    /// is back (isDailyDone false), and the streak is still alive. A clock moved back to 23:59 pays no second gift.
    func testB052_giftAndDailyDotComeBackAtMidnight() throws {
        let save = SaveStore(folder: makeFolder())
        let economy = Economy(save: save, config: try makeConfig([:]), analytics: ConsoleAnalytics())
        let lateNight: Date = try local(2026, 12, 24, 23, 59)
        let afterMidnight: Date = try local(2026, 12, 25, 0, 1)

        XCTAssertTrue(economy.isDailyGiftReady(now: lateNight))
        XCTAssertGreaterThan(economy.claimDailyGift(now: lateNight), 0)
        XCTAssertEqual(economy.recordDailyWin(now: lateNight), 1)
        XCTAssertFalse(economy.isDailyGiftReady(now: lateNight), "gift taken today")
        XCTAssertTrue(economy.isDailyDone(now: lateNight), "no Daily dot today")

        XCTAssertTrue(economy.isDailyGiftReady(now: afterMidnight), "gift comes back after midnight")
        XCTAssertFalse(economy.isDailyDone(now: afterMidnight), "Daily dot comes back after midnight")
        XCTAssertEqual(economy.currentStreak(now: afterMidnight), 1, "yesterday's Daily keeps the streak alive")

        XCTAssertGreaterThan(economy.claimDailyGift(now: afterMidnight), 0)
        XCTAssertFalse(economy.isDailyGiftReady(now: lateNight), "clock set back: no second gift")
        XCTAssertEqual(economy.claimDailyGift(now: lateNight), 0)
    }

    // MARK: B-054 economy config numbers

    /// B-054: a Debug config with other economy numbers, loaded through RemoteConfig, is what Economy pays, and the
    /// numbers the screens show (COPY of DailyGiftSheet.coins, HelperKind.price, the coin-pack mapping in
    /// GameServices.store.onCoinPurchase) agree with the payment: start coins, hint price, crane price, gift with
    /// and without pass (payGift top-up), pass free hints, coin pack.
    func testB054_debugEconomyNumbersAreWhatScreensShowAndWhatIsPaid() throws {
        let economyOverride: [String: Any] = [
            "startCoins": 200, "hintCost": 35, "boosterCost": 90,
            "coinPackSmall": 700, "coinPackMedium": 1_900, "coinPackLarge": 4_600,
            "dailyGiftCoins": [40, 45], "passDailyCoins": 120, "passFreeHintsPerDay": 2
        ]
        let config: RemoteConfig = try makeConfig(["economy": economyOverride])
        let rules: EconomyRules = config.values.economy
        XCTAssertEqual(rules.hintCost, 35, "the debug config file was not read")
        XCTAssertEqual(rules.boosterCost, 90)
        XCTAssertEqual(rules.dailyGiftCoins, [40, 45])
        XCTAssertEqual(rules.coinPackSmall, 700)

        let save = SaveStore(folder: makeFolder())
        let economy = Economy(save: save, config: config, analytics: ConsoleAnalytics())
        XCTAssertEqual(economy.coins, 200, "start coins")

        // Hint: the helper sheet shows hintCost (HelperKind.price), useHint charges it.
        var before: Int = economy.coins
        let hintDay: Date = try local(2026, 12, 20, 12, 0)
        let source: HintSource? = economy.useHint(level: 1, isPass: false, now: hintDay)
        XCTAssertEqual(source, HintSource.coins)
        XCTAssertEqual(before - economy.coins, rules.hintCost)

        // Crane: the sheet shows boosterCost, buyHelper spends helperPrice = boosterCost.
        before = economy.coins
        XCTAssertTrue(economy.spendCoins(rules.boosterCost, item: "crane"))
        XCTAssertEqual(before - economy.coins, 90)

        // Gift without pass: shown = paid = dailyGiftCoins[0].
        let day1: Date = try local(2026, 12, 21, 12, 0)
        let shown1: Int = giftShown(nextGiftCoins: economy.nextGiftCoins, rules: rules, hasPass: false)
        before = economy.coins
        let paid1: Int = economy.claimDailyGift(now: day1)
        XCTAssertEqual(shown1, 40)
        XCTAssertEqual(paid1, shown1)
        XCTAssertEqual(economy.coins - before, shown1)

        // Gift with pass (RowhouseShell.payGift): shown = max(next, passDailyCoins); claim + top-up = shown.
        let day2: Date = try local(2026, 12, 22, 12, 0)
        let shown2: Int = giftShown(nextGiftCoins: economy.nextGiftCoins, rules: rules, hasPass: true)
        XCTAssertEqual(shown2, 120)
        before = economy.coins
        let paid2: Int = economy.claimDailyGift(now: day2)
        XCTAssertEqual(paid2, 45, "second entry of dailyGiftCoins")
        if shown2 > paid2 { economy.addCoins(shown2 - paid2, source: "daily_gift") }
        XCTAssertEqual(economy.coins - before, shown2, "the pass gift paid is the one shown")

        // Pass free hints per day.
        XCTAssertEqual(economy.freeHintsLeft(isPass: true, now: day2), 2)

        // Coin pack: the shop tile shows coinPackSmall, the purchase pays coinPackSmall.
        before = economy.coins
        XCTAssertTrue(economy.grantPurchasedCoins(rules.coinPackSmall, transactionID: "b054-small"))
        XCTAssertEqual(economy.coins - before, 700)
    }

    // MARK: B-058 app-open ad over Pass / Settings

    /// B-058: with a short away time (the 1800 s floor) on day 2 the pacer says show, so only the in-game gate keeps
    /// the ad off the Pass screen, Settings and How to play (COPY of RowhouseShell.isInGameRoute and the
    /// `guard !isInGame` in AdDirector.appDidBecomeActive). On the plain tabs it may show.
    func testB058_noAppOpenAdOverPassSettingsOrHowToPlay() throws {
        let ads: [String: Any] = ["appOpenAwaySeconds": 1_800]
        let rules: AdRules = try configValues(["ads": ads]).ads
        let now: TimeInterval = 2_000_000_000
        let context = AdContext(progressLevel: 12, now: now, isPass: false, hasRemoveAds: false)
        let decision: AdDecision = AdPacer.appOpen(awaySeconds: 1_900, dayNumber: 2, context: context,
                                                   history: AdHistory(), rules: rules)
        XCTAssertEqual(decision, .show)

        let onPass: Bool = isInGameRoute(showsHowToPlay: false, showsPass: true, showsSettings: false, routeIsBoard: false)
        let onSettings: Bool = isInGameRoute(showsHowToPlay: false, showsPass: false, showsSettings: true, routeIsBoard: false)
        let onHowTo: Bool = isInGameRoute(showsHowToPlay: true, showsPass: false, showsSettings: false, routeIsBoard: false)
        let onBoard: Bool = isInGameRoute(showsHowToPlay: false, showsPass: false, showsSettings: false, routeIsBoard: true)
        let onTabs: Bool = isInGameRoute(showsHowToPlay: false, showsPass: false, showsSettings: false, routeIsBoard: false)
        XCTAssertFalse(appOpenShows(isInGame: onPass, decision: decision), "Pass screen")
        XCTAssertFalse(appOpenShows(isInGame: onSettings, decision: decision), "Settings")
        XCTAssertFalse(appOpenShows(isInGame: onHowTo, decision: decision), "How to play")
        XCTAssertFalse(appOpenShows(isInGame: onBoard, decision: decision), "board")
        XCTAssertTrue(appOpenShows(isInGame: onTabs, decision: decision), "plain tabs")
    }

    // MARK: B-063 Daily across midnight

    /// B-063: a Daily left open at 23:59 belongs to its own day. One minute after midnight playDaily drops it and
    /// shows the toast once; the board guard would not take it back either; the next open shows no toast. A Daily
    /// left in the morning still resumes the same evening. The new day's board is a different deal.
    func testB063_yesterdaysOpenDailyIsDroppedWithAToastOnce() throws {
        let lateNight: Date = try local(2026, 12, 24, 23, 59)
        let afterMidnight: Date = try local(2026, 12, 25, 0, 1)
        let yesterday: Int = RowhouseGenerator.dayNumber(for: lateNight, calendar: DayClock.calendar)
        let today: Int = RowhouseGenerator.dayNumber(for: afterMidnight, calendar: DayClock.calendar)
        XCTAssertEqual(today, yesterday + 1)

        let board: RowhouseState = RowhouseEngine.newGame(RowhouseGenerator.daily(day: yesterday), attempt: 0)
        XCTAssertNotEqual(board, RowhouseEngine.newGame(RowhouseGenerator.daily(day: today), attempt: 0),
                          "each day deals its own board")

        // Kept through the save file, as on a real leave.
        let folder: URL = makeFolder()
        let first = SaveStore(folder: folder)
        var saved = RowhouseProgress()
        saved.openGames[moreDaily] = RowhouseProgress.OpenGame(mode: moreDaily, level: 0, day: yesterday, seed: 0, state: board)
        first.setValue(saved, key: RowhouseProgress.key)
        XCTAssertTrue(first.flush())
        var progress: RowhouseProgress = try XCTUnwrap(
            SaveStore(folder: folder).value(RowhouseProgress.self, key: RowhouseProgress.key))

        XCTAssertEqual(restorable(progress, mode: moreDaily, level: 0, day: yesterday), board, "same day: resumes")
        XCTAssertNil(restorable(progress, mode: moreDaily, level: 0, day: today), "next day: not taken back")

        var sameDay: RowhouseProgress = progress
        let evening: Date = try local(2026, 12, 24, 22, 0)
        let sameDayToast: Bool = playDaily(&sameDay, now: evening)
        XCTAssertFalse(sameDayToast, "same evening: no toast")
        XCTAssertNotNil(sameDay.openGames[moreDaily], "same evening: the game is kept")

        let firstToast: Bool = playDaily(&progress, now: afterMidnight)
        XCTAssertTrue(firstToast, "after midnight: the toast shows")
        XCTAssertNil(progress.openGames[moreDaily])
        let secondToast: Bool = playDaily(&progress, now: afterMidnight)
        XCTAssertFalse(secondToast, "second open: no toast")
    }

    /// B-063 / B-052: the Daily board's day (RowhouseGenerator.dayNumber) and the day keys of the gift and Daily
    /// done (DayClock.key) change at the same moments, every 15 minutes over three days around Christmas.
    func testB063_dailyBoardDayAndDoneKeyTurnOverTogether() throws {
        var time: Date = try local(2026, 12, 23, 22, 0)
        let calendar: Calendar = DayClock.calendar
        for _ in 0..<(4 * 72) {
            let next: Date = time.addingTimeInterval(15 * 60)
            let boardDayChanged: Bool = RowhouseGenerator.dayNumber(for: time, calendar: calendar)
                != RowhouseGenerator.dayNumber(for: next, calendar: calendar)
            let keyChanged: Bool = DayClock.key(for: time, calendar: calendar) != DayClock.key(for: next, calendar: calendar)
            XCTAssertEqual(boardDayChanged, keyChanged, "at \(DayClock.key(for: next)) \(next)")
            time = next
        }
    }
}
