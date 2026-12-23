# Bugs seen in the R01 videos (draft A)

Source: video/01-first-start.mp4, 02-ads-levels-4-to-8.mp4, 03-new-rules.mp4, 04-hard-level.mp4 (Debug build, iPhone 16e simulator, iOS 27.3), logs/run2/uitests.txt, logs/run2/ads-log.txt. Times are video times (m:ss). Every video was checked second by second; wins and ads also at 3–5 fps.
The white circle in the videos is the `-autoplay` robot's finger. Entries marked **ROBOT/HARNESS ARTEFACT** are not app bugs; they are listed so the reviewer does not report them again.

Counts: app bugs P1 0, P2 2, P3 7; artefacts 4.

---

## V-A01 | P2 | Win screen shows "Houses placed 0" whenever an interstitial was shown before it
Where: win screen after any level that showed an interstitial; 390 pt (iPhone 16e)
Steps: 1. Play journey from level 5 with ads on (no pass). 2. Win a level when an interstitial is due (level 5, 7, 8, 240). 3. Close the ad.
Expected: "Houses placed" = houses dropped in that level (SCREENS.md win screen, RowhouseBoardModel.fillStats).
Actual: "Houses placed 0" every time an ad came first. Levels without an ad show the real number (level 1: 5, level 2: 5, level 4: 3, level 6 in 02: 10).
How often: always (5 of 5 wins with an ad, 0 of 6 wins without one)
Proof: video/02-ads-levels-4-to-8.mp4 at 0:46 (level 5), 1:55 (level 7), 4:52 (level 8); video/03-new-rules.mp4 at 1:45 (level 6); video/04-hard-level.mp4 at 1:18 (level 240). Counter-example without ad: video/02-ads-levels-4-to-8.mp4 at 1:17 (level 6, 10 houses).
Likely cause: `RowhousePlayScreen.swift` — `.onAppear(perform: begin)` (line 117) runs again when the full-screen ad is dismissed; `begin()` calls `RowhousePlayStats.reset()` (line 357) while `finishWin()` is still awaiting `director.levelEnded`, so line 550 then reads 0. The same re-run would also log a second `levelStarted` analytics event and re-run `scheduleTwistIfDue()` (not verified, UNKNOWN).
Found by: developer (video review)

## V-A02 | P3 | HUD drops a star on the exact par drop, but the win screen still gives 3 stars
Where: play screen HUD star meter, any journey level won on exactly `par[0]` (or `par[1]`) houses
Steps: 1. Play a level until the HUD shows "★★★ 1". 2. Win with the next drop.
Expected: HUD and win screen agree (prototype ui.js hudUpdate: the number is the houses left for this star, so with 1 left the next drop still keeps 3 stars).
Actual: at the winning drop the HUD switches to "★★☆ 12" (level 6) / "★★☆ 3" (levels 8, 16), then the win screen shows 3 stars.
How often: always when the win drop equals par (4 times in the videos)
Proof: video/03-new-rules.mp4 at 1:33→1:34 (HUD ★★☆ 12) and 1:45 (3 stars on win screen); video/02-ads-levels-4-to-8.mp4 at 1:12→1:13 and 4:42→4:43; video/03-new-rules.mp4 at 2:20.
Likely cause: `Game/Board/RowhouseBoardModel.swift` lines 307–309 use `placed < par[0]` / `placed < par[1]`, while `RowhouseEngine.stars` (Rules/RowhouseEngine.swift line 659) uses `<=`. Off by one.
Found by: developer (video review)

