# Rowhouse — bugs found by reading the code (draft)

Source: `main` at deef35e (game code) + ce1bc27 (DEBUG review tooling only). No item here was reproduced on a device or simulator. "Proof" is always code reading; add a screenshot/clip where CI can show it. Line numbers may move by a few lines in files the review-tooling commit touched (`RowhouseShell.swift`, `RowhousePlayScreen.swift`, `AdDirector.swift`).

Totals: **P1 2 · P2 8 · P3 27** (37).

The rules engine (`RowhouseEngine`, `RowhouseGenerator`, `RowhousePlanner`) was compared with `handoff/03_PLAYABLE_PROTOTYPE/src/engine.js` (scoring, combo/idle, party with lamps/trees/snow, delivery order, meter, pending night, relink, tight, deal weights, size limit, mercy, fairness tries, colour bag, 35 % party colour, 55 % lantern, night lamp slot, retry seed, daily day number, undo restoring the RNG, capped goal counters). **No rule difference was found.** The bugs are in the flow around the engine.

---

## C-001 | P1 | Pausing or leaving during the win animation loses the win
Where: Play, any Street level or Daily Block, all sizes
Steps: 1. Place the piece that completes the last goal. 2. Within about 0.9 s tap Pause (or switch apps). 3. Tap Back to street or Start again (or let iOS end the app).
Expected: The win is recorded: stars, 20 + 5 per star, next level unlocked (GAME-DESIGN §7 `won > win screen`).
Actual: The win is never reported. The level reopens as a fresh deal on a new attempt; stars, coins and unlock are gone.
How often: sometimes (any pause / app switch / call in the ~0.95 s window)
Proof: code reading. The report is a scene action `run(.wait(forDuration: delay)) { self.onEnd?(self.state) }` — `app/Game/Board/RowhouseBoardScene+Effects.swift:355-361`. Pause is allowed while `session.report == nil` — `app/Game/App/RowhousePlayScreen.swift:130`; background auto-pauses at :124-126. Pausing pauses the scene and freezes the action (`RowhouseBoardScene.swift:136-139`). `saveOpenGame()` sees `over != 0` and drops the open game — `app/Game/Board/RowhouseBoardModel.swift:194-200`. Leaving removes the scene, so `ended()` never runs.
Likely cause: `RowhouseBoardScene.finishIfOver` (report delayed by a pausable SKAction) + `RowhouseBoardModel.saveOpenGame` (finished-but-unreported game not kept).
Found by: developer

## C-002 | P1 | Classic game over is lost if the app is killed at the revive offer or during lights-out
Where: Classic, "No room left" sheet and the ~2 s lights-out before it, all sizes
Steps: 1. Play Classic to a high score until nothing fits. 2. While "Make room" shows (or during lights-out) close the app from the app switcher — or during lights-out tap Pause, then Back to street.
Expected: The game counts as finished: best score, `endlessRunsFinished` (also used for ad pacing), Classic coins score/250 clamped 5–60 (GAME-DESIGN §8).
Actual: `recordEndlessRun` and the coin payment run only in `finishFail()`, after the player declines the offer. The open game was already deleted at game over, so best score, run count and coins vanish. Street/Daily lose the loss report and the end-of-game ad check the same way.
How often: sometimes
Proof: code reading, `app/Game/Board/RowhouseBoardModel.swift:350-364` (`ended()` clears the open game, only `reportFail`), `app/Game/App/RowhousePlayScreen.swift:493-499` (offer when `revives == 0`), :571-583 (best score / coins only in `finishFail`), `RowhouseBoardModel.swift:194-199`.
Likely cause: `RowhousePlayScreen.finishFail` / `RowhouseBoardModel.ended` — result recorded only after the offer is declined.
Found by: developer

