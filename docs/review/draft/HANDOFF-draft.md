# Rowhouse: Block Puzzle — HANDOFF (draft, sections 4–12)

Written from code reading of `main` at **deef35e** (last game-code commit, 2026-12-23) plus **ce1bc27** (DEBUG-only review tooling: `ReviewTools.swift`, `UITests/`, `review.yml`; no game change intended). Nothing in this draft was run on a device or simulator. Sections 1–3 and the numbers in 7/8 come from CI.

Paths are relative to the repo root. `app/` = the Xcode project, `handoff/` = the designer package.

---

## 1. Build
_(filled from CI)_

## 2. How to run it
_(filled from CI)_

## 3. Tested on
_(filled from CI)_

---

## 4. What is finished, half finished and missing

### 4a. SCREENS.md, row by row

| # | Screen | State | What the code does (and what differs) |
|---|---|---|---|
| 01 | Splash | done | `Game/Screens/Meta/RHSplashScreen.swift`: logo, "Block Puzzle" sign, `mittens_wave`, 8 houses light up 0.14 s apart, `onDone` at about 1.35 s (limit is 1.5 s). No ad on cold start (`AdPacer.appOpen` returns `.appLaunch` when there is no "away" time). |
| 02–04 | Onboarding 1–3 | done | `Game/Screens/Onboarding/OnboardingView.swift`, `OnboardingModel.swift`, `OnboardingBoards.swift`: three real boards (fill a row; row + column with one drop; one-colour street = Street Party), pointing hand, Skip, "Open my town". Also reused for Settings → How to play. Only on first start (`RowhouseProgress.onboardingDone`). |
| 05 | Street (home) | done | `Game/Screens/Street/StreetScreen.swift`, `StreetPlotView.swift`, `RowhouseStreet.swift`: coin pill, gear, street name + "N of 50 houses built", No-Ads Pass and Daily gift side buttons (gift hides when taken), 300 plots in a horizontal `ScrollView` centred on the current plot, Level button (red "Hard" on every 10th), Classic and Daily Block cards, tab bar (Street, Daily, Residents, Shop). Gaps: the side button "No-Ads Pass" also shows to pass owners (opens the pass screen in "active" state); the street does not refresh at midnight while open (C-026). |
| 06 | Level card | done | `Game/Screens/Street/LevelCardSheet.swift`: stars, goal chips, "Play" / "Play again". |
| 07–12 | Play, six streets | done | `Game/App/RowhousePlayScreen.swift` + `Game/Board/*`: pause, goals card with level number and stars, Mittens, bulbs, board, tray, Undo / Hint / Crane / New set, banner slot. Background per world `bg_play_<world>_day/night`. Banner from progress level 6, space reserved from level 1 (`BannerSlot`, `director.reservedBannerHeight`). The banner is the adaptive one (SDK height, about 50–65 pt), not a fixed 50 pt. |
| 13 | Drag preview | done (with differences) | `RowhouseBoardScene.swift` (drag, ghost, line preview with gold frame). Differences: no tilt (constant `BoardTokens.maxTilt` unused), ghost tiles at 35 % not 62 %. |
| 14 | Street Party | done | `RowhouseBoardScene+Effects.swift` (`message("party")`, bunting), `BoardHUD.swift` sky confetti, +5 coins per party (`RowhouseBoardModel.moved`). |
| 15 | Night | done | Meter → `pending` → night on next deal; dark sky crossfade, all windows lit, ×2, lamp post in tray (engine + scene). |
| 16 | Classic | done | `RowhouseGenerator.classic`, large score + best in `BoardTopBar`; street picture rotates with `endlessRunsFinished % 6 + 1`. |
| 17 | Twist card | done | `Game/Screens/Play/TwistCardSheet.swift`, shown 0.5 s after board appears at levels 2, 6, 16, 31, 51, 101, 151, 201, once per key (`seenTwists`). |
| 18 | Helper sheet | done | `Game/Screens/Play/HelperSheet.swift` through `RowhousePlayBridge`: "Watch an ad for 1" (hidden → "No video right now" when no ad is loaded) and "Buy 1" for 20/30/80/60 coins. |
| 19 | Pause | done | `Game/Screens/Play/PauseSheet.swift`: Sound, Music, Vibration, Resume, Start again, Back to street. No ad on leave. Opens itself when the app goes to background. |
| 20 | Revive offer ("No room left") | done (changed) | `Game/Screens/Play/ReviveSheet.swift`: what was still needed / score, Make room (ad), 100 coins, End game. Once per game in every mode. The coin way is always offered. |
| 21 | Lights out | done | `Game/Screens/Play/LostSheet.swift`: Mittens asleep, Try again (new deal = next attempt), Back to street. |
| 22 | Win ("Moved in") | done | `Game/Screens/Play/WinScreen.swift`: stars, new house builds storey by storey, houses placed, coins, Double coins (ad), Next; resident or landmark line when one is due. Daily wins show "House {day} joins Daily Block" (prototype returns to the Daily page). |
| 23 | Classic result | done (changed) | `Game/Screens/Play/ClassicOverScreen.swift`: score, best, lines lit, Street Parties, Play again, "+N" double-coins button (ad), Street. "New best score" with happy Mittens. The coins earned are only visible inside the double button (C-030). |
| 24 | Daily Block | done | `Game/Screens/Meta/DailyScreen.swift`: month house with one window per day, today framed, streak, Play today; won window lights, 60 coins once per day. |
| 25 | Residents | done | `Game/Screens/Meta/ResidentsScreen.swift`: 12 resident windows (levels 3, 8, 14, 22, 32, 45, 60, 80, 105, 140, 190, 240), 7 landmarks, locked ones as shapes with "Level N". |
| 26 | Resident card | done | `Game/Screens/Meta/ResidentCardSheet.swift`: portrait, name, one sentence; doorbell sound. |
| 27 | Shop | done | `Game/Screens/Meta/RHShopScreen.swift`: pass card, Remove Ads, three coin packs (StoreKit prices), Free coins +30 (ad), six window lights (buy / use / Try once). Coin amounts on the tiles are hard-coded (C-028). |
| 28–29 | No-Ads Pass yearly / monthly | done | `Game/Screens/Meta/PassScreen.swift`: close button, four benefits, two plans, terms text per plan, Restore · Terms · Privacy. "7 days free" only when `store.isTrialAvailable`. Shows "Prices could not load. Try again later." offline, with no retry button (C-036). |
| 30 | Settings | partly | `Game/App/RowhouseSettingsSheet.swift`: Sound, Music, Vibration, Lift houses high, How to play, Help (mailto), Privacy, Ad choices (only where UMP says it is required), Terms, Restore, version. **Language row removed** (English only). No reminder switch (C-031). |
| 31 | Daily gift | done (changed) | `Game/Screens/Street/DailyGiftSheet.swift`: 50 coins or 100 for an ad; with the pass 100 / 200 (prototype `passGift`). Pass holders also get 100 automatic coins a day on top (C-020). |
| 32 | Ad placeholder | done (DEBUG only) | `Game/Screens/Play/AdPlaceholderView.swift`: grey panel, shown only in `-preview` mode with `MockAdsManager` (`RowhouseShell.swift:78-82`). Real builds show AdMob (Google test ads in Debug/TestFlight). |

