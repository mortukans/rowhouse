import XCTest

/// Owner request 2026-12-26: a video ad (interstitial) only every 5 levels, and every 3 levels from level 50.
/// Real AdPacer, AdRules and the bundled remote_config.json; the AdDirector steps (decide, then record the ad or
/// count the game) are COPIED from AdDirector.levelEnded.
final class RowhouseAdPacingTests: XCTestCase {

    private func bundledRules() throws -> AdRules {
        let data: Data = try RowhouseTestData.data("remote_config")
        let object: [String: Any] = try XCTUnwrap(RemoteConfig.dictionary(from: data))
        let values: RemoteConfigValues = try XCTUnwrap(RemoteConfig.decode(object), "remote_config.json does not decode")
        return values.sanitised().ads
    }

    /// Plays levels `from...to` in order, `secondsPerLevel` apart, every ad loads. Returns the levels that end with
    /// an interstitial.
    private func levelsWithAds(from first: Int, to last: Int, start history: AdHistory = AdHistory(),
                               secondsPerLevel: TimeInterval = 120, rules: AdRules) -> [Int] {
        var past: AdHistory = history
        var now: TimeInterval = 1_000_000
        var shown: [Int] = []
        for level in first...last {
            past.recordPlay()
            now += secondsPerLevel
            let context = AdContext(progressLevel: level, now: now)
            // COPY of AdDirector.levelEnded: show and record, or count the game.
            if AdPacer.interstitial(trigger: .levelWon, context: context, history: past, rules: rules) == .show {
                past.recordInterstitial(at: now)
                shown.append(level)
            } else {
                past.recordGameWithoutInterstitial()
            }
        }
        return shown
    }

    func testBundledConfigHasTheOwnersNumbers() throws {
        let rules: AdRules = try bundledRules()
        XCTAssertEqual(rules.gamesBetweenInterstitials, 5)
        XCTAssertEqual(rules.denseGamesFromLevel, 50)
        XCTAssertEqual(rules.denseGamesBetweenInterstitials, 3)
    }

    /// New install: first ad after level 4 (as before), then every 5th level; from level 50 every 3rd.
    func testEveryFifthLevelThenEveryThirdFromLevel50() throws {
        let shown: [Int] = levelsWithAds(from: 1, to: 64, rules: try bundledRules())
        XCTAssertEqual(shown, [4, 9, 14, 19, 24, 29, 34, 39, 44, 49, 52, 55, 58, 61, 64])
    }

    /// A save from before this rule (no count yet): the next allowed ad may come, then the count starts.
    func testOldSaveStartsCountingAtItsNextAd() throws {
        var old = AdHistory()
        old.recordInterstitial(at: 0)
        old.gamesSinceLastInterstitial = nil
        let shown: [Int] = levelsWithAds(from: 20, to: 31, start: old, rules: try bundledRules())
        XCTAssertEqual(shown, [20, 25, 30])
    }

    /// A lost level counts as a finished game; a revive does not end the game and does not count.
    func testLostLevelsCountRevivesDoNot() throws {
        let rules: AdRules = try bundledRules()
        var past = AdHistory()
        past.recordInterstitial(at: 0)
        past.recordPlay()
        for _ in 0..<4 { past.recordGameWithoutInterstitial() }
        let context = AdContext(progressLevel: 30, now: 10_000)
        XCTAssertEqual(AdPacer.interstitial(trigger: .levelRevived, context: context, history: past, rules: rules),
                       .skip(.levelContinues))
        XCTAssertEqual(AdPacer.interstitial(trigger: .levelFailed, context: context, history: past, rules: rules), .show,
                       "the 5th finished game, a lost one, may end with the ad")
    }

    /// An ad that was allowed but did not load counts the game, so the next level may try again.
    func testNoAdLoadedTriesAgainNextLevel() throws {
        let rules: AdRules = try bundledRules()
        var past = AdHistory()
        past.recordInterstitial(at: 0)
        for _ in 0..<4 { past.recordGameWithoutInterstitial() }
        past.recordPlay()
        let context = AdContext(progressLevel: 30, now: 10_000)
        XCTAssertEqual(AdPacer.interstitial(trigger: .levelWon, context: context, history: past, rules: rules), .show)
        past.recordGameWithoutInterstitial()   // allowed, but no ad was ready
        XCTAssertEqual(AdPacer.interstitial(trigger: .levelWon, context: context, history: past, rules: rules), .show)
    }

    /// The time gaps still apply on top: fast levels (20 s each) never bring two ads closer than the gap.
    func testTimeGapStillApplies() throws {
        let rules: AdRules = try bundledRules()
        let shown: [Int] = levelsWithAds(from: 50, to: 62, secondsPerLevel: 10, rules: rules)
        for (a, b) in zip(shown, shown.dropFirst()) {
            XCTAssertGreaterThanOrEqual(Double(b - a) * 10, rules.denseMinGapSeconds)
            XCTAssertGreaterThanOrEqual(b - a, 3)
        }
    }

    /// The count is for interstitials only: the app-open ad after a long time away is not held back by it.
    func testAppOpenAdIsNotCountedByGames() throws {
        let rules: AdRules = try bundledRules()
        var past = AdHistory()
        past.recordInterstitial(at: 0)
        past.recordPlay()
        let context = AdContext(progressLevel: 30, now: 100_000)
        XCTAssertEqual(AdPacer.appOpen(awaySeconds: rules.appOpenAwaySeconds, dayNumber: 3, context: context,
                                       history: past, rules: rules), .show)
    }

    /// Kit default stays "every game" so other apps on the kit do not change.
    func testKitDefaultIsEveryGame() {
        XCTAssertEqual(AdRules().gamesBetweenInterstitials, 1)
        XCTAssertEqual(AdRules().denseGamesBetweenInterstitials, 1)
    }

    /// Old saves decode: the count is optional.
    func testHistoryWithoutTheCountDecodes() throws {
        let json: Data = Data("{\"playedSinceLastFullScreenAd\":true,\"lastInterstitialAt\":5}".utf8)
        let history: AdHistory = try JSONDecoder().decode(AdHistory.self, from: json)
        XCTAssertNil(history.gamesSinceLastInterstitial)
        XCTAssertEqual(history.lastInterstitialAt, 5)
    }
}