## C-003 | P2 | Leaving at the revive offer throws away the board and the revive
Where: "No room left", Street levels and Daily, all sizes
Steps: 1. Lose a level; the offer appears. 2. Switch apps and let iOS end the app (or force-quit). 3. Open the same level.
Expected: The lost board comes back with its once-per-game revive (GAME-DESIGN §7 `lost > revive offer > ready`; "leaving the app in the middle of a game saves the state").
Actual: The level starts as a fresh deal on the next attempt; the 100-coin / ad revive can no longer be used on that board.
How often: edge case
Proof: code reading, `app/Game/Board/RowhouseBoardModel.swift:183-185` (restores only `over == 0`), :194-199 (never stores `over == 1`), :354 (cleared unconditionally).
Likely cause: `RowhouseBoardModel.saveOpenGame` / `savedState`
Found by: developer

## C-004 | P2 | Daily gift: "Take" stays tappable while the gift ad starts, so the watched ad pays nothing
Where: Street → Daily gift sheet
Steps: 1. Tap "Watch an ad for 100". 2. Before the ad covers the screen tap "Take 50 coins". 3. Watch the ad to the end.
Expected: SCREENS 31: 50, or 100 for an ad; a completed rewarded ad always pays.
Actual: "Take" pays 50 and records the day; after the ad `payGift()` returns 0, so the ad pays nothing.
How often: edge case (short gap before the ad appears)
Proof: code reading, `app/Game/Screens/Street/StreetScreen.swift:101-108` (sheet not disabled while busy), `app/Game/App/RowhouseShell.swift:418-454` (`isBusy` only guards `watchGiftAd`; `let amount = payGift(); if amount > 0`).
Likely cause: `StreetScreen` / `DailyGiftSheet` not disabled during `watchGiftAd`.
Found by: developer

## C-005 | P3 | A slow rewarded ad can lose its reward while the game runs on under it
Where: any rewarded placement, slow network/device
Steps: 1. Tap a rewarded button. 2. The SDK takes > 5 s to call `adWillPresent`.
Expected: Reward on completion; game paused while an ad is on screen.
Actual: The watchdog ends the call with `shown = false` → "No ad is available". If the ad then appears, `isShowingFullScreenAd` is already false (audio/board not paused), the reward flag is never read and the dismiss is ignored.
How often: edge case (how often the SDK is this slow is unknown)
Proof: code reading, `app/GameKitLite/Sources/Ads/AdMobAdsManager.swift:187, 205-216`
Likely cause: `AdMobAdsManager.startWatchdog` / `present`
Found by: developer

## C-006 | P3 | Goal counters flicker and can jump up after a clear
Where: Play, top bar goal counters (cats, lanterns, letters, snow)
Steps: 1. Have a cat goal at 1 to go. 2. Clear a line holding 3 cats.
Expected: Counter goes 1 → 0 as the cat arrives (GAME-DESIGN §9 fly to counter; §3 counters stop at target).
Actual: Counter shows ✓ at once; ~0.14 s later each flight adds to `inFlight`, `left = min(need, 0 + 3)` shows 3, then counts 3 → 0.
How often: always when more icons fly than the goal still needs; a short flicker on every goal clear
Proof: code reading, `app/Game/Board/RowhouseBoardModel.swift:317-320, 415`; flights delayed at `RowhouseBoardScene+Effects.swift:185-195`, `onState` immediate at `RowhouseBoardScene.swift:745`.
Likely cause: `RowhouseBoardModel.left(_:)` / `fly`
Found by: developer

## C-007 | P2 | Double tap on Hint charges twice; the second charge can silently be 30 coins
Where: Play, helper bar, any mode
Steps: 1. Have exactly 1 hint. 2. Tap Hint twice quickly, before the hint appears.
Expected: One hint shown, one charged (GAME-DESIGN §8; §6 tap rule catches double taps).
Actual: Both taps pass `count("hint") > 0`, each starts a planner task and calls `useHint`; the second finds 0 and calls `spendCoins(hintCost)`, taking 30 coins without asking.
How often: sometimes (double tap)
Proof: code reading, `app/Game/Board/RowhouseBoardView.swift:226, 242-253`; `app/Game/Board/RowhouseBoardScene+Helpers.swift` `showHint` (no in-flight guard); `app/GameKitLite/Sources/Core/Economy.swift:135-139` (coin fallback).
Likely cause: `RowhouseBoardScene.showHint` + `Economy.useHint`
Found by: developer