### 4b. GAME-DESIGN.md, section by section

| § | Point | State | Where / note |
|---|---|---|---|
| 2 | 8×8 board, cell fields col/link/snow/item/mail | done | `Game/Rules/RowhouseState.swift`, `RowhouseEngine.swift` |
| 2 | 37 shapes, weights, order | done | `RowhouseEngine.swift` (shape table, checked by `GameTests/RowhouseEngineTests.swift` against `test-vectors.json`) |
| 2 | Tile variants S/B/T/M + relink after clear | done | engine `relink`, `Game/Board/HouseNode.swift` textures `h<c><v><0/1/n>` |
| 2 | Colour-blind distinct roofs/windows | done (art) | tile art unchanged from package |
| 3 | `place()` steps 1–9, combo/idle, party (lamp = any, trees ignored), delivery order, snow, scoring, +300 empty board, meter, pending night, won-before-deal, lost, tight | done | `RowhouseEngine.place`, ported line by line from `engine.js` (code review found no differences) |
| 3 | Edge cases (snow-full line stays, crossing cell once, lantern moves with cell, capped goals, undo restores rng) | done | engine; undo = whole `RowhouseState` snapshot. Gap: coins/party count paid outside the state are not undone (C-012). |
| 4 | Fair dealer: clear chance, weights by hard, size limit, mercy, fairness test 24+24+3 cottages, colour bag, 35 % party colour, 55 % lantern, night lamp post | done | `RowhouseEngine.deal` / `RowhouseGenerator.swift` |
| 4 | Classic hard +0.01/set max 0.60 | done | `RowhouseGenerator.classic` |
| 5 | 300 levels from `levels.json` (file identical to `handoff/04_LEVELS/levels.json`) | done | `app/Resources/levels.json`, `RowhouseLevel.swift`, `LevelStore` |
| 5 | Twist schedule + cards | done | `RowhouseTwists.levels`, `TwistCardSheet` |
| 5 | Stars by par, countdown to next lost star | done | `RowhouseEngine.stars`, `BoardTopBar` (`starsLeft`) |
| 5 | Retry seed + n×7919 | done | `RowhouseBoardModel` / attempts in `RowhouseProgress.attempts`; attempt counted at first move |
| 5 | Daily `fairDaily(day)`, Mon gentle → Sun hard, streak, month house | done | `RowhousePlanner.fairDaily`, `Economy.recordDailyWin`, `DailyScreen`; `GameTests/daily-vectors.json` |
| 6 | Pick up anywhere in tray third, tap rule 180 ms/6 pt, size 1.03 in 170 ms, lift 58/26, gain 1.14, follow 55 %, magnet 1.05, line preview, drop 90 ms + squash, miss 240 ms + `no_fit`, second finger ignored | done (with differences) | `BoardMotion.swift` (`BoardTokens`), `RowhouseBoardScene.swift`. Differences: **no tilt**; ghost **35 %** not 62 %; `no_fit` only after > 24 pt travel; a drop needs half a cell of travel (QA fix "press-hold places nothing"). |
| 6 | Pieces that fit nowhere at 34 % | done | `RowhouseBoardScene+Tray.swift` |
| 7 | State machine splash > onboarding > home, play states, revive once, interstitial before win/result | done | `RowhouseShell.swift` routes, `RowhousePlayScreen.handle/finishWin/finishFail` |
| 7 | Leave mid-game → state JSON saved and restored | partly | per-mode open games in `RowhouseProgress.openGames`, saved on pause / resign active / background / disappear. Not saved: games with 0 drops (C-013), lost games at the revive offer (C-003), a won game whose report is still pending (C-001). |
| 8 | Helpers: start 3/2/2/2, coins 20/30/80/60, ad = 1 | done | `RowhouseRules.startHelpers/prices`, `HelperSheet`. Remote config `hintCost`/`boosterCost` ignored (C-028). |
| 8 | Make room (revive) 4×4 fullest patch, kind set, once per game, 100 coins | done | `RowhouseEngine.revive`, `ReviveSheet` |
| 8 | Coins in (150 start, 20+5/star, replay 5 per new star, party 5, daily 60, gift 50, free 30, Classic score/250 clamp 5–60, packs 600/1800/4500) | done | `Economy.recordJourneyWin`, `RowhouseRules`, `GameServices` |
| 8 | Window lights: Moonlight 500, Rose 800, Mint 800, Northern Lights + Stained Glass with pass, Try once for one Classic game | done | `RowhouseRules.skins`, `RHSkin` (`TownFolk.swift`), `RowhouseTrySkin` (memory only, so it ends on app restart). "Try once" can resume an old Classic game (C-033). |
| 8 | Ads rules | done (one difference) | `GameKitLite/Sources/Core/AdPacer.swift`, `Ads/AdDirector.swift`. Revived Classic game gets no interstitial (prototype shows one) (C-019). |
| 8 | App-open after 4 h from day 2 | done | `AdDirector.appDidBecomeActive`, `AdPacer.appOpen` |
| 8 | No-Ads Pass €3.99/m, €19.99/y + 7 days, 3 hints + 100 coins a day, pass skins; Remove Ads €7.99 | done | `Store.swift`, `Economy.claimPassGift`, `freeHintsLeft` |
| 9 | Motion table | done | `BoardTokens` durations match the table (deal 320/70, drop 90, squash 300, back 240, clear 300 + 30/cell, beam 560, float text 1100, fly 620, lights-out 70/row) |
| 9 | Reduce Motion | done | `calm` paths in scene (200 ms glow beam, no shake/confetti), sheets fade |
| 9 | Windows lit by fixed random < meter × 0.85 | done | `RowhouseBoardScene.swift:298-300` |
| 10 | Sounds + haptics per event, variants no repeat, music ducking, silent during ads | done | `GameKitLite/Sources/Feel/AudioManager.swift`, `Haptics.swift`, `Resources/sounds.json` (all 24 events, 43 files present) |
| 11 | Play layout, cell = min((w−30)/8, height) | done | `RowhouseBoardScene.layout()` (scene) + `RowhouseBoardView` (70 top bar, 44 helpers, 12/20 free). Cell on SE depends on the adaptive banner height (NOT TESTED). |
| 11 | Mayor mood idle / happy 1.3 s / worried > 70 % or tight | done | `RowhouseBoardModel.swift:300-301`, `BoardHUD.swift` |
| 11 | Residents at 3…240, landmarks every 10th plot, cycle of 7 | done | `RowhouseRules.residents/landmarks`, `RHTown` |
| 11 | After level 300 | partly | Classic and Daily go on; "Next" and the Level button replay level 300 (C-025) |
| 12 | VoiceOver: tray slots, board description, "Place at row, column" actions | done (gaps) | `Game/Board/BoardAccess.swift`. Crane cannot be aimed with VoiceOver (C-024); toasts are not announced (C-029). |
| 12 | Dynamic Type sheets, 130 % on play | partly | Only `sheetFont` (4 call sites) scales; most sheet text uses fixed sizes (C-009). Three goals overflow on SE at large sizes (C-008). |
| 12 | Switches for vibration, sound, music, lift height | done | `RowhouseSettingsSheet`, `PauseSheet` |
| 12 | Controls ≥ 44 pt | partly | "Try once" link is 40 pt tall (`RHShopScreen.swift:359`) |
| 13 | Analytics events | partly | `GameKitLite/Sources/Core/Analytics.swift`: different event names (`level_won` not `level_win`, …), several events missing (`tutorial_step`, `street_party`, `night`, `helper_got`, `skin_set`), and the only sink is `ConsoleAnalytics` (no backend). |

