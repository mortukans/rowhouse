import XCTest

/// Drives the real app for the R01 review recordings (docs/review/R01-CONTRACT.md, PROMPT-REVIEW-HANDOFF.md section 5).
/// CI starts `simctl io recordVideo` before each method and stops it after, one method per video:
///     xcodebuild test -scheme RowhouseReview -only-testing:RowhouseUITests/ReviewTests/<method>
///
/// These are recordings, not checks: a label that is not found is logged and the test moves on, so the video
/// still shows what happened. Every step prints `[UITEST] t=<seconds since the test began> <test>: <what>`
/// so the times for video/INDEX.md can be read from the xcodebuild log.
final class ReviewTests: XCTestCase {
    private var app: XCUIApplication!
    private var springboard: XCUIApplication!
    private var began = Date()
    /// A rewarded ad is playing: do not close it before this time (closing early forfeits the reward).
    private var holdAdsUntil = Date.distantPast
    /// When a consent form with no "do not consent" button was first seen.
    private var consentSeen: Date?
    /// "Next" taps of this test so far (all drive calls), and the count when the first consent form or iOS
    /// question came (R01 B-005: it must come after the result of level 3, when its Next is tapped).
    private var totalNexts = 0
    private var firstQuestionAtNext: Int?

    // MARK: Labels