## C-008 | P2 | Three goals do not fit the top card on 375 pt phones with larger text
Where: Play top bar, levels with three goals (e.g. 110, 120, 130, 140, 150) and Sat/Sun Daily, 375×667, Dynamic Type xLarge and up
Steps: 1. Set text size to xxxLarge. 2. Open level 110 on an SE-size simulator.
Expected: All goals readable inside the card (GAME-DESIGN §12: Dynamic Type up to 130 % on play).
Actual: Card ≈ 237 pt wide; three goals (34 pt icon + 5 + two-digit number at 30×1.3 pt, ≥ 0.7 scale) + 2×18 spacing ≈ 252 pt: the row runs under the pause slot and Mittens. Arithmetic only, NOT measured.
How often: always for that combination (likely)
Proof: code reading, `app/Game/Board/BoardHUD.swift:26-38` (card width), :95-101 (spacing 18, no width limit), :117-123 (`30 * big`, `minimumScaleFactor(0.7)`).
Likely cause: `BoardTopBar.goalsContent`
Found by: developer

## C-009 | P2 | Dynamic Type barely works on sheets
Where: Settings, Pause, No room left, Lights out, Helper, Daily gift, Shop, Pass, Win; any device with larger text
Steps: 1. Set the largest standard text size. 2. Open Settings or Pause.
Expected: GAME-DESIGN §12 "Dynamic Type for sheets".
Actual: Only the lead paragraph (`PlayLead`, `sheetFont`, 4 call sites) scales; toggles, buttons, sheet titles use `RH.font(..., fixedSize:)`.
How often: always
Proof: code reading, `app/Game/UI/RHStyle.swift:60-78` (fixed size), :83-99 (`relativeTo:` only in `sheetFont`); `RHToggle` uses `RH.font(18)`.
Likely cause: `RH.font` used for sheet controls
Found by: developer

## C-010 | P3 | Hint ghost stays on the board after "New set"
Where: Play, after Hint then New set
Steps: 1. Tap Hint. 2. Tap New set.
Expected: Hint disappears with its piece (prototype draws it only while `st.tray[G.hint.k]` exists, `game.js:162`).
Actual: The pulsing hint keeps showing a piece no longer in the tray until the next touch.
How often: always
Proof: code reading, `app/Game/Board/RowhouseBoardScene.swift:772-782` (`newSet()` never calls `clearHint()`)
Likely cause: `RowhouseBoardScene.newSet`
Found by: developer

## C-011 | P3 | Overlays can open while a piece is held; the drop still lands behind them
Where: Play; twist card at 2, 6, 16, 31, 51, 101, 151, 201; Pause tapped with a second finger
Steps: 1. Open level 2 the first time and start dragging at once. 2. Card appears after 0.5 s. 3. Release over the board.
Expected: GAME-DESIGN §6: an interruption puts the piece back.
Actual: Drag is not cancelled when the board pauses; `land()` changes the state behind the card, its animations stay frozen until the card closes. The SwiftUI pause button is not covered by `isMultipleTouchEnabled = false`.
How often: sometimes
Proof: code reading, `app/Game/App/RowhousePlayScreen.swift:466-476` (twist timer), `app/Game/Board/RowhouseBoardScene.swift:136-139` (pause without `cancelDrag`), :346-350.
Likely cause: `RowhouseBoardScene.applyPause`
Found by: developer