### 4c. MONETIZATION.md

| Point | State | Note |
|---|---|---|
| No forced ad before level 4; 60 s gap; dense from 15 with 40 s; 60 s after rewarded; never two in a row | done | `AdPacer.commonBlock/spacingBlock`, `AdHistory` persisted (QA fix "persisted ad pacing"); `GameKitLite/Tests/AdPacerTests.swift` + `adpacer_cases.json` |
| Progress level counts, not the replayed level; Classic games count as levels | done | `AdDirector.progressLevel(currentLevel:)`, `endlessRunsCountAsLevels` |
| Interstitial after a lost, not revived game | done | `RowhousePlayScreen.finishFail` (`session.revives == 0`) |
| Classic: at game over only | done | `.endlessGameOver` trigger; revived Classic games get none (C-019) |
| Daily: [I] if 60 s passed | done (40 s from progress 15) | uses the same pacing as levels; the prototype does the same |
| Interstitial before result buttons, never on a tap | done | `finishWin` sleeps 1.2 s, then `director.levelEnded`, then the result overlay |
| Banner from level 6, space from level 1 | done | `AdPacer.banner`, `reservesBannerSpace` |
| App-open after 4 h from day 2, never in a game | done (gap) | can land on the Pass screen / Settings (C-032) |
| Pass / Remove Ads owners: no banner / interstitial / app-open | done | `AdContext.isPass/hasRemoveAds` |
| Rewarded always by choice and named | done (gap) | buttons hidden when no video is loaded; before consent no video is ever loaded (C-018) |
| Consent (UMP) after level 3 (`consentAfterLevel`), ATT text | done | `Ads/ConsentManager.swift`, `NSUserTrackingUsageDescription` in `project.yml` |
| Remote config by URL | stand-in | `RemoteConfigURL` empty in `Config.plist`: only the bundled `remote_config.json` is used |