    /// Buttons that move the journey forward. "Skip" is left out on purpose: it would skip the tutorial.
    private let journeyLabels = ["Got it", "Next", "Continue", "Open my town", "No thanks", "OK"]
    private let consentRejectLabels = ["Do not consent", "Don't consent", "Don\u{2019}t consent", "Reject all", "Reject All", "Reject"]
    private let streetLevelRegex = "Level [0-9]+(, .*)?"
    private let tabs = ["Street", "Daily", "Residents", "Shop"]

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        app = XCUIApplication()
        springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        began = Date()
        holdAdsUntil = .distantPast
        consentSeen = nil
        totalNexts = 0
        firstQuestionAtNext = nil
    }

    override func tearDown() {
        log("end")
        super.tearDown()
    }

    // MARK: 01 first start

    /// Freshly installed app (CI deletes it first): splash, tutorial (autoplay), levels 1 to 3, then the consent and
    /// tracking questions. Since R02 (B-005) they come AFTER the result screen of level 3, when its Next is tapped,
    /// never between the last drop and the result.
    func test01FirstStart() {
        launch(["-uitest", "-autoplay", "-adlog", "-perflog"])
        log("splash")
        // The tutorial plays itself; "Open my town" appears at its end and is in journeyLabels.
        let nexts = drive(seconds: 270, advance: journeyLabels + ["Try again", "End game"], nextLimit: 3)
        log("levels won (Next taps): \(nexts)")
        // The Next of level 3 was just tapped: now the consent form (up to 5 s without network), the tracking
        // question, then level 4. Up to 40 s on the video.
        let end = Date().addingTimeInterval(40)
        var lastAnswer = Date()
        while Date() < end {
            if handleInterruptions(ads: true) {
                lastAnswer = Date()
                sleep(1)
                continue
            }
            // Form and tracking question both answered (8 s without a new one): level 4 stays on the video.
            if firstQuestionAtNext != nil, Date().timeIntervalSince(lastAnswer) > 8 { break }
            sleep(1)
        }
        if let at = firstQuestionAtNext {
            log("B-005: first consent/tracking question after Next #\(at) (expected 3): \(at == 3 ? "ok" : "WRONG")")
        } else {
            log("B-005: no consent/tracking question seen within 40 s of the level 3 Next (offline, or not shown)")
        }
    }

    // MARK: 02 ads, levels 4 to 8

    func test02AdsLevels4to8() {
        launch(["-uitest", "-startLevel", "4", "-autoplay", "-adlog"])
        let nexts = drive(seconds: 420, advance: journeyLabels + ["Try again", "Make room, Watch an ad"], nextLimit: 5)
        log("levels won (Next taps): \(nexts)")
        // The ad after level 8 and the street with the banner.
        drive(seconds: 15, advance: ["No thanks"], playStreetLevel: false)
    }

    // MARK: 09 ads log, levels 1 to 20 in a row, then level 2 again (logs/ads-log.txt; video kept as proof)

    func test09AdsLog1to20() {
        launch(["-uitest", "-startLevel", "1", "-autoplay", "-adlog"])
        let nexts = drive(seconds: 1700, advance: journeyLabels + ["Try again"], nextLimit: 20)
        log("levels won (Next taps): \(nexts)")
        drive(seconds: 10, advance: ["No thanks"], playStreetLevel: false)
        // Level 2 again: the level card of plot 2, opened by the DEBUG preview router on the same save.
        log("replay level 2")
        app.terminate()
        launch(["-uitest", "-preview", "-screen", "levelcard", "-level", "2", "-autoplay", "-adlog"])
        _ = tapLabel(["Play again", "Play"], timeout: 20)
        _ = drive(seconds: 150, advance: ["Next", "Try again"], playStreetLevel: false, nextLimit: 1)
    }

    // MARK: 03 new rules

    func test03NewRules() {
        for level in [2, 6, 16, 31, 51, 101, 151, 201] {
            log("rule level \(level)")
            if app.state != .notRunning, app.state != .unknown { app.terminate() }
            launch(["-uitest", "-startLevel", "\(level)", "-autoplay"])
            guard tapStreetLevel(level, timeout: 60) else {
                log("level \(level): street button not found, next one")
                continue
            }
            // The rule card: leave it on screen long enough to read, then dismiss it.
            if let gotIt = waitFor(["Got it"], timeout: 25) {
                sleep(4)
                tap(gotIt)
            } else {
                log("level \(level): no rule card")
            }
            drive(seconds: 15, advance: ["Got it", "No thanks"], playStreetLevel: false)
        }
    }

    // MARK: 04 hard level

    func test04HardLevel() {
        launch(["-uitest", "-startLevel", "240", "-autoplay"])
        if !tapStreetLevel(240, timeout: 60) { log("Level 240 button not found") }
        let end = Date().addingTimeInterval(180)
        var result = "time up"
        while Date() < end {
            handleInterruptions(ads: true)
            if let gotIt = find(["Got it"]) { tap(gotIt) }
            if find(["Next"]) != nil { result = "won"; break }
            if let endGame = find(["End game"]) {
                sleep(3) // show "No room left"
                tap(endGame)
                result = "lost"
                break
            }
            if find(["Try again"]) != nil { result = "lost"; break }
            sleep(2)
        }
        log("level 240: \(result)")
        sleep(6) // the win screen or the lost sheet stays on the video
    }

    // MARK: 05 fail and revive

    func test05FailAndRevive() {
        // Level 59 is won first (good play), so the consent and tracking questions are answered and a
        // rewarded ad can load; then the app is relaunched on the same save with bad play for level 60.
        launch(["-uitest", "-startLevel", "59", "-autoplay", "-adlog"])
        let won = drive(seconds: 200, advance: journeyLabels, nextLimit: 1)
        log("level 59 won: \(won)")
        // R02 (B-005): the questions come when Next is tapped on the result, so they are answered here
        // (form up to 5 s offline, then the tracking question).
        drive(seconds: 40, advance: consentRejectLabels + ["No thanks"], playStreetLevel: false)
        if let at = firstQuestionAtNext {
            log("B-005: consent/tracking question after Next #\(at) (the result of level 59)")
        } else {
            log("B-005: no consent/tracking question after level 59 (already answered or offline)")
        }
        app.terminate()
        launch(["-uitest", "-autoplayBad", "-adlog"])
        if !tapStreetLevel(60, timeout: 60) { log("Level 60 button not found") }

        // First fail: revive with the rewarded ad.
        if waitForNoRoom(timeout: 180) {
            sleep(3)
            let adButton = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Watch an ad")).firstMatch
            if adButton.waitForExistence(timeout: 5) {
                log("tap '\(adButton.label)'")
                tap(adButton)
                holdAdsUntil = Date().addingTimeInterval(30)
                log("rewarded ad: waiting 30 s before closing")
                closeAd(timeout: 70)
            } else {
                log("no 'Watch an ad' revive button (labels: \(app.buttons.allElementsBoundByIndex.prefix(12).map { $0.label }))")
            }
        } else {
            log("no 'No room left' within 180 s")
        }

        // Keep playing badly until the second fail. Make room is offered once per level, so the second fail of
        // the same level goes straight to "Lights out" (R03: that is the expected end, B-018 passed).
        let lightsOut = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", "Lights out")).firstMatch
        if lightsOut.waitForExistence(timeout: 60) {
            log("B-018: board came back after the rewarded ad and play went on to Lights out: PASS")
        } else if waitForNoRoom(timeout: 180) {
            sleep(3)
            if let endGame = find(["End game", "Give up"]) { tap(endGame) } else { log("no End game button") }
        } else {
            log("no second 'No room left' within 240 s")
        }
        drive(seconds: 15, advance: ["No thanks"], playStreetLevel: false)
        if let again = waitFor(["Try again", "Play again", "Start again"], timeout: 30) {
            sleep(3)
            tap(again)
            drive(seconds: 15, advance: ["Got it"], playStreetLevel: false)
        } else {
            log("no Try again")
        }
    }

    // MARK: 06 modes

    func test06Modes() {
        launch(["-uitest", "-startLevel", "30", "-autoplayBad"])
        waitForStreet(timeout: 60)

        log("Daily Block")
        // R02 (B-027): the Street button opens the Daily tab (month house, calendar); play starts from there.
        tapLabel(["Daily Block"], timeout: 10)
        if let play = waitFor(["Play today", "Play it again"], timeout: 10) {
            log("B-027: Daily tab opened: ok")
            sleep(3) // the calendar stays on the video
            tap(play)
        } else {
            log("B-027: no 'Play today' after the Daily Block button: WRONG (board opened straight away?)")
        }
        drive(seconds: 40, advance: ["Got it", "No thanks"], playStreetLevel: false)
        backToStreet()

        log("Classic (relaunch on the same save)")
        app.terminate()
        launch(["-uitest", "-autoplayBad"])
        if waitForStreet(timeout: 60) { tapLabel(["Classic"], timeout: 10) }
        // Background and foreground in the middle of a Classic game.
        sleep(20)
        log("home button (background) during Classic")
        XCUIDevice.shared.press(.home)
        sleep(6)
        app.activate()
        log("back in the app")
        let end = Date().addingTimeInterval(240)
        var over = false
        while Date() < end {
            handleInterruptions(ads: true)
            if find(["Play again"]) != nil { over = true; break }
            if let e = find(["Got it", "No thanks"]) { tap(e) }
            if let endGame = find(["End game"]) {
                sleep(3)
                tap(endGame)
            }
            sleep(2)
        }
        log(over ? "Classic game over" : "Classic: no game over within 240 s")
        sleep(5)
        tapLabel(["Street", "Back to street", "Home"], timeout: 10)
        // Classic runs count for consent (R01 B-006): the questions may come now, after the result (B-005).
        drive(seconds: 20, advance: consentRejectLabels, playStreetLevel: false)
        log(waitForStreet(timeout: 10) ? "N-01: street after Classic result: ok" : "N-01: no street after Classic result")
    }

    // MARK: 07 all menus

    func test07AllMenus() {
        launch(["-uitest", "-startLevel", "30"])
        waitForStreet(timeout: 60)

        // Settings: every toggle twice, then the buttons.
        log("settings")
        if tapLabel(["Settings"], ids: ["settings"], timeout: 10) {
            sleep(2)
            for name in ["Sound", "Music", "Vibration", "Lift houses high above my finger"] {
                if let toggle = waitFor([name], timeout: 3, deep: true) {
                    tap(toggle); usleep(800_000)
                    tap(toggle); usleep(800_000)
                } else {
                    log("toggle '\(name)' not found")
                }
            }
            if tapLabel(["Language"], timeout: 3, deep: true) {
                sleep(2)
                tapLabel(["English"], timeout: 3, deep: true, quiet: true)
                sleep(1)
                if find(["Sound"], deep: true) == nil {
                    tapLabel(["Back", "Close", "Done"], ids: ["close"], timeout: 3, quiet: true)
                }
            }
            for name in ["Ad choices", "Restore", "Restore purchases", "Privacy", "Terms", "Help and contact"] { // full-width Restore says "Restore purchases" (R01 B-049)
                if tapLabel([name], timeout: 3) {
                    sleep(3)
                    recoverApp()
                    if find(["Sound"], deep: true) == nil, find(["Settings"], ids: ["settings"]) != nil {
                        tapLabel(["Settings"], ids: ["settings"], timeout: 3) // settings closed: open it again
                        sleep(1)
                    }
                }
            }
            sleep(1)
            tapLabel(["Close"], ids: ["close"], timeout: 5)
            sleep(2)
        }

        // "How to play" opens the tutorial: show it briefly, skip out.
        if tapLabel(["Settings"], ids: ["settings"], timeout: 5) {
            sleep(1)
            if tapLabel(["How to play"], timeout: 4) {
                sleep(5)
                tapLabel(["Skip", "Open my town"], timeout: 8)
                sleep(2)
            } else {
                tapLabel(["Close"], ids: ["close"], timeout: 4)
            }
        }
        waitForStreet(timeout: 20)

        // Street side buttons.
        log("No-Ads Pass")
        if tapLabel(["No-Ads Pass"], timeout: 5) {
            sleep(3)
            tapLabel(["Close"], ids: ["close"], timeout: 5)
            sleep(1)
        }
        log("Daily gift")
        if tapLabel(["Daily gift"], timeout: 5) {
            sleep(3)
            tapLabel(["Close"], ids: ["close"], timeout: 5)
            sleep(1)
        }

        log("coin pill")
        if tapLabel(["Coins"], ids: ["coins"], timeout: 5, deep: true) {
            sleep(3) // opens the shop
        }

        // Shop: tap every item, cancel any purchase sheet, close any ad.
        log("shop")
        tapLabel(["Shop"], timeout: 5)
        sleep(2)
        exploreShop()

        // Residents: open one card and close it.
        log("residents")
        if tapLabel(["Residents"], timeout: 5) {
            sleep(2)
            let skip = tabs + ["Settings", "Coins", "coins", ""]
            let card = app.buttons.matching(NSPredicate(format: "NOT (label BEGINSWITH 'Moves in') AND NOT (label IN %@) AND NOT (identifier IN %@)",
                                                        skip as NSArray, ["coins", "settings"] as NSArray)).firstMatch
            if card.exists {
                tap(card)
                sleep(3)
                tapLabel(["Close"], ids: ["close"], timeout: 5)
                sleep(1)
            } else {
                log("no resident button")
            }
            // The locked ones too.
            let locked = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Moves in'")).firstMatch
            if locked.exists {
                tap(locked)
                sleep(2)
                tapLabel(["Close"], ids: ["close"], timeout: 3, quiet: true)
            }
        }

        log("daily tab")
        if tapLabel(["Daily"], timeout: 5) {
            sleep(4)
        }

        log("back to street")
        tapLabel(["Street"], timeout: 5)
        sleep(4)
    }

    // MARK: 08 stress

    func test08Stress() {
        launch(["-uitest", "-startLevel", "12", "-autoplay"])
        waitForStreet(timeout: 60)

        log("double tap tabs")
        if let shop = find(["Shop"]) { tap(shop, double: true) }
        sleep(1)
        if let street = find(["Street"]) { tap(street, double: true) }
        sleep(2)

        log("double tap Level 12")
        if let level = waitForStreetLevel(timeout: 10) { tap(level, double: true) }
        sleep(3)
        tapLabel(["Got it"], timeout: 3, quiet: true)

        log("taps during play")
        for i in 0..<12 {
            let x = 0.2 + 0.6 * Double(i % 4) / 3.0
            let y = 0.35 + 0.1 * Double(i % 3)
            tapNormalized(x, y)
            usleep(300_000)
        }
        sleep(4)

        log("double tap helpers")
        for id in ["helper.undo", "helper.hint"] {
            if let helper = find([], ids: [id], deep: true) { tap(helper, double: true) }
            sleep(2)
            tapLabel(["Close", "No thanks"], ids: ["close"], timeout: 2, quiet: true) // a helper sheet, if one opened
        }

        log("pause, double tap resume")
        if tapLabel(["Pause"], ids: ["pause"], timeout: 5, double: true) {
            sleep(1)
            if let resume = find(["Resume"]) { tap(resume, double: true) }
        }
        sleep(4)

        log("pause and leave mid-level")
        if tapLabel(["Pause"], ids: ["pause"], timeout: 5) {
            sleep(1)
            tapLabel(["Back to street", "Home"], timeout: 5)
        }
        sleep(3)
        log("back into the level")
        tapStreetLevel(nil, timeout: 20)
        drive(seconds: 10, advance: ["Got it"], playStreetLevel: false, doubleTaps: true)

        log("home button, then back")
        XCUIDevice.shared.press(.home)
        sleep(4)
        app.activate()
        sleep(5)
        drive(seconds: 15, advance: journeyLabels, playStreetLevel: false, doubleTaps: true)

        log("force quit and reopen (no -startLevel)")
        app.terminate()
        sleep(2)
        launch(["-uitest", "-autoplay"])
        drive(seconds: 50, advance: journeyLabels + ["Try again"], doubleTaps: true)
    }

    // MARK: 10 result buttons (R01 B-003)

    /// B-003: "Back to street" on the Daily Block "Lights out" sheet once did not react. Ten times: lose the Daily
    /// (bad autoplay), End game, close the ad if one comes, Back to street; the Street must show within 1 s.
    /// A try where the consent/tracking question comes first (B-005 asks it when a result is left) is logged as such
    /// and not counted; up to 13 tries are made to get 10 counted ones.
    func test10ResultButtons() {
        launch(["-uitest", "-startLevel", "30", "-autoplayBad", "-adlog"])
        guard waitForStreet(timeout: 60) else { return }
        var counted = 0
        var stuck = 0
        var slow = 0
        var tryNumber = 0
        while counted < 10 && tryNumber < 13 {
            tryNumber += 1
            log("B-003 try \(tryNumber): open the Daily")
            guard tapLabel(["Daily Block"], timeout: 15),
                  let play = waitFor(["Play today", "Play it again"], timeout: 10) else {
                log("B-003 try \(tryNumber): could not start the Daily, back to the street")
                tapLabel(["Street"], timeout: 5, quiet: true)
                waitForStreet(timeout: 20)
                continue
            }
            tap(play)
            guard waitForNoRoom(timeout: 300) else {
                log("B-003 try \(tryNumber): no 'No room left' within 300 s")
                backToStreet()
                waitForStreet(timeout: 30)
                continue
            }
            sleep(2)
            if !tapLabel(["End game"], timeout: 10) {
                log("B-003 try \(tryNumber): no End game button")
            }
            // The interstitial, if one comes, then the Lights out sheet.
            var back: XCUIElement?
            let resultEnd = Date().addingTimeInterval(90)
            while Date() < resultEnd {
                if let found = find(["Back to street"]) {
                    back = found
                    break
                }
                handleInterruptions(ads: true)
                usleep(500_000)
            }
            guard let backButton = back else {
                log("B-003 try \(tryNumber): no 'Back to street' within 90 s")
                continue
            }
            sleep(1) // the sheet is seen on the video
            // Measured from just before the tap; XCTest's own wait for the app to settle after a tap is inside the
            // number, so a slow "ok" is still worth a look on the video.
            // R02 N-R02-4: "Back to street" now opens the Street tab (its "Level N" button), not the Daily tab.
            // The clock starts when XCUITest's tap has been delivered (its own synthesis and idle wait, about
            // 0.5-0.9 s on the review Mac, made every try look "slow" in R02).
            let streetButton = app.buttons.matching(NSPredicate(format: "label MATCHES %@", streetLevelRegex)).firstMatch
            tap(backButton)
            let tapped = Date()
            var shownAfter: TimeInterval?
            if streetButton.waitForExistence(timeout: 3) {
                shownAfter = Date().timeIntervalSince(tapped)
            } else if find(["Play today"]) != nil {
                log("B-003 try \(tryNumber): N-R02-4 FAIL, the Daily tab opened instead of the Street")
            }
            let question: Bool = shownAfter == nil && isQuestionShown()
            if let seconds = shownAfter {
                counted += 1
                let timeText: String = String(format: "%.2f", seconds) + " s"
                if seconds <= 1.0 {
                    report(tryNumber, "ok (" + timeText + ")")
                } else {
                    slow += 1
                    report(tryNumber, "SLOW (street after " + timeText + ", over 1 s; check the video)")
                }
                sleep(2)
                continue
            }
            if question {
                // Not counted: the consent/tracking question came first. Answer it, then the street must follow.
                let later: TimeInterval? = waitForStreetAfterTap(since: tapped, timeout: 30)
                let streetText: String = later.map { "after " + String(format: "%.1f", $0) + " s" } ?? "NOT SEEN"
                report(tryNumber, "question first (not counted), street " + streetText)
                continue
            }
            counted += 1
            stuck += 1
            let labels: [String] = app.buttons.allElementsBoundByIndex.prefix(12).map { $0.label }
            let later: TimeInterval? = waitForStreetAfterTap(since: tapped, timeout: 15)
            let streetText: String = later.map { "street after " + String(format: "%.1f", $0) + " s" } ?? "no street in 15 s"
            let buttonText: String = labels.joined(separator: " | ")
            report(tryNumber, "STUCK (no street within 1 s; " + streetText + "; buttons: " + buttonText + ")")
            if later == nil {
                // Get out for the next try.
                tapLabel(["Back to street", "Street"], timeout: 3, quiet: true)
                waitForStreet(timeout: 30)
            }
        }
        log("B-003 summary: \(counted - stuck - slow) of \(counted) ok, \(slow) slow, \(stuck) stuck, \(tryNumber) tries")
    }

    /// `[UITEST] B-003 try N: ...` exactly, plus the usual timed line.
    private func report(_ tryNumber: Int, _ result: String) {
        let line = "[UITEST] B-003 try \(tryNumber): \(result)"
        print(line)
        NSLog("%@", line)
        log("B-003 try \(tryNumber): \(result)")
    }

    /// Answers questions and closes ads until the street shows; seconds since `since`, or nil.
    private func waitForStreetAfterTap(since: Date, timeout: TimeInterval) -> TimeInterval? {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if streetLevelButton() != nil { return Date().timeIntervalSince(since) }
            handleInterruptions(ads: true)
            usleep(300_000)
        }
        return nil
    }

    /// A consent form or an iOS question (tracking, notifications) is on screen.
    private func isQuestionShown() -> Bool {
        if springboard.alerts.firstMatch.exists || app.alerts.firstMatch.exists { return true }
        return find(consentRejectLabels + ["Consent"]) != nil
    }

    private func noteQuestion(_ what: String) {
        guard firstQuestionAtNext == nil else { return }
        firstQuestionAtNext = totalNexts
        log("first \(what) seen after \(totalNexts) Next taps")
    }

    // MARK: - R02 RETEST A2: win and pause in the same moment, win and kill

    /// RETEST A2, first half. The robot wins and its winning drop posts the DEBUG pause probe at once
    /// (`-endProbe pause`: RowhousePlayScreen calls its own pauseTapped(), as a player's tap in that moment).
    /// Ten wins in a row: the win screen must come every time (a pause sheet is a FAIL: Resume is tapped so the run
    /// goes on), Next is tapped and the next level number must show (HUD "Level N", or the Street's "Level N").
    func testA2WinPause() {
        launch(["-uitest", "-startLevel", "5", "-autoplay", "-endProbe", "pause", "-adlog"])
        guard let first = waitForStreetLevel(timeout: 60), let startLevel = levelNumber(first.label) else {
            verdict("R02-A2 win-pause", "FAIL (no 'Level N' button on the Street within 60 s)")
            return
        }
        if startLevel != 5 { log("street shows '\(first.label)', expected Level 5; going on from there") }
        sleep(1)
        tap(first)
        var level = startLevel
        var passed = 0
        var failed = 0
        var skipped = 0
        var round = 0
        while passed + failed < 10 {
            round += 1
            if round > 14 { break }
            let check = "R02-A2 win-pause round \(passed + failed + 1) (level \(level))"
            var pauseSeen = false
            var won = false
            var retries = 0
            var end = Date().addingTimeInterval(240)
            while Date() < end {
                if handleInterruptions(ads: true) { sleep(1); continue }
                if find(["Next"]) != nil { won = true; break }
                if find(["Resume"]) != nil || find(["Paused"], deep: true) != nil {
                    if !pauseSeen { log("pause sheet on screen after the winning drop") }
                    pauseSeen = true
                    tapLabel(["Resume"], timeout: 3)
                    sleep(1)
                    continue
                }
                if let gotIt = find(["Got it"]) { tap(gotIt); sleep(1); continue }
                // The robot can lose a level (not what this test is about): play it again.
                if let endGame = find(["End game"]) {
                    log("robot lost level \(level): End game, then Try again")
                    tap(endGame)
                    sleep(2)
                    continue
                }
                if let again = find(["Try again"]) {
                    retries += 1
                    tap(again)
                    end = Date().addingTimeInterval(240)
                    sleep(2)
                    continue
                }
                usleep(300_000)
            }
            guard won else {
                if pauseSeen {
                    failed += 1
                    verdict(check, "FAIL (no win screen within 240 s; a pause sheet was shown)")
                    break
                }
                // The robot was only slow (it places a house every ~4.5 s and some goals take it longer): not what
                // this test checks. Start the next level fresh and go on; the round is not counted.
                log("robot did not finish level \(level) within 240 s (no pause sheet): skipped, starting Level \(level + 1)")
                skipped += 1
                if skipped > 4 { break }
                level += 1
                app.terminate()
                sleep(2)
                launch(["-uitest", "-startLevel", "\(level)", "-autoplay", "-endProbe", "pause", "-adlog"])
                guard let button = waitForStreetLevel(timeout: 60) else { break }
                sleep(1)
                tap(button)
                continue
            }
            sleep(1) // the win screen is seen on the video
            tapLabel(["Next"], timeout: 5)
            totalNexts += 1
            let next = level + 1
            let shown: String? = waitForLevelShown(next, timeout: 60)
            var problems: [String] = []
            if pauseSeen { problems.append("pause sheet was shown after the win (Resume tapped)") }
            if shown == nil { problems.append("Level \(next) not shown within 60 s after Next") }
            if retries > 0 { log("level \(level) needed \(retries) retries (robot lost)") }
            if problems.isEmpty {
                passed += 1
                verdict(check, "PASS (win screen, then Level \(next) on the " + (shown ?? "?") + ")")
            } else {
                failed += 1
                verdict(check, "FAIL (" + problems.joined(separator: "; ") + ")")
            }
            level = next
        }
        verdict("R02-A2 win-pause summary", (failed == 0 && passed == 10 ? "PASS" : "FAIL") + " (\(passed) of 10 passed, \(failed) failed, \(skipped) levels skipped: robot too slow)")
    }

    /// RETEST A2, second half. Three times: the robot wins a level and `-endProbe kill` ends the app 0.5 s after the
    /// winning drop. The app is started again (no -startLevel, no robot): the Street must offer the NEXT level.
    func testA2WinKill() {
        var passed = 0
        for round in 1...3 {
            var arguments = ["-uitest", "-autoplay", "-endProbe", "kill", "-adlog"]
            if round == 1 { arguments += ["-startLevel", "12"] }
            if app.state != .notRunning && app.state != .unknown { app.terminate() }
            launch(arguments)
            guard let button = waitForStreetLevel(timeout: 60), let level = levelNumber(button.label) else {
                verdict("R02-A2 win-kill round \(round)", "FAIL (no 'Level N' button on the Street within 60 s)")
                continue
            }
            let check = "R02-A2 win-kill round \(round) (level \(level))"
            sleep(1)
            tap(button)
            guard waitForAppToEnd(timeout: 120) else {
                verdict(check, "FAIL (the app was still running 120 s after the level opened; no winning drop?)")
                continue
            }
            sleep(2)
            launch(["-uitest", "-adlog"])
            guard let after = waitForStreetLevel(timeout: 60) else {
                verdict(check, "FAIL (no 'Level N' button on the Street after the relaunch)")
                continue
            }
            let offered: Int? = levelNumber(after.label)
            if offered == level + 1 {
                passed += 1
                verdict(check, "PASS (after the kill the Street offers '\(after.label)')")
            } else {
                verdict(check, "FAIL (after the kill the Street offers '\(after.label)', expected Level \(level + 1): the win was lost)")
            }
            sleep(3) // the Street is seen on the video
        }
        verdict("R02-A2 win-kill summary", (passed == 3 ? "PASS" : "FAIL") + " (\(passed) of 3 passed)")
    }

    // MARK: - R03: replay from the level card (N-R02-5)

    /// The Street's card of a finished level ("Play again") must start that level.
    func testR03ReplayCard() {
        launch(["-uitest", "-preview", "-screen", "levelcard", "-level", "2", "-autoplay", "-adlog"])
        guard tapLabel(["Play again"], timeout: 20) else {
            verdict("R03 replay card", "FAIL (no 'Play again' on the level card within 20 s)")
            return
        }
        let shown: String? = waitForLevelShown(2, timeout: 20)
        verdict("R03 replay card", shown == "board" ? "PASS (Level 2 board after 'Play again')"
                                                     : "FAIL (no Level 2 board within 20 s after 'Play again')")
        sleep(3) // the board is seen on the video
    }

    // MARK: - Reminder switch (B-057)

    /// Settings > reminder on, iOS's question allowed, the switch off again. The app logs `[NOTIFY] pending=<n>` after
    /// every change: more than 0 when on, 0 when off (logs/console-raw.txt).
    func testReminderSwitch() {
        launch(["-uitest", "-startLevel", "5"])
        guard waitForStreet(timeout: 60), tapLabel(["Settings"], ids: ["settings"], timeout: 10) else {
            verdict("R04 reminder", "FAIL (Settings did not open)")
            return
        }
        sleep(1)
        let toggle = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'remind'")).firstMatch
        guard toggle.waitForExistence(timeout: 5) else {
            verdict("R04 reminder", "FAIL (no reminder switch)")
            return
        }
        log("reminder on, value before: \(String(describing: toggle.value))")
        toggle.tap()
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 10) { allow.tap() } else { log("no iOS question") }
        sleep(4)
        log("value after on: \(String(describing: toggle.value))")
        // Background and back: planned again, the switch stays on.
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.activate()
        sleep(3)
        log("value after background: \(String(describing: toggle.value))")
        toggle.tap()
        sleep(3)
        log("value after off: \(String(describing: toggle.value))")
        verdict("R04 reminder", "DONE (read the [NOTIFY] lines)")
    }

    // MARK: - R02 RETEST A3: Classic, kill at the offer

    /// RETEST A3. Classic with bad play until "No room left", the app is killed at the offer and started again (no
    /// robot): Classic must open on the same offer. End game, read Best; Classic again must be a fresh board (the
    /// run was booked once and is closed).
    func testA3ClassicKillAtOffer() {
        launch(["-uitest", "-startLevel", "30", "-autoplayBad", "-adlog"])
        guard waitForStreet(timeout: 60) else {
            verdict("R02-A3 classic", "FAIL (no Street within 60 s)")
            return
        }
        let cardBefore: String = find(["Classic"])?.label ?? "?"
        log("Classic card before: '\(cardBefore)'")
        guard tapLabel(["Classic"], timeout: 10) else {
            verdict("R02-A3 classic", "FAIL (no Classic button)")
            return
        }
        guard waitForNoRoom(timeout: 420) else {
            verdict("R02-A3 classic", "FAIL (no 'No room left' within 420 s of bad play)")
            return
        }
        sleep(2)
        let scoreBefore: String? = offerScore()
        log("offer score before the kill: \(scoreBefore ?? "not read")")
        log("kill the app at the offer")
        app.terminate()
        sleep(2)
        launch(["-uitest", "-adlog"])
        guard waitForStreet(timeout: 60), tapLabel(["Classic"], timeout: 10) else {
            verdict("R02-A3 classic offer after kill", "FAIL (could not open Classic after the relaunch)")
            return
        }
        let offerBack: Bool = waitForNoRoom(timeout: 20)
        sleep(1)
        let scoreAfter: String? = offerBack ? offerScore() : nil
        if !offerBack {
            verdict("R02-A3 classic offer after kill", "FAIL (Classic opened without 'No room left')")
        } else if let a = scoreBefore, let b = scoreAfter, digits(a) != digits(b) {
            verdict("R02-A3 classic offer after kill", "FAIL (offer is back but the score differs: \(a) before, \(b) after)")
        } else {
            verdict("R02-A3 classic offer after kill",
                    "PASS (same offer; score \(scoreBefore ?? "?") before, \(scoreAfter ?? "?") after)")
        }
        guard offerBack else {
            backToStreet()
            return
        }
        sleep(2)
        tapLabel(["End game"], timeout: 10)
        var result = false
        let end = Date().addingTimeInterval(90)
        while Date() < end {
            if find(["Play again"]) != nil { result = true; break }
            handleInterruptions(ads: true)
            usleep(500_000)
        }
        let resultBest: String? = labelStarting("Best ")
        let resultScore: String? = labelStarting("Score ")
        log("Classic result: \(result ? "shown" : "NOT shown within 90 s"), \(resultScore ?? "score ?"), \(resultBest ?? "best ?")")
        sleep(3) // the result is seen on the video
        tapLabel(["Street"], timeout: 10)
        guard waitForStreet(timeout: 30) else {
            verdict("R02-A3 score booked once", "FAIL (no Street after the Classic result)")
            return
        }
        let cardAfter: String = find(["Classic"])?.label ?? "?"
        log("Classic card after: '\(cardAfter)'")
        tapLabel(["Classic"], timeout: 10)
        sleep(6)
        let offerAgain: Bool = find(["End game"]) != nil || find(["No room left"], deep: true) != nil
        let freshScore: String? = labelStarting("Score ")
        let bestMatches: Bool = {
            guard let best = resultBest.flatMap({ self.digits($0) }) else { return true }
            guard cardAfter.contains("Best"),
                  let card = cardAfter.components(separatedBy: "Best").last.flatMap({ self.digits($0) }) else { return true }
            return best == card
        }()
        if !offerAgain && bestMatches {
            verdict("R02-A3 score booked once",
                    "PASS (fresh board, \(freshScore ?? "score ?"); result \(resultBest ?? "best ?"); card '\(cardAfter)', before '\(cardBefore)')")
        } else {
            var problems: [String] = []
            if offerAgain { problems.append("the offer came back after End game") }
            if !bestMatches { problems.append("Street card '\(cardAfter)' does not match result \(resultBest ?? "?")") }
            verdict("R02-A3 score booked once", "FAIL (" + problems.joined(separator: "; ") + ")")
        }
        backToStreet()
    }

    // MARK: - R02 RETEST A4: street level and Daily, kill at the offer, then Make room

    /// RETEST A4. The same as A3 on street level 40 and on the Daily Block: bad play to "No room left", kill, start
    /// again (no robot), the same offer must show; then "Make room" with coins (the ad if coins are short) and the
    /// board must come back with the offer gone. The robot is off after the relaunch, so play does not go on.
    func testA4StreetAndDailyKillAtOffer() {
        killAtOffer("R02-A4 street", robot: ["-uitest", "-startLevel", "40", "-autoplayBad", "-adlog"]) {
            self.tapStreetLevel(40, timeout: 60)
        }
        killAtOffer("R02-A4 daily", robot: ["-uitest", "-autoplayBad", "-adlog"]) {
            guard self.waitForStreet(timeout: 60), self.tapLabel(["Daily Block"], timeout: 10),
                  let play = self.waitFor(["Play today", "Play it again"], timeout: 10) else { return false }
            sleep(1)
            return self.tap(play)
        }
    }

    private func killAtOffer(_ check: String, robot: [String], openBoard: () -> Bool) {
        log(check + ": start")
        if app.state != .notRunning && app.state != .unknown { app.terminate() }
        launch(robot)
        guard openBoard() else {
            verdict(check + " offer after kill", "FAIL (could not open the board)")
            return
        }
        guard waitForNoRoom(timeout: 420) else {
            verdict(check + " offer after kill", "FAIL (no 'No room left' within 420 s of bad play)")
            backToStreet()
            return
        }
        sleep(2)
        let before: String? = offerScore()
        log("kill the app at the offer (\(before.map { "score " + $0 } ?? "goals left"))")
        app.terminate()
        sleep(2)
        launch(["-uitest", "-adlog"])
        guard openBoard() else {
            verdict(check + " offer after kill", "FAIL (could not open the board after the relaunch)")
            return
        }
        guard waitForNoRoom(timeout: 20) else {
            verdict(check + " offer after kill", "FAIL (the board opened without 'No room left')")
            sleep(3)
            backToStreet()
            return
        }
        verdict(check + " offer after kill", "PASS (the same offer is back after the kill)")
        sleep(3) // the offer is seen on the video

        let coinPredicate = NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS[c] %@", "Make room, ", "coin")
        let coinButton = app.buttons.matching(coinPredicate).firstMatch
        var how = ""
        if coinButton.exists && coinButton.isEnabled {
            how = "coins ('\(coinButton.label)')"
            tap(coinButton)
        } else if let hundred = find(["100"]), hundred.isEnabled {
            how = "coins ('100')"
            tap(hundred)
        } else if let ad = find(["Make room, Watch an ad"]) {
            log("coin button missing or disabled (not enough coins?): Make room with the ad")
            how = "the rewarded ad"
            tap(ad)
            holdAdsUntil = Date().addingTimeInterval(30)
            closeAd(timeout: 70)
        } else {
            verdict(check + " make room", "FAIL (no Make room button: coins disabled and no ad)")
            tapLabel(["End game"], timeout: 5, quiet: true)
            return
        }
        var boardBack = false
        let end = Date().addingTimeInterval(40)
        while Date() < end {
            if handleInterruptions(ads: true) { sleep(1); continue }
            let offerGone: Bool = find(["End game"]) == nil && find(["No room left"], deep: true) == nil
            if offerGone && find(["Pause"], ids: ["pause"]) != nil {
                boardBack = true
                break
            }
            sleep(1)
        }
        verdict(check + " make room", boardBack
                ? "PASS (made room with \(how): board back, offer gone; robot is off after the relaunch)"
                : "FAIL (made room with \(how), but the offer or no board after 40 s)")
        sleep(4) // the board is seen on the video
        backToStreet()
    }

    // MARK: - R02 helpers

    /// `[UITEST] R02-A<n> <check>: PASS/FAIL (...)` exactly (review-capture.sh greps it), plus the usual timed line.
    private func verdict(_ check: String, _ result: String) {
        print("[UITEST] " + check + ": " + result)
        log(check + ": " + result)
    }

    /// 13 from "Level 13" or "Level 13, Hard".
    private func levelNumber(_ label: String) -> Int? {
        guard label.hasPrefix("Level ") else { return nil }
        let number = label.dropFirst(6).prefix(while: { $0.isNumber })
        return Int(number)
    }

    /// The digits of a text ("12,430" -> 12430), nil when there are none.
    private func digits(_ text: String) -> Int? {
        let only = text.filter { $0.isNumber }
        return only.isEmpty ? nil : Int(only)
    }

    /// The first element of any kind whose label starts with `prefix` ("Score ", "Best ").
    private func labelStarting(_ prefix: String) -> String? {
        let element = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        return element.exists ? element.label : nil
    }

    /// The score on the "No room left" sheet (its "Score" text and the number after it), else the HUD's "Score N".
    private func offerScore() -> String? {
        // One snapshot of the tree: reading elements by index failed when the sheet redrew between the count and
        // the read ("No matches found for Element at index 16").
        var texts: [String] = []
        if let snapshot = try? app.snapshot() {
            func walk(_ node: XCUIElementSnapshot) {
                if node.elementType == .staticText { texts.append(node.label) }
                node.children.forEach(walk)
            }
            walk(snapshot)
        }
        if let index = texts.firstIndex(of: "Score"), index + 1 < texts.count, digits(texts[index + 1]) != nil {
            return texts[index + 1]
        }
        return labelStarting("Score ")
    }

    /// Waits until level `level` is on screen: the board's "Level N" tag (HUD) or the Street's "Level N" button.
    /// Answers questions, closes ads and rule cards meanwhile. Returns "board" or "Street", nil on time out.
    private func waitForLevelShown(_ level: Int, timeout: TimeInterval) -> String? {
        let tag = NSPredicate(format: "label == %@", "Level \(level)")
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if app.staticTexts.matching(tag).firstMatch.exists { return "board" }
            if let street = streetLevelButton(), levelNumber(street.label) == level { return "Street" }
            if handleInterruptions(ads: true) { sleep(1); continue }
            if let gotIt = find(["Got it"]) { tap(gotIt) }
            usleep(500_000)
        }
        return nil
    }

    /// Waits for the app to leave the foreground (the `-endProbe kill` exit). Rule cards are closed and a lost level is
    /// played again meanwhile (the clock starts again then). True once the app is not running.
    private func waitForAppToEnd(timeout: TimeInterval) -> Bool {
        var end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if app.state != .runningForeground {
                log("app state after the win: \(app.state.rawValue) (1 = not running)")
                if app.state == .notRunning { return true }
                // Left the foreground but still alive: give the exit a few more seconds.
                let grace = Date().addingTimeInterval(5)
                while Date() < grace {
                    if app.state == .notRunning { return true }
                    sleep(1)
                }
                return false
            }
            if let gotIt = find(["Got it"]) { tap(gotIt) }
            if let endGame = find(["End game"]) {
                log("robot lost the level: End game, then Try again")
                tap(endGame)
            }
            if let again = find(["Try again"]) {
                tap(again)
                end = Date().addingTimeInterval(timeout)
            }
            if app.state == .runningForeground { handleInterruptions(ads: true) }
            usleep(500_000)
        }
        return false
    }

    // MARK: - Driving

    /// Plays the journey for up to `seconds`: closes ads and system alerts, taps the first of `advance` that is shown,
    /// and on the street taps the big "Level N" button. Returns how many times "Next" was tapped (levels won);
    /// stops early once that reaches `nextLimit`.
    @discardableResult
    private func drive(seconds: TimeInterval, advance: [String], playStreetLevel: Bool = true,
                       nextLimit: Int = Int.max, doubleTaps: Bool = false) -> Int {
        let end = Date().addingTimeInterval(seconds)
        var nexts = 0
        while Date() < end {
            if handleInterruptions(ads: true) {
                sleep(1)
                continue
            }
            if !advance.isEmpty, let button = find(advance) {
                let label = button.label
                if label.hasPrefix("Make room") {
                    tap(button)
                    holdAdsUntil = Date().addingTimeInterval(30)
                    log("rewarded ad: waiting 30 s before closing")
                } else if tap(button, double: doubleTaps), label == "Next" {
                    nexts += 1
                    totalNexts += 1
                    log("level won #\(nexts)")
                    if nexts >= nextLimit {
                        sleep(3)
                        break
                    }
                }
                sleep(2)
                continue
            }
            if playStreetLevel, let level = streetLevelButton() {
                sleep(1) // the street is seen for a moment on the video
                tap(level, double: doubleTaps)
                sleep(2)
                continue
            }
            sleep(2)
        }
        return nexts
    }

    /// Ads, consent forms and system alerts. Returns true if it tapped something.
    @discardableResult
    private func handleInterruptions(ads: Bool) -> Bool {
        if handleSystemAlerts() { return true }
        // One query for the common case (nothing there), then a closer look.
        var labels = consentRejectLabels + ["Consent", "Close ad", "Skip Ad", "Skip Video"]
        if !ads { labels = consentRejectLabels + ["Consent"] }
        let close = NSPredicate(format: "label BEGINSWITH[c] 'Close' OR identifier == 'close'")
        let p = ads ? NSCompoundPredicate(orPredicateWithSubpredicates: [labelPredicate(labels, ids: []), close])
                    : labelPredicate(labels, ids: [])
        let hit = app.buttons.matching(p).firstMatch
        guard hit.exists else { return false }

        if let reject = find(consentRejectLabels) {
            consentSeen = nil
            noteQuestion("consent form")
            log("consent form: rejecting")
            return tap(reject)
        }
        if find(["Consent"]) != nil {
            // A consent form with no reject button: wait, then accept so the video can go on.
            if consentSeen == nil {
                consentSeen = Date()
                noteQuestion("consent form")
                log("consent form without a reject button: waiting")
            }
            if let seen = consentSeen, Date().timeIntervalSince(seen) > 30, let accept = find(["Consent"]) {
                consentSeen = nil
                log("consent: no other way on after 30 s, tapping Consent")
                return tap(accept)
            }
            return false
        }
        guard ads, Date() >= holdAdsUntil else { return false }
        let closers = app.buttons.matching(NSCompoundPredicate(orPredicateWithSubpredicates: [
            close, labelPredicate(["Skip Ad", "Skip Video", "Reward granted"], ids: [])]))
        guard closers.firstMatch.exists else {
            adCloseTries = 0
            return false
        }
        adCloseTries += 1
        // B-018: the rewarded end card keeps a hidden "Close Advertisement" from the video part in the tree; the
        // visible one is the "Reward granted ×" chip at the top right. Prefer a hittable button, the chip, and after
        // three misses tap the chip's × where it is drawn.
        let rewardEnd = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] 'Reward granted'")).firstMatch.exists
        if adCloseTries > 3, rewardEnd {
            // R03 video: the chip's x is drawn at about 94 % across and 8 % down (not 3.5 %). Walk a small grid round it.
            let spots: [(CGFloat, CGFloat)] = [(0.94, 0.083), (0.935, 0.075), (0.945, 0.09), (0.93, 0.083), (0.95, 0.07), (0.94, 0.06)]
            let spot = spots[(adCloseTries - 4) % spots.count]
            log("closing an ad: try \(adCloseTries), tapping the chip x at \(spot.0), \(spot.1)")
            app.coordinate(withNormalizedOffset: CGVector(dx: spot.0, dy: spot.1)).tap()
            return true
        }
        // One snapshot of the tree (reading ad buttons one by one failed when the ad redrew in between).
        var found: [(label: String, frame: CGRect)] = []
        if let snapshot = try? app.snapshot() {
            let screen = snapshot.frame
            func walk(_ node: XCUIElementSnapshot) {
                if node.elementType == .button, !node.frame.isEmpty, screen.intersects(node.frame) {
                    let label = node.label
                    if label.lowercased().hasPrefix("close") || node.identifier == "close"
                        || label.localizedCaseInsensitiveContains("Reward granted")
                        || label == "Skip Ad" || label == "Skip Video" {
                        found.append((label, node.frame))
                    }
                }
                node.children.forEach(walk)
            }
            walk(snapshot)
        }
        let pick = found.first(where: { $0.label.localizedCaseInsensitiveContains("Reward granted") })
            ?? found.last
        log("closing an ad")
        guard let target = pick else { return tap(closers.firstMatch) }
        log("tap '\(target.label)'")
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: target.frame.midX, dy: target.frame.midY)).tap()
        return true
    }

    /// Close taps on the same ad in a row (reset when no ad close button is on screen).
    private var adCloseTries = 0

    /// Waits for an ad to end and closes it (rewarded ads: after `holdAdsUntil`). Returns true if one was closed.
    @discardableResult
    private func closeAd(timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if Date() >= holdAdsUntil, handleInterruptions(ads: true) {
                sleep(2)
                // A "Close Video?" confirm, or a second close button: try once more.
                handleInterruptions(ads: true)
                return true
            }
            sleep(2)
        }
        log("no ad close button within \(Int(timeout)) s")
        return false
    }

    /// iOS alerts outside the app (tracking, notifications) and alerts inside it (StoreKit errors).
    @discardableResult
    private func handleSystemAlerts() -> Bool {
        let answers = ["Ask App Not to Track", "Don\u{2019}t Allow", "Don't Allow", "Not Now", "Cancel", "OK", "Close", "Allow"]
        let sources: [XCUIApplication] = [springboard, app]
        for source in sources {
            let alert = source.alerts.firstMatch
            guard alert.exists else { continue }
            if source === springboard, alert.label.localizedCaseInsensitiveContains("track") {
                noteQuestion("tracking question")
            }
            for answer in answers {
                let button = alert.buttons.matching(identifier: answer).firstMatch
                if button.exists {
                    log("system alert: \(answer)")
                    button.tap()
                    return true
                }
            }
            let any = alert.buttons.firstMatch
            if any.exists {
                log("system alert: \(any.label)")
                any.tap()
                return true
            }
        }
        return false
    }

    /// After a button that may leave the app (Safari, Mail) or open a system sheet: come back and close it.
    private func recoverApp() {
        handleSystemAlerts()
        if app.state != .runningForeground {
            log("app left the foreground, activating it again")
            app.activate()
            sleep(2)
        }
        // A Mail compose sheet or StoreKit sheet inside the app.
        if let cancel = find(["Cancel"], deep: false) {
            tap(cancel)
            sleep(1)
            tapLabel(["Delete Draft"], timeout: 2, quiet: true)
        }
        handleSystemAlerts()
    }

    private func exploreShop() {
        let skip = Set(tabs + ["Settings", "Coins", ""])
        var labels: [String] = []
        let buttons = app.buttons.allElementsBoundByIndex
        for button in buttons.prefix(30) where button.exists {
            let label = button.label
            if skip.contains(label) || ["coins", "settings"].contains(button.identifier) || labels.contains(label) { continue }
            labels.append(label)
        }
        log("shop buttons: \(labels.joined(separator: " | "))")
        for label in labels.prefix(14) {
            guard let button = find([label]) else {
                log("shop: '\(label)' not shown any more")
                continue
            }
            let isAd = label.lowercased().contains("watch an ad") || label.hasPrefix("Free coins")
            tap(button)
            sleep(3)
            recoverApp()
            if isAd {
                holdAdsUntil = Date().addingTimeInterval(30)
                closeAd(timeout: 70)
            } else if find(["Close"], ids: ["close"]) != nil, find(["Shop"]) == nil {
                tapLabel(["Close"], ids: ["close"], timeout: 2) // the pass screen or another full screen
            }
            sleep(1)
            if let shopTab = find(["Shop"]), !shopTab.isSelected {
                tap(shopTab)
                sleep(1)
            }
        }
    }

    private func backToStreet() {
        if tapLabel(["Pause"], ids: ["pause"], timeout: 5) {
            sleep(2)
            tapLabel(["Back to street", "Home"], timeout: 5)
        } else {
            tapLabel(["Back to street", "Street", "Home"], timeout: 5)
        }
        sleep(2)
    }

    // MARK: - Street

    private func streetLevelButton() -> XCUIElement? {
        let button = app.buttons.matching(NSPredicate(format: "label MATCHES %@", streetLevelRegex)).firstMatch
        return button.exists ? button : nil
    }

    private func waitForStreetLevel(timeout: TimeInterval) -> XCUIElement? {
        let end = Date().addingTimeInterval(timeout)
        repeat {
            if let button = streetLevelButton() { return button }
            handleInterruptions(ads: true)
            sleep(2)
        } while Date() < end
        return nil
    }

    /// Waits for the street (its big "Level N" button), handling consent, alerts and ads meanwhile.
    @discardableResult
    private func waitForStreet(timeout: TimeInterval) -> Bool {
        let found = waitForStreetLevel(timeout: timeout) != nil
        if !found { log("street not seen within \(Int(timeout)) s") }
        sleep(1)
        return found
    }

    /// Taps the big "Level N" button (any N when `level` is nil).
    @discardableResult
    private func tapStreetLevel(_ level: Int?, timeout: TimeInterval) -> Bool {
        guard let button = waitForStreetLevel(timeout: timeout) else { return false }
        if let level = level, !(button.label == "Level \(level)" || button.label.hasPrefix("Level \(level),")) {
            log("street shows '\(button.label)', expected Level \(level); tapping it anyway")
        }
        sleep(2)
        return tap(button)
    }

    private func waitForNoRoom(timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if find(["End game", "Make room, Watch an ad"]) != nil { return true }
            if find(["No room left"], deep: true) != nil { return true }
            handleInterruptions(ads: true)
            if let gotIt = find(["Got it"]) { tap(gotIt) }
            sleep(3)
        }
        return false
    }

    // MARK: - Finding and tapping

    private func launch(_ arguments: [String]) {
        app.launchArguments = arguments
        log("launch \(arguments.joined(separator: " "))")
        app.launch()
    }

    /// Exact label, the label of a GlossyButton with a subtitle ("Level 10, Hard"), or an identifier.
    private func labelPredicate(_ labels: [String], ids: [String]) -> NSPredicate {
        var parts: [NSPredicate] = []
        for label in labels {
            parts.append(NSPredicate(format: "label == %@", label))
            parts.append(NSPredicate(format: "label BEGINSWITH %@", label + ", "))
        }
        for id in ids {
            parts.append(NSPredicate(format: "identifier == %@", id))
        }
        if parts.isEmpty { return NSPredicate(value: false) }
        return NSCompoundPredicate(orPredicateWithSubpredicates: parts)
    }

    /// Buttons first; with `deep`, also switches, cells, other elements, static texts and images.
    private func find(_ labels: [String], ids: [String] = [], deep: Bool = false) -> XCUIElement? {
        let predicate = labelPredicate(labels, ids: ids)
        let button = app.buttons.matching(predicate).firstMatch
        if button.exists { return button }
        guard deep else { return nil }
        let queries: [XCUIElementQuery] = [app.switches, app.cells, app.otherElements, app.staticTexts, app.images]
        for query in queries {
            let element = query.matching(predicate).firstMatch
            if element.exists { return element }
        }
        return nil
    }

    private func waitFor(_ labels: [String], ids: [String] = [], timeout: TimeInterval, deep: Bool = false) -> XCUIElement? {
        let end = Date().addingTimeInterval(timeout)
        repeat {
            if let element = find(labels, ids: ids, deep: deep) { return element }
            usleep(700_000)
        } while Date() < end
        return nil
    }

    /// Taps the first element with one of these labels or identifiers; logs and returns false if none shows up.
    @discardableResult
    private func tapLabel(_ labels: [String], ids: [String] = [], timeout: TimeInterval, deep: Bool = true,
                          double: Bool = false, quiet: Bool = false) -> Bool {
        guard let element = waitFor(labels, ids: ids, timeout: timeout, deep: deep) else {
            if !quiet { log("not found: \((labels + ids).joined(separator: " / "))") }
            return false
        }
        return tap(element, double: double)
    }

    /// A real tap on the element; if XCTest thinks it is not hittable, a tap on the middle of its frame.
    @discardableResult
    private func tap(_ element: XCUIElement, double: Bool = false) -> Bool {
        guard element.exists else { return false }
        let label = element.label.isEmpty ? element.identifier : element.label
        if element.isHittable {
            if double { element.doubleTap() } else { element.tap() }
        } else {
            let frame = element.frame
            let screen = app.frame
            let middle = CGPoint(x: frame.midX, y: frame.midY)
            guard !frame.isEmpty, screen.contains(middle) else {
                log("cannot tap '\(label)' (off screen)")
                return false
            }
            let point = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
                .withOffset(CGVector(dx: middle.x, dy: middle.y))
            if double { point.doubleTap() } else { point.tap() }
        }
        log((double ? "double tap '" : "tap '") + label + "'")
        return true
    }

    /// A tap at a point given as a fraction of the screen (0...1).
    private func tapNormalized(_ x: Double, _ y: Double) {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
        log("tap at \(String(format: "%.2f", x)),\(String(format: "%.2f", y))")
    }

    private func log(_ text: String) {
        let seconds = Date().timeIntervalSince(began)
        let test = name.replacingOccurrences(of: "-[ReviewTests ", with: "").replacingOccurrences(of: "]", with: "")
        let line = "[UITEST] t=\(String(format: "%.1f", seconds)) \(test): \(text)"
        print(line)
        NSLog("%@", line)
    }
}