## C-012 | P3 | Undo keeps Street Party coins, so parties can be farmed
Where: Play, any mode
Steps: 1. Make a Street Party (+5). 2. Undo. 3. Place the same piece again (+5). Repeat with Undos from rewarded ads.
Expected: Undo puts back the whole state (GAME-DESIGN §3 edge cases); a party pays once.
Actual: Coins and `progress.parties` are paid in `moved()` and not reversed; Classic result "Street Parties" is inflated too.
How often: always
Proof: code reading, `app/Game/Board/RowhouseBoardModel.swift:334-339`; `app/Game/Board/RowhouseBoardView.swift:235-238` (undo clears only flights)
Likely cause: `RowhouseBoardModel.moved` / undo branch in `RowhouseBoardView.use`
Found by: developer

## C-013 | P3 | New set or Crane used before the first drop is lost on resume
Where: Play, start of any game
Steps: 1. Before placing anything use New set (or Crane). 2. Go home or let the app be ended. 3. Reopen.
Expected: Open game restored (GAME-DESIGN §7).
Actual: Games with `pieces == 0` are never saved: the original tray/board come back and the helper is gone.
How often: edge case
Proof: code reading, `app/Game/Board/RowhouseBoardModel.swift:184, 194`
Likely cause: `RowhouseBoardModel.saveOpenGame` / `savedState`
Found by: developer

## C-014 | P3 | Every Street level start decodes the whole levels.json on the main thread
Where: opening any level, Next, Try again
Steps: 1. Open a level.
Expected: Levels loaded once (`RowhouseLevelBook` already caches them).
Actual: `RowhouseBoardModel.load` builds a new `LevelStore<RowhouseLevel>()` each time and decodes 300 levels on the main actor (small hitch on older phones).
How often: always
Proof: code reading, `app/Game/Board/RowhouseBoardModel.swift:109`; compare `app/Game/App/RowhouseShellSupport.swift:5-15`
Likely cause: `RowhouseBoardModel.load`
Found by: developer

## C-015 | P3 | A pass that has ended still pays its 100 daily coins once
Where: Street, app back to front on a new day after the pass lapsed
Steps: 1. Pass ends while the app is in the background. 2. Open the app next day.
Expected: Daily coins only while the pass is active.
Actual: `claimPassCoins()` runs on `.active` and tabs `onAppear` with the cached `store.isPass` (UserDefaults) before `refreshEntitlements()` finishes.
How often: edge case, once per lapse
Proof: code reading, `app/Game/App/RowhouseShell.swift:109-113, 137-139`; `app/GameKitLite/Sources/Store/Store.swift:59`; `GameServices.swift:116-125`
Likely cause: `RowhouseShell.claimPassCoins` not waiting for entitlement refresh
Found by: developer

## C-016 | P3 | Win screen and How to play still show a pass-only window light after the pass ended
Where: Win screen, How to play
Steps: 1. Select Northern Lights with an active pass. 2. Let the pass end. 3. Win a level.
Expected: Pass light falls back to Candle (as on Street and board).
Actual: These read `save.data.selectedSkin` without the pass check.
How often: always after a lapse
Proof: code reading, `app/Game/App/RowhousePlayScreen.swift:246, 314`; `app/Game/Screens/Onboarding/OnboardingModel.swift:91` (compare `RowhouseBoardModel.swift:276-282`)
Likely cause: missing `activeSkin` rule in those two places
Found by: developer

## C-017 | P3 | Restore can run twice and a cancelled sign-in says "nothing found"
Where: Settings → Restore, Pass → Restore
Steps: 1. Double-tap Restore. — or — 1. Tap Restore, cancel the Apple ID sign-in.
Expected: One restore; a cancel says so.
Actual: No busy guard (two `AppStore.sync()` / two prompts); cancel falls through to "No earlier purchase was found…".
How often: sometimes
Proof: code reading, `app/Game/App/RowhouseShell.swift:690-705`; `app/GameKitLite/Sources/Store/Store.swift:154-163`
Likely cause: `RowhouseShell.restore`
Found by: developer