---

## 5. What was changed from the package, and why

**Rules and numbers**
1. Revive ("Make room") can be paid with 100 coins in every mode, once per game, and is offered even when no ad is loaded (package: coins listed in §8 table; flow in SCREENS 20). Header comment M4 in `RowhousePlayScreen.swift`.
2. No interstitial after any revived game, Classic included (M5). Prototype `ui.js` `Ads.due` shows one for revived Classic games. See C-019.
3. Revived-then-lost Classic shows no ad (same rule as 2).
4. Pass holders: gift is 100 (200 with ad) **and** 100 automatic daily coins (prototype pays the pass bonus only through the gift). See C-020.
5. Drag: no tilt; ghost 35 % instead of 62 %; a drop needs half a cell of travel; `no_fit` sound only after more than 24 pt of travel (QA round "press-hold places nothing").
6. "Start again" before the first drop deals the same tray (attempt counted at the first move).
7. Daily Block left unfinished is replaced by the new day's board after midnight; a board won after midnight counts for its own day (R03-10-025).
8. Helper prices and shop coin amounts are hard-coded in `RowhouseRules` / `RHShopScreen` and do not follow remote config `hintCost`, `boosterCost`, `coinPack*`.

**Texts**
9. Settings: **Language row removed** (English only). "Restore" instead of `set.restore` "Restore purchases". Help, Privacy, Terms rows hide when `Config.plist` has no value; Ad choices only where UMP requires it.
10. Classic result: "+N" button with ad and coin icons instead of the words "Double coins".
11. Daily win screen: "House {day} joins Daily Block" (prototype goes back to the Daily page).
12. Texts not in `strings.en.json` (hard-coded): reminder notification title/body (`RowhouseShell.swift:102-103`), reminder question (`RowhouseShellSupport.swift:66`), "No hint right now", "No video right now", all toasts (ad closed early, no ad, not enough coins, purchase / restore results). The gift "come back tomorrow" toast (`gift.tomorrow`) is not used.
13. `Products.storekit` describes the pass as "No ads, 3 hints, 100 coins a day"; the App Store Connect script says "No forced ads…" (C-034).
14. Pass screen: "Save N %" and trial length come from StoreKit; new fine-print line for the yearly plan without trial; new "Prices could not load. Try again later." line.