## V-A03 | P2 | Apple tracking prompt pops up between the level-3 win and its win screen
Where: end of level 3 on a fresh install (first launch with consent not yet asked)
Steps: 1. Fresh install. 2. Finish onboarding, win levels 1, 2, 3. 3. Watch what follows the last drop of level 3.
Expected: the questions come "after level 3, just before ads can start" (ConsentManager comment, `consentAfterLevel` 3) without breaking the win moment; the design's state machine is `won > [interstitial if due] > win screen` with nothing else in between.
Actual: 1.2 s after the level-3 goal is reached the system alert "Allow 'Rowhouse' to track your activity across other companies' apps and websites?" is requested; the win screen (stars, coins, Next) only comes after the player answers. In this recording the test ended in the same second, so the alert is seen on the Home Screen, not over the board — the exact look over the board is NOT TESTED.
How often: once per install (1 of 1)
Proof: video/01-first-start.mp4 at 1:22 (level 3 won) → 1:24 (tracking alert). Log: ads-log.txt level 3 interstitial skipped at t=77.3, the alert follows.
Likely cause: `RowhousePlayScreen.finishWin()` line 547 `await services.askConsentIfDue(...)` runs before `overlay = .result(info)`. Asking on the Street (or after the win screen's Next) would keep the win screen first. Note also: in the EEA the Google UMP form would appear at the same moment (NOT TESTED, simulator region not EEA).
Found by: developer (video review)

## V-A07 | P3 | The finished board flashes back for about half a second after an interstitial closes
Where: win flow with an interstitial (levels 5, 7, 8, 6, 240)
Steps: 1. Win a level where an ad is due. 2. Close the ad.
Expected: ad closes straight onto the win screen (or a smooth fade).
Actual: the old play board (all goal checks, banner back at the bottom) is shown for 0.4–0.6 s, then the win screen cuts in.
How often: always (5 of 5)
Proof: video/02-ads-levels-4-to-8.mp4 at 0:45.0–0:45.4; video/04-hard-level.mp4 at 1:16.7–1:17.0.
Likely cause: `RowhousePlayScreen.finishWin()` sets `overlay = .result` only after `director.levelEnded` returns, i.e. after the ad's dismiss animation. UNKNOWN beyond that.
Found by: developer (video review)

## V-A08 | P3 | The first allowed interstitial (after level 4) is lost because no ad is loaded yet
Where: level 4 win, first session after the consent flow
Steps: 1. Answer the tracking prompt (consent flow starts the SDK). 2. Win level 4 within ~15 s.
Expected: MONETIZATION.md: first forced ad possible after level 4 (`firstAdLevel` 4).
Actual: ads-log: level 4 `result=skipped reason=noAdLoaded (rules allowed, no interstitial was ready)`; the first ad comes after level 5. Good for the player, but the money plan's first slot never fires for players who answer the prompt and win level 4 quickly.
How often: 1 of 1
Proof: video/02-ads-levels-4-to-8.mp4 at 0:23–0:25 (level 4 win, no ad), ads-log.txt line for level 4 at t=19.5.
Likely cause: SDK starts only when the consent flow ends (ConsentManager → AdsManager.start); 14 s later no interstitial was ready. Could be preloaded earlier or accepted as is. Not a P1: no wrong ad moment.
Found by: developer (log + video)

## V-A09 | P3 | Street plot number under Mayor Mittens is hidden
Where: Street (home), plot markers under the houses
Steps: 1. Open the Street at any progress.
Expected: every plot number readable (SCREENS.md 05_home).
Actual: the marker of the next plot to build sits behind the Mayor sprite: "2" missing on 0 houses, "5" on 3 houses, "32" on 30 houses.
How often: always
Proof: video/01-first-start.mp4 at 0:28; video/02-ads-levels-4-to-8.mp4 at 0:10; video/03-new-rules.mp4 at 2:27.
Likely cause: Street scene places the Mayor over the next plot marker (RowhouseShell / street view z-order). UNKNOWN exact file.
Found by: developer (video review)

## V-A10 | P3 | End of onboarding: "Open my town" fades in under the Skip button
Where: onboarding step 3, after the Street Party
Steps: 1. Fresh install. 2. Play onboarding to the end.
Expected: Skip leaves before "Open my town" appears.
Actual: for about a second the faded "Open my town" button and the Skip button are both on screen, overlapping in the bottom-right.
How often: 1 of 1
Proof: video/01-first-start.mp4 at 0:26.
Likely cause: onboarding view cross-fade (Screens/Onboarding). UNKNOWN.
Found by: developer (video review)

## V-A11 | P3 | "Night falls" / "Street Party" signs cover the board while play goes on; score words print over them
Where: play screen, night round start and Street Party
Steps: 1. Fill the evening meter (or light a one-colour line). 2. Keep dragging while the sign is up.
Expected: GAME-DESIGN §9: night crossfade 1100 ms, Street Party sign 2100–2400 ms; input never blocked. The sign should not hide the cells being played or collide with "Combo" words.
Actual: the "Night falls – Double points this round" sign sits over rows 4–5 for about 2–3 s while the robot keeps dropping pieces under it; "Combo x12 +1,605" and "+804" are drawn on top of/under the sign and are hard to read.
How often: always when a line is lit during the sign (seen 4 times)
Proof: video/02-ads-levels-4-to-8.mp4 at 3:07–3:09; video/04-hard-level.mp4 at 1:05–1:07 and 0:56–0:57 (Street Party).
Likely cause: BoardHUD / RowhouseBoardScene+Effects: sign and floating score use the same centre area. UNKNOWN.
Found by: developer (video review)

## V-A14 | P3 | Interstitial test creative drawn small, moving, on a black screen
Where: interstitial after level 7 and level 31
Steps: 1. Win a level that shows an interstitial (second ad of the session).
Expected: the ad fills the screen as in 0:40 of video 02.
Actual: after the slide-in the creative stays in a white box in the top or middle half, black elsewhere, and jumps position (1:49 bottom, 1:50 top, 1:54 middle).
How often: 2 of 5 ads
Proof: video/02-ads-levels-4-to-8.mp4 at 1:49–1:54 and 4:45–4:50; video/03-new-rules.mp4 at 2:50–2:51.
Likely cause: probably Google's test creative / simulator rendering, not app code. Check once on a real iPhone. UNKNOWN.
Found by: developer (video review)

---

## Artefacts (not app bugs)

## V-A04 | — | ROBOT/HARNESS ARTEFACT: no rule card on levels 2 (cats) and 6 (lanterns) in video 03
Where: video 03, relaunch with `-startLevel 2` and `-startLevel 6`
What the video shows: the level board comes straight up, no "Something new" card at all, not even for one frame (03 at 0:13 and 1:08); the test log's "level 2: no rule card" / "level 6: no rule card" is true for this recording.
Why: the three test runs share one simulator. `ReviewTools.seed(startLevel:)` changes only levels, stars and onboarding, and keeps "the rest of the save" — including `RowhouseProgress.seenTwists`, which already holds "cat" (seen in run 01) and "lantern" (seen in run 02). `RowhousePlayScreen` line 472 shows a card only for an unseen key. The coin total (430 → 535) proves the save carried over.
The cards themselves work: video/01-first-start.mp4 at 0:49–0:50 (cats card on level 2), video/02-ads-levels-4-to-8.mp4 at 0:48–0:49 (lantern card on level 6).
Fix for the next capture run (harness, not game): clear `seenTwists` in the seed, or erase the simulator before test 03.

## V-A05 | — | ROBOT ARTEFACT: Next tapped while the win screen is still counting
Win screens show "Coins 0" or unlit stars because the test taps Next 1–2 s after the screen appears (02 at 0:26, 1:17, 4:52; 01 at 0:48). In 03 at 0:29–0:55 where nobody taps, stars fill and coins count to 35 correctly. Coins are booked before the screen (`economy.recordJourneyWin`), so nothing is lost.

## V-A06 | — | SIMULATOR/HARNESS ARTEFACT: tracking prompt left on the Home Screen and over the next launch
The prompt requested at the end of run 01 stays on the Home Screen after the app was terminated and covers the next launch (02 at 0:00–0:09) until the test taps "Ask App Not to Track". The real bug behind it is V-A03.

## V-A12 | — | HARNESS ARTEFACT: tests cut the recording before the result
- 01: the log says 3 wins at t=66.1, but its third "Next" tap was before level 3 was played; level 3 was really won at 1:22 and the app was killed before its win screen.
- 03: the app is relaunched right after level 16's win (2:20, no ad/win screen), in the middle of level 31's interstitial (2:52), and in the middle of levels 51, 101, 151, 201 (not finished).
- 02: level 8 takes 2:47 (1:57–4:44) because the robot leaves the last cat on the bottom row; not a level problem.
- Dragged pieces are drawn over the board frame and over houses while in flight (e.g. 02 at 1:00, 03 at 2:15); that is the robot's drag path, no glitch on release was seen.

---

## Checked and OK
- Ad timing vs MONETIZATION.md: no forced ad before level 4 (levels 1–3, 01); interstitial always after the board celebration and before the win screen, never on the Next tap; never during play; cooldown kept (level 6 skipped at 30 s, level 7 shown at 63 s, level 8 at 169 s; in 03 level 31 at 73 s); banner only from level 6 (02 at 0:47), space reserved from level 1 so the layout does not jump; banner hidden on the win screen. Close X appears after about 5 s (Google test ad).
- No app-open ad on any cold launch (6 launches).
- No crash, freeze, stuck screen, fail or revive in the four videos. Fail, revive, modes, menus and stress were NOT TESTED in these recordings (videos 05–08 missing from this run).
- Sound NOT TESTED (simulator recording has no audio).