## C-018 | P2 | All rewarded offers are hidden for new players until level 3 (forever for Daily-only players)
Where: Daily gift, helper sheet, No room left, Shop free coins / Try once, Win double coins; fresh install
Steps: 1. Fresh install, finish onboarding. 2. Open Daily gift, or empty a helper on levels 1–3.
Expected: Rewarded ads "stay for everybody, always by choice" (MONETIZATION rule table); ConsentManager's own design allows consent "earlier if the player taps a rewarded offer".
Actual: On first launch the ad SDK is not started (`askedBefore` false) → `isRewardedReady` false → every rewarded button becomes "No video right now"; the consent-first path in `GameServices.watchRewarded` is unreachable. Daily wins do not raise progress, so a Daily-only player never reaches `consentAfterLevel` and never sees any ad.
How often: always on a fresh install until level 3 (or 3 Classic games)
Proof: code reading, `app/GameKitLite/Sources/Ads/ConsentManager.swift:30-41`; `app/GameKitLite/Sources/App/GameServices.swift:139-148`; `app/Game/App/RowhouseShell.swift:142-144` (`canWatchRewarded`); `RowhousePlayScreen.swift:547` (daily `journeyLevel` nil)
Likely cause: `canWatchRewarded` requires a loaded ad before consent can start
Found by: developer

## C-019 | P2 | No interstitial at Classic game over after a "Make room" (package documents disagree)
Where: Classic result, progress ≥ 4
Steps: 1. Play Classic until nothing fits. 2. Make room (ad or 100 coins). 3. Lose again, End game.
Expected: Prototype `ui.js:11` `if (revived && kind !== 'classic') return false` and MONETIZATION flow line "CLASSIC … one Make room [R] > End game > [I] > result" show an interstitial. (MONETIZATION table row "none if the game was revived" reads the other way — owner to decide.)
Actual: `finishFail` skips `levelEnded` whenever `session.revives > 0`, Classic included (deliberate "M5").
How often: always (MONETIZATION estimates 15–30 % of Classic games are revived)
Proof: code reading, `app/Game/App/RowhousePlayScreen.swift:586-590`
Likely cause: `RowhousePlayScreen.finishFail`
Found by: developer

## C-020 | P2 | Pass holders get the daily 100 coins twice
Where: Street → Daily gift, pass active
Steps: 1. Active No-Ads Pass. 2. Open the app on a new day. 3. Open Daily gift, take 100 (or 200 with ad).
Expected: Prototype pays the pass bonus through the gift itself (`ui.js:5, 111-112`, `COINS.passGift` 100, 200 with ad); MONETIZATION/pass screen promise "100 coins a day".
Actual: 100 coins are added automatically and silently (`claimPassGift`) and the gift sheet pays 100/200 on top: 200–300 a day.
How often: always, every day, every pass holder
Proof: code reading, `app/Game/App/RowhouseShell.swift:109-116, 137-139`; `app/GameKitLite/Sources/Core/Economy.swift:180-186`; `app/Game/Screens/Street/StreetScreen.swift:22`
Likely cause: `RowhouseShell.claimPassCoins` + `StreetModel.giftAmount` both pay the pass bonus
Found by: developer

## C-021 | P3 | "Free coins" rewarded ad is logged as placement "booster"
Where: Shop → Free coins
Steps: 1. Watch the free-coins ad.
Expected: MONETIZATION week-1 table measures rewarded ads per placement.
Actual: Logged as `booster`, same as helper ads.
How often: always
Proof: code reading, `app/Game/App/RowhouseShell.swift:537-541`; `app/GameKitLite/Sources/Ads/AdsManager.swift` (`RewardedPlacement` has no free-coins case)
Likely cause: missing placement
Found by: developer