**Art, fonts, layout**
15. Fonts: Baloo 2 line metrics patched from 1.6 to 1.2 line height (`app/Scripts/tighten-fonts.py`, commit 7bca325). Titan One not shipped (brand book: never in the app).
16. Asset catalog, audio files, `levels.json`, `strings.en.json`, `tokens.json`, `test-vectors.json` are byte-identical to the package. App icon = `05_ART/Assets.xcassets/AppIcon.appiconset/icon-1024.png`.
17. `RowhouseSceneView` (own `SKView` host, `Game/Board/RowhouseSceneView.swift`) replaces SwiftUI `SpriteView`, so a board paused before its first frame never stays grey (commit 5b0b8c4).
18. Banner is Google's adaptive banner (height from SDK), not a fixed 50 pt; helper bar keeps 12 pt (20 pt when the view is ≥ 640 pt tall) above it.
19. Top bar is 70 pt (66 + 4 for the tags on the card).
20. Two art-director rounds (git log):
    - f48e4bd: sheet signs straddle the sheet edge, hero/compact button sizes, HUD sizes, soft drag shadow, onboarding inside the safe area, win-screen street, pass/daily/shop polish.
    - deef35e: drag lift + shadow, party confetti over the sky, win and Classic-over buttons, pass layout, Daily page fits above the tab bar, hero icon 28 pt.
21. Earlier QA round 0661b4b (behaviour): per-mode open games, revive survives resume, drag/undo races, daily retry gives a new deal, hint charged only when shown, ad buttons hidden when no video, pass coins on purchase, once-only result buttons, no app-open ad in game, persisted ad pacing, later-day gift check, rewarded waits after consent, Pass screen fits SE, Reduce Motion.

**Debug-only additions (not game changes)**
22. `PreviewRouter.swift` (`-preview -screen <name> [-level N] [-moves M] [-seed S] [-coins C]`) opens every 06_SCREENS state with planner-played boards; list in `app/Scripts/screens.txt`.
23. Review tooling in ce1bc27: `ReviewTools.swift` (`-uitest`, `-startLevel`, `-autoplay`, `-autoplayBad`, `-perflog`, `-adlog`), accessibility identifiers, `UITests/ReviewTests.swift`, `RowhouseUITests` target + `RowhouseReview` scheme in `project.yml`. (Rule 4 of the brief allows one helper; this is more than one, list it.)

---

## 6. Architecture in one page

```
RowhouseApp (Game/App/RowhouseApp.swift)        @main, builds GameServices, registers fonts, preloads sounds
 └─ RowhouseShell (Game/App/RowhouseShell.swift)  routes: splash → onboarding → tabs ↔ play / restart
     ├─ Tabs: StreetScreen, DailyScreen, ResidentsScreen, RHShopScreen   (Game/Screens/**)
     ├─ Sheets/overlays: Settings, Pass, LevelCard, DailyGift, ResidentCard, toast
     └─ RowhousePlayScreen (Game/App/RowhousePlayScreen.swift)  end-of-game flow, ads, revive, results
          └─ RowhouseBoardView (Game/Board/RowhouseBoardView.swift)  top bar, helper bar, flights, saving hooks
               ├─ RowhouseBoardModel  (Board/RowhouseBoardModel.swift) level load, open-game save, goals, coins per party
               └─ RowhouseSceneView → RowhouseBoardScene (+Tray, +Effects, +Helpers), HouseNode, BoardParticles
                    └─ rules: RowhouseEngine / RowhouseGenerator / RowhousePlanner / RowhouseState / RowhouseLevel
```

| Concern | Owner |
|---|---|
| Rules (place, clear, score, meter, night, deal, undo, revive, stars) | `Game/Rules/RowhouseEngine.swift` (pure, no UI); dealer and Classic/Daily boards `RowhouseGenerator.swift`; hint solver and `fairDaily` `RowhousePlanner.swift`; state `RowhouseState.swift`; level JSON `RowhouseLevel.swift` |
| Board scene, input, animation | `Game/Board/RowhouseBoardScene.swift` (+`+Tray` drag/tray, `+Effects` clears, party, night, lights-out, `+Helpers` hint/crane/sounds), `HouseNode.swift` (one house tile), `BoardMotion.swift` (all timing/feel constants), `BoardParticles.swift`, `BoardAccess.swift` (VoiceOver) |
| Play HUD | `Game/Board/BoardHUD.swift` (top bar, goals, bulbs, helper bar, confetti) |
| Screens | `Game/Screens/{Street,Play,Meta,Onboarding}/*`, shared UI kit `Game/UI/RHStyle.swift` (fonts, buttons, sheets, signs, toggles) |
| Navigation / glue | `RowhouseShell.swift`, `RowhouseShellSupport.swift`, `RowhousePlayBridge.swift` (helper empty ↔ granted between board and play screen) |
| Saving | `GameKitLite/Sources/Core/SaveStore.swift` (`save.json` + backup in Application Support, atomic writes, optional iCloud KVS – off); game blob `Game/App/RowhouseProgress.swift` (open games per mode, attempts, seen twists, parties, lift setting) |
| Coins, helpers, gifts, daily, streak | `GameKitLite/Sources/Core/Economy.swift`, `RowhouseRules` in `RowhouseProgress.swift` |
| Ads | `GameKitLite/Sources/Ads/AdDirector.swift` (when), `Core/AdPacer.swift` + `AdRules.swift` (pure rules), `AdMobAdsManager.swift` (Google SDK), `ConsentManager.swift` (UMP + ATT), `BannerSlot.swift`, `MockAdsManager.swift` (previews) |
| Purchases | `GameKitLite/Sources/Store/Store.swift` (StoreKit 2, entitlements cached in UserDefaults, `Transaction.updates`), `PassScreen.swift`, `RHShopScreen.swift`; `app/Products.storekit` for local testing |
| Config | `Resources/Config.plist` (ad units, URLs, flags) via `AppConfig.swift`; `Resources/remote_config.json` via `RemoteConfig.swift` |
| Audio / haptics | `GameKitLite/Sources/Feel/AudioManager.swift` (reads `sounds.json`), `Haptics.swift` |
| Notifications, review prompt, analytics | `GameKitLite/Sources/App/Notifications.swift`, `Core/ReviewPrompt.swift`, `Core/Analytics.swift` (console only) |
| Tests | `app/GameTests/*` (engine vs package vectors, generator, daily vectors), `app/GameKitLite/Tests/*` (ad pacer, core, RNG) |