## C-022 | P3 | Texts missing from strings.en.json; gift "come back tomorrow" toast missing
Where: notifications, reminder question, play toasts, Settings
Steps: Read the screens.
Expected: Texts come from `strings.en.json` (identical to the package copy); prototype shows `gift.tomorrow` after the gift; `set.restore` = "Restore purchases".
Actual: Hard-coded: notification "Today's Daily Block is ready" / "A fresh board is waiting on your street." (`RowhouseShell.swift:102-103`), reminder question (`RowhouseShellSupport.swift:66`), "No hint right now" (`RowhouseBoardView.swift:251`), "No video right now" (`PlayParts.swift:40`), all toasts (ad closed early, no ad, not enough coins, purchase/restore results). No gift-tomorrow toast. Settings says "Restore".
How often: always
Proof: code reading, as listed
Likely cause: RowhouseShell, RowhouseShellSupport, RowhouseBoardView, RowhouseSettingsSheet
Found by: developer

## C-023 | P3 | "Try once" link is 40 pt tall
Where: Shop, window lights, all sizes
Steps: 1. Open Shop, look at an unowned light.
Expected: GAME-DESIGN §12 controls at least 44 pt.
Actual: `.frame(maxWidth: .infinity, minHeight: 40)`.
How often: always
Proof: code reading, `app/Game/Screens/Meta/RHShopScreen.swift:353-360`
Likely cause: `RHShopScreen` skin tile
Found by: developer

## C-024 | P3 | Crane cannot be aimed with VoiceOver
Where: Play, helper bar + board, VoiceOver on
Steps: 1. VoiceOver on. 2. Activate Crane. 3. Try to pick a house.
Expected: Every helper usable (GAME-DESIGN §12).
Actual: The board is one element (`children: .ignore`) with only "Place …" actions; a double-tap sends one tap at the centre, so Crane always lifts the centre patch (or nothing).
How often: always with VoiceOver
Proof: code reading, `app/Game/Board/RowhouseBoardView.swift:92-100`; `app/Game/Board/RowhouseBoardScene.swift:310-317`
Likely cause: no crane custom actions while `isPickingForCrane`
Found by: developer

## C-025 | P3 | After level 300, "Next" and the Level button replay level 300
Where: Win screen of level 300; Street
Steps: 1. Win level 300. 2. Tap Next.
Expected: GAME-DESIGN §11: after 300, Classic and Daily go on, levels replayable for stars (no endless replay of 300 as "next").
Actual: `makeSession(.journey)` clamps to 300; the Street button reads "Level 300" (StreetModel comment says "301 once everything is built").
How often: always at the end
Proof: code reading, `app/Game/App/RowhouseShell.swift:268-272`; `app/Game/Screens/Street/StreetScreen.swift:6`
Likely cause: `RowhouseShell.makeSession`
Found by: developer

## C-026 | P3 | Street and Daily do not update at midnight while open
Where: Street, Daily tabs
Steps: 1. Leave the app open on the Street across midnight.
Expected: SCREENS 05: gift button comes back on a new day; Daily dot / "New board today" update.
Actual: `giftAvailable`, `dailyDoneToday`, `tabDots`, `isNight` are only recomputed on another redraw; no day-change signal.
How often: edge case
Proof: code reading, `app/Game/App/RowhouseShell.swift` (`streetModel`, `isNightNow`, `tabDots`; no `.NSCalendarDayChanged`/`TimelineView`)
Likely cause: RowhouseShell
Found by: developer

## C-027 | P3 | Analytics: names differ from GAME-DESIGN §13, several events missing, console only
Where: whole app
Steps: Read `Analytics.swift`.
Expected: §13 events `level_start`, `level_win`, `tutorial_step`, `street_party`, `night`, `helper_got`, `skin_set`, `revive_offer`… for the week-1 numbers in MONETIZATION.
Actual: Names are the kit's (`level_started`, `level_won`, `level_revived`…); `tutorial_step`, `street_party`, `night`, `helper_got`, `skin_set` are never logged; the only sink is `ConsoleAnalytics`.
How often: always
Proof: code reading, `app/GameKitLite/Sources/Core/Analytics.swift:8-50, 72-75`
Likely cause: kit defaults, no backend chosen
Found by: developer