---

## 7. Rules check
_(numbers from CI: `xcodebuild test`, `RowhouseEngineTests` / `RowhouseGeneratorTests` against `GameTests/test-vectors.json` (identical to `handoff/04_LEVELS/test-vectors.json`) and `daily-vectors.json`)_

## 8. Levels
_(from CI. Code facts: `app/Resources/levels.json` is byte-identical to the package file, 300 levels, loaded through `LevelStore<RowhouseLevel>`.)_

---

## 9. Ads and purchases

**Ad unit ids** (`app/Resources/Config.plist`, real AdMob ids of this app; app id `ca-app-pub-8093231342012061~2545503636` in `project.yml`):

| Kind | Real unit id | Used in Debug / TestFlight |
|---|---|---|
| Banner | ca-app-pub-8093231342012061/4604690763 | Google test `ca-app-pub-3940256099942544/2435281174` |
| Interstitial | ca-app-pub-8093231342012061/1897627213 | test `…/4411468910` |
| Rewarded | ca-app-pub-8093231342012061/2353931948 | test `…/1712485313` |
| App open | ca-app-pub-8093231342012061/8727768600 | test `…/5575463023` |

Debug builds always use the test units; `ForceTestAds = true` in `Config.plist` makes Release/TestFlight use them too (`GameKitLite/Sources/App/AppConfig.swift:37-52`). `Scripts/check-config.sh` stops an App Store archive with test ads unless `ALLOW_TEST_ADS=YES`. **Must be set to false before App Store release.**

**What works (by code):** interstitial pacing, banner, app-open, rewarded for helper / revive / double coins / daily gift ×2 / free coins / Try once, UMP consent + ATT, Ad choices row. All Google ads are test ads in every build so far.

**Stand-ins:** `MockAdsManager` + `AdPlaceholderView` only in `-preview` mode. No mediation. Remote config is bundled only (no URL). Analytics only print to the console.

**Products** (prefix `lv.rowhouse.app` from `Config.plist ProductPrefix`; ids, prices and trial agree in `Store.swift`, `app/Products.storekit`, `tools/asc/iaps.mjs`, `tools/asc/subscriptions.mjs`, and MONETIZATION.md):

| Product id | Type | Price | Gives |
|---|---|---|---|
| lv.rowhouse.app.pass.yearly | auto-renewable, group 1, level 1 | €19.99 / year, 7-day free trial | no forced ads, 3 hints + 100 coins a day, Northern Lights + Stained Glass |
| lv.rowhouse.app.pass.monthly | auto-renewable, group 1, level 2 | €3.99 / month, no trial | same |
| lv.rowhouse.app.removeads.forever | non-consumable | €7.99 | no banner / interstitial / app-open |
| lv.rowhouse.app.coins.small | consumable | €1.99 | 600 coins (Purse) |
| lv.rowhouse.app.coins.medium | consumable | €4.99 | 1,800 coins (Jar) |
| lv.rowhouse.app.coins.large | consumable | €9.99 | 4,500 coins (Chest) |

Prices are as the designer proposed. Real purchases were NOT TESTED in this draft (StoreKit config only in Debug scheme). App Store Connect state of the products (created / in review / IAP review screenshots) is not checked here.

---

## 10. Placeholders (not final)