## C-028 | P3 | Economy remote config only partly used; screens and payouts can disagree
Where: Shop, Daily gift, helper sheet
Steps: 1. Host a remote config with `coinPackSmall` 700, `dailyGiftCoins` [80] or `hintCost` 40.
Expected: MONETIZATION: values from remote config; the button says what you get.
Actual: Shop tiles always show 600/1,800/4,500 while the grant uses config values; gift sheet shows 50/100 while `payGift` pays the larger of config and default; helper prices from hard-coded `RowhouseRules.prices` (ignores `hintCost`, `boosterCost`). No effect while `RemoteConfigURL` is empty.
How often: only when config changes these values
Proof: code reading, `app/Game/Screens/Meta/RHShopScreen.swift:97-104`; `app/GameKitLite/Sources/App/GameServices.swift:74-84`; `app/Game/App/RowhouseProgress.swift:95`; `RowhouseShell.payGift` :418
Likely cause: hard-coded numbers in RHShopScreen, StreetModel, RowhouseRules
Found by: developer

## C-029 | P3 | Toasts are not read by VoiceOver
Where: every toast ("No ad is available right now.", "Not enough coins.", purchase results)
Steps: 1. VoiceOver on. 2. Tap a rewarded offer with no fill, or buy something.
Expected: Result announced (GAME-DESIGN §12).
Actual: `MetaToast` is plain text with hit-testing off; no `UIAccessibility.post(.announcement)`.
How often: always with VoiceOver
Proof: code reading, `app/Game/Screens/Meta/MetaKit.swift:191-209`; `RowhouseShellSupport.swift` (`RowhouseToastLayer`)
Likely cause: `RowhouseShell.show` / `RowhousePlayScreen.show`
Found by: developer

## C-030 | P3 | Classic result: coins earned not shown without an ad; Street Parties undercounted after resume
Where: Classic result (23_classic_over)
Steps: 1. End a Classic game while no rewarded ad is loaded. — or — 1. Leave a Classic game midway, come back, finish it.
Expected: The player sees what the game paid; Parties covers the whole game.
Actual: Coins appear only inside the "+N" double button, hidden when no ad is ready. `partiesAtStart` is taken when the screen opens, so parties before the resume are left out.
How often: sometimes
Proof: code reading, `app/Game/Screens/Play/ClassicOverScreen.swift` (`canDouble` branch, no coins stat); `app/Game/App/RowhousePlayScreen.swift:358, 581`
Likely cause: ClassicOverScreen layout; `RowhousePlayScreen.begin`
Found by: developer

## C-031 | P3 | Daily reminder cannot be turned on later
Where: Settings
Steps: 1. Answer "No thanks" to the reminder question (Daily win, day 3+).
Expected: `Notifications.turnOn` comment: "also for the switch in Settings".
Actual: No reminder row in Settings and `reminderAsked = true` stops the question; the player can never opt in later. (SCREENS 30 lists no switch either — product decision.)
How often: always
Proof: code reading, `app/Game/App/RowhouseSettingsSheet.swift:53-96`; `app/GameKitLite/Sources/App/Notifications.swift`
Likely cause: missing Settings row
Found by: developer

## C-032 | P3 | App-open ad can land on the Pass paywall, Settings or a sheet
Where: Pass screen, Settings, gift / level card; day 2+, away > 4 h
Steps: 1. Open the No-Ads Pass screen. 2. Leave for 4+ hours. 3. Come back.
Expected: No app-open ad on a purchase screen.
Actual: `appDidBecomeActive` checks only `isInGame` (play, onboarding, How to play), not `showsPass` / `showsSettings`.
How often: edge case
Proof: code reading, `app/GameKitLite/Sources/Ads/AdDirector.swift:175-200`; `app/Game/App/RowhouseShell.swift:126-133` (`isInGameRoute`)
Likely cause: `RowhouseShell.isInGameRoute`
Found by: developer

## C-033 | P3 | "Try once" can resume an old Classic game instead of starting one
Where: Shop → window light → Try once, with a Classic game left open
Steps: 1. Start Classic, place a few pieces, Back to street. 2. Shop → Try once on Rose, watch the ad.
Expected: GAME-DESIGN §8: the light for one Classic game (a new one).
Actual: `trySkin` opens `makeSession(.endless)`; `savedState()` matches any open Classic game (`level` 0, `day` 0 outside Daily), so the old game resumes with the trial light.
How often: always when a Classic game is open
Proof: code reading, `app/Game/App/RowhouseShell.swift:586-595`; `app/Game/Board/RowhouseBoardModel.swift:104, 182-185`
Likely cause: `RowhouseShell.trySkin` does not drop the open Classic game
Found by: developer

## C-034 | P3 | StoreKit config describes the pass as "No ads"
Where: `Products.storekit` (local purchase sheets)
Steps: 1. Open the subscription in a StoreKit test sheet.
Expected: The pass removes forced ads only; rewarded stay (MONETIZATION).
Actual: Descriptions "No ads, 3 hints, 100 coins a day". ASC script correctly says "No forced ads…".
How often: always (local testing only)
Proof: code reading, `app/Products.storekit:90, 111`; `tools/asc/subscriptions.mjs:17`
Likely cause: wording in `Products.storekit`
Found by: developer

## C-035 | P3 | Twist-card guard compares "line", level data uses "lines"
Where: code only (level 1)
Steps: —
Expected: Schema: there is no card for `lines`.
Actual: Guard `key != "line"` never matches; harmless today only because level 1 is not in `RowhouseTwists.levels`.
How often: never visible
Proof: code reading, `app/Game/App/RowhousePlayScreen.swift:469`; `handoff/04_LEVELS/schema.md` (twist key `lines`)
Likely cause: typo
Found by: developer

## C-036 | P3 | Pass paywall has no "Try again" when prices fail to load
Where: Pass screen, offline
Steps: 1. Open the pass with no network.
Expected: Store comment: "The paywall shows a Try again button while products is empty".
Actual: Only "Prices could not load. Try again later." with the button disabled; must close and reopen.
How often: offline only
Proof: code reading, `app/Game/Screens/Meta/PassScreen.swift:101-105, 120`; `app/GameKitLite/Sources/Store/Store.swift:111-113`
Likely cause: PassScreen
Found by: developer

## C-037 | P3 | Yesterday's unfinished Daily Block is silently replaced after midnight
Where: Daily Block, game left open across midnight
Steps: 1. Start today's Daily, place a few pieces, leave. 2. Open Daily after midnight.
Expected: Not specified; player may expect to finish yesterday's board (it would still count for its own day, R03-10-025).
Actual: `open.day == day` fails, so today's board starts and yesterday's progress is dropped without a word.
How often: edge case
Proof: code reading, `app/Game/Board/RowhouseBoardModel.swift:104, 184`
Likely cause: `RowhouseBoardModel.savedState` (by design)
Found by: developer

---

### Not bugs: deliberate or doc-level differences seen while reading
- No drag tilt (`BoardTokens.maxTilt` unused); ghost at 35 % instead of 62 %; `no_fit` only after > 24 pt travel; drop needs half a cell of travel.
- HUD stars use `<`, result uses `<=` — matches `ui.js:128`, not an off-by-one.
- Clock before 1 Jan 2026 gives a negative day: play background name `bg_play_<=0>` missing, no crash (prototype same maths).
- `RowhouseProgress.catsHome` is decoded but never increased (unused field).
- Banner is adaptive (≈50–65 pt), so the cell on 375×667 can be slightly under the 43 pt in SCREENS (NOT measured).
- `ForceTestAds = true` in `Config.plist` (fine for TestFlight, must be false for the App Store).