| Item | Where | Status |
|---|---|---|
| Google **test ads** in Debug and TestFlight | `Config.plist ForceTestAds = true` | switch off for App Store |
| Ad placeholder panel "Ad plays here / Placeholder in this prototype" | `Game/Screens/Play/AdPlaceholderView.swift`, string `ad.*` | DEBUG preview only |
| "Banner ad here" grey bar | `GameKitLite/Sources/Ads/MockAdsManager.swift:56` | DEBUG/preview only |
| Remote config URL | `Config.plist RemoteConfigURL` = "" | not hosted |
| Analytics | `ConsoleAnalytics` only | no analytics backend |
| iCloud save | `Config.plist UseCloudSave = false`, entitlements commented out in `project.yml` | off |
| Terms link | Apple standard EULA URL | intentional per `07_APP_STORE/terms-TEMPLATE.md` |
| Privacy / support pages | `docs/privacy.html`, `docs/support.html` (GitHub Pages `mortukans.github.io/rowhouse`) | live; content not legally reviewed |
| Support e-mail | personal address in `Config.plist` | owner to confirm |
| `DEVELOPMENT_TEAM` | `project.yml` "" (CI injects) | fine for CI |
| Reminder / toast texts | hard-coded English, not in `strings.en.json` | see §5.12 |
| Language setting | removed | English only |
| SKAdNetwork list | `project.yml`, copied 22 Dec 2026 | re-copy before release (comment says so) |
| Store listing items in package | `07_APP_STORE/listing.md` "OWNER-TO-FILL-PRIVACY-URL", `review-notes.md` contact, privacy template | package docs, not in app |

Searches done: `TODO|FIXME|placeholder|REPLACE|Banner ad here|OWNER-TO-FILL|lorem` over `app/` (Swift, JSON, plist, yml, storekit): only the items above. **Art:** every image name used in code (15 literal names + the dynamic families `h<c><v><0|1|n>`, `_aurora/_stained/_glass`, `bg_play_<1-6>_<day|night>`, `bg_home_<1-6>_night`) exists in `app/Resources/Assets.xcassets`; the catalog is identical to `handoff/05_ART/Assets.xcassets`. **Sound:** all 43 `.m4a` files named in `Resources/sounds.json` (24 events with variants) are present, none missing, none unused, all byte-identical to `handoff/09_AUDIO`. Sound and art unchanged from the package may be left out of `source/`.

---

## 11. Third-party code

| Package | Source | Version rule (`app/project.yml`) | Resolved |
|---|---|---|---|
| Google Mobile Ads SDK | github.com/googleads/swift-package-manager-google-mobile-ads | from 13.11.0 (up to next major) | no `Package.resolved` in the repo; exact version = the one CI resolved (take from build log) |
| Google User Messaging Platform | github.com/googleads/swift-package-manager-google-user-messaging-platform | from 3.1.0 | same |

No other third-party code. Fonts: Baloo 2 (SIL OFL, metrics patched) — see `handoff/05_ART/CREDITS-AND-LICENCES.md`. `GameKitLite` is our own kit (from the package `08_IOS_STARTER`). Build tool: XcodeGen (CI downloads the release zip). `app/Scripts/tighten-fonts.py` uses fontTools (only run once on the dev machine, not shipped).

---

## 12. Our own opinion: the 5 weakest parts, worst first

1. **End-of-game state is fragile.** The win report waits on a SpriteKit action that freezes while paused, and the lost/revive state is never saved. Pausing or leaving at the wrong second loses a win (stars, coins, unlock) or a Classic result (C-001, C-002, C-003). Saving only keeps "running" games, so anything between "game over" and "result shown" is lost.
2. **Daily coins and rewards are inconsistent.** Pass holders get the daily 100 twice, and remote-config economy values are only half used, so the screens can show one number and pay another. Undo can farm party coins, and a double tap on Hint can take 30 coins without asking (C-020, C-028, C-012, C-007).
3. **Rewarded ads depend on consent order.** New players see no rewarded offer until level 3 (or ever, for Daily-only players), because the SDK is not started before consent. The first "watch an ad" moments in the package (gift, helper, revive) are missing for exactly the players who need them (C-018).
4. **Accessibility is partial.** Most sheet text has a fixed size, the three-goal card overflows on SE at large text, the Crane cannot be aimed with VoiceOver, toasts are silent, and "Try once" is under 44 pt (C-008, C-009, C-024, C-029).
5. **Nothing is measured and nothing can be tuned live.** Analytics only go to the console (names differ from GAME-DESIGN §13), the remote config URL is empty, and the package's week-1 metrics (`level_win`, `revive_used`, `tutorial_done`…) cannot be read after launch. Also still on test ads (`ForceTestAds`).
