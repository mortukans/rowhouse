# Bugs seen in the R01 videos (draft B: 05–08)

Source: video/05-fail-and-revive.mp4, 06-modes.mp4, 07-all-menus.mp4, 08-stress.mp4 (Debug build, iPhone 16e simulator, iOS 27.3), logs/run3/uitests.txt, logs/run3/ads-log.txt. Times are video times (m:ss). Timeline: VIDEO-INDEX-B.md.
Every second checked (1 fps), static parts confirmed with ffmpeg freezedetect, key moments at 4–5 fps or every frame.
The white circle is the robot's finger. Entries marked **ROBOT/HARNESS ARTEFACT** are not app bugs.
Bugs already in BUGS-video-A.md (V-A..) or BUGS-code.md (C-..) are not repeated; where these videos show them again, see "Seen again" at the end.

Counts: new app bugs P1 0, P2 1, P3 6; artefacts / not-tested items 5; known bugs proven or seen again 9.

---

## V-B01 | P3 | After the interstitial of a lost game, the old "No room left" sheet flashes back showing "Score 16"
Where: Daily Block (and any mode where End game leads to an interstitial), 390 pt
Steps: 1. Lose a Daily Block (or street level) without reviving. 2. On "No room left" tap End game. 3. Watch the ad close.
Expected: ad closes straight onto "Lights out" (state machine `lost and given up > [interstitial if due] > result`).
Actual: for about 1 s the revive sheet is back; its box now says "Score 16" instead of "So close. Still needed: 20 / 7", and "Make room – Watch an ad" is greyed. Then Lights out cuts in.
How often: 1 of 1 (the only interstitial after a loss in these videos)
Proof: video/06-modes.mp4 at 1:50.5–1:51.4 (ad 1:45.5–1:50.4, Lights out 1:51.5)
Likely cause: same root as V-A01. `RowhousePlayScreen.swift` `.onAppear(perform: begin)` runs again when the full-screen ad is dismissed; `begin()` calls `RowhousePlayStats.reset()` (line 357), which empties `goalsLeft`; `ReviveSheet.neededBox` (Screens/Play/ReviveSheet.swift ~line 84) then falls into the `goalsLeft.isEmpty` branch and shows "Score". `finishFail()` sets `overlay = .result` only after `director.levelEnded` and `askConsentIfDue` return. The re-run of `begin()` also logs a second `levelStarted` (not verified). Fixing V-A01 should fix this too.
Found by: developer (video review)

## V-B02 | P2 | "Back to street" on the Daily Block "Lights out" sheet did not react
Where: Daily Block, Lights out sheet after End game + interstitial, 390 pt
Steps: 1. Lose a Daily Block, End game, watch the interstitial. 2. Wait on Lights out. 3. Tap "Back to street".
Expected: Street at once (as "Back to street" from Pause does: video/08-stress.mp4 0:56.9 → 0:57, under 0.5 s).
Actual: the button shows its pressed state at 4:18.7, then nothing changes for 3.4 s until the test tore the app down at 4:22.3.
How often: once (1 of 1). Could be a stuck screen (then P1); the test ended 3.4 s after the tap, so a very slow change cannot be ruled out. Re-test by hand: lose Daily, End game, ad, Back to street, and also Try again.
Proof: video/06-modes.mp4 at 4:18.7–4:22.1 (5 fps checked); test log `t=256.1 tap 'Back to street'`, `t=259.2 end`
Likely cause: UNKNOWN. `LostSheet` → `leaveOnce(goHome)` (RowhousePlayScreen.swift line 266/271) returns silently if `isLeaving` or `isBusy` is true; worth checking whether the second `begin()` run after the ad (see V-B01) or the two "Close Advertisement" taps (t=105.4 and 108.3) leave `isBusy`/`isLeaving` set. "Try again" on Lights out in a street level worked (video/05-fail-and-revive.mp4 at 4:05, no ad before it).
Found by: developer (video review)

## V-B03 | P3 | Street "Daily Block" button skips the Daily screen and opens the board straight away
Where: Street (home), Daily Block button
Steps: 1. On the Street tap "Daily Block – New board today".
Expected: SCREENS.md 24_daily: the Daily screen (house with one window per day, today framed, "Play today") opens from "Tab Daily, button on the Street".
Actual: the board opens at once; the month house is only reachable through the Daily tab (video/07-all-menus.mp4 at 2:59).
How often: always (1 of 1)
Proof: video/06-modes.mp4 at 0:12.7 → 0:13
Likely cause: `App/RowhouseShell.swift` line 396 `onDaily: { play(.daily) }`. May be a deliberate shortcut; then note it in HANDOFF.
Found by: developer (video review)

## V-B05 | P3 | "Help and contact" does nothing when no mail app is set up
Where: Settings
Steps: 1. Settings. 2. Tap "Help and contact" on a device without Mail (here the simulator).
Expected: a mail sheet, or a fallback (show the address / copy it / open a web form).
Actual: button press animation, then nothing: no sheet, no alert, no toast.
How often: 1 of 1 (simulator)
Proof: video/07-all-menus.mp4 at 0:49.6–0:54
Likely cause: `App/RowhouseShell.swift` ~line 750 builds a `mailto:` URL and opens it; `openURL` fails silently when no mail handler exists. On a real iPhone with Mail it probably works (NOT TESTED). Players who deleted Mail get no way to reach support.
Found by: developer (video review)

## V-B06 | P3 | One frame of empty purple screen when switching from Shop to Street
Where: tab bar, Shop → Street (double tap)
Steps: 1. Open Shop. 2. Tap Street (here twice quickly).
Expected: cross-fade from Shop to Street.
Actual: one full frame (≈33 ms) of plain purple background, then the Street fades in. Barely visible; seen once.
How often: 1 of 2 tab changes in 08 (Street → Shop was clean)
Proof: video/08-stress.mp4 at 0:15.47 (every frame checked 0:14.4–0:15.8)
Likely cause: tab content swap in `RowhouseShell.tabScreen` without a shared background during the transition. UNKNOWN. Might be the double tap re-selecting the tab.
Found by: developer (video review)

## V-B07 | P3 | A kill while playing loses the level in progress (open game only saved when the app leaves the front)
Where: any street level, app killed while in the foreground (crash, debugger, `terminate`)
Steps: 1. Play level 13 to "cats 2". 2. Kill the app while it is in front. 3. Reopen, tap Level 13.
Expected: GAME-DESIGN §"state machine": "Leaving the app in the middle of a game saves the state JSON; it is restored on the next start."
Actual: coins (85), houses built (12) and the next level are kept, but level 13 starts again from a fresh board (cats 5, ★★★ 23); the earlier 14 s of play are lost.
How often: 1 of 1
Proof: video/08-stress.mp4 at 1:40 (level 13, cats 2, ★★★ 18) → 1:41 kill → 1:54 fresh level 13. Counter-example: leaving through Pause → Back to street restores the board exactly (08 at 0:55 → 1:02).
Likely cause: `Board/RowhouseBoardView.swift` lines 59–70 save the open game only on disappear, pause, `willResignActive` and `didEnterBackground`; nothing is saved after a drop. XCUITest `terminate()` kills without those notifications, so this run does **not** prove that a real swipe-up force quit loses the game (that path goes through background first: NOT TESTED). It does show that a crash or a jetsam kill in the foreground loses the level. Raise to P2 if a real force quit from the app switcher also loses it.
Found by: developer (video review)

## V-B08 | P3 | The level-60 "No room left" offer says "No video right now" with no way to get one later
Where: revive offer, level 60, a save where the consent questions were never asked
Steps: 1. Start at level 60 without having passed level 3 on this install (here: `-startLevel` seed). 2. Lose.
Expected: "Make room (ad)" next to 100 coins (SCREENS.md 20_revive_offer).
Actual: only "100" and "End game", plus "No video right now". After the consent prompt is answered (05 at 1:00) the ad button is there (05 at 4:13). No banner on the board either until then (05 0:19–1:04).
How often: 1 of 1
Proof: video/05-fail-and-revive.mp4 at 0:27 (no ad button) and 4:13 (ad button after consent)
Likely cause: Ads SDK starts only after the consent flow (`consentAfterLevel` 3), and the consent flow only runs at a level end. Mostly a **harness artefact** (real players pass level 3 first) but it is the same mechanism as C-018 (rewarded hidden before level 3) and would hit anyone whose consent flow failed or was skipped. Kept as P3 so it is not forgotten.
Found by: developer (video review)

---

## Artefacts and gaps (not app bugs)

## V-B09 | — | HARNESS ARTEFACT: "revive with an ad" never happened in 05
The test tapped "Make room, 100 coins" (05 at 0:30.5) – the accessibility label of the **coin** button – and then logged "rewarded ad: waiting 30 s before closing" although no ad existed (no rewarded ad was loaded, see V-B08). The second fail (4:13) offers "Make room – Watch an ad" but the test ended there. **Revive by rewarded ad: NOT TESTED.** The required flow "fail → revive with ad → fail → try again" was therefore recorded as "fail → revive with coins → fail → Lights out (no ad, correct because revived) → try again → fail".
Fix for the next run: tap the label "Make room, Watch an ad" only, and play levels 1–3 (or answer consent) before level 60.

## V-B10 | — | HARNESS ARTEFACT: Classic was never played in 06
After the Daily loss the test waited for the Street (`backToStreet()` tapped the Pause button hidden under the modal sheet), then tapped End game and spent 147 s on Lights out believing it was in Classic ("Classic: no game over within 150 s"). **Classic start, play, "Make room" in Classic, Classic game over and the Classic result screen: NOT TESTED. A won Daily Block and the window lighting up: NOT TESTED.**

## V-B11 | — | HARNESS ARTEFACT: purchase sign-ins and the pass "trial" tap in 07
The run had no StoreKit configuration active, so every price button opens the real "Sign in to Apple Account" alert, which the test cancels (07 at 0:34, 1:35, 2:13, 2:18, 2:23). At 1:34.4 the test meant to tap "Free coins" behind the pass paywall; its coordinate tap hit **"Start 7 days free"** on the pass (log: `Tap Target Application … -> (195.0, 667.7)`), at 1:30 the "$6.99" tap hit the pass text. The pass correctly blocks the shop under it. "Free coins" rewarded, Remove Ads, Window lights, "Try once", daily gift buttons: NOT TESTED. "In use / 500 / 800 / Try once" are below the tab bar and were not scrolled to (S-A05).

## V-B12 | — | HARNESS ARTEFACT: robot and test timing
- Win screens show "Coins 0" / unlit stars because Next is tapped during the count-up (08 at 1:25, 2:23; see V-A05). Coins are booked correctly: 50 → 85 after level 12 (20 + 3 × 5).
- 05 and 06 lose in under 10 s because of `-autoplayBad` (on purpose).
- 08 "home button, then back" happened while the interstitial was open (1:14), not during play; background/foreground **during play: NOT TESTED**.
- 08 "force quit" is a foreground kill, not a swipe-up from the app switcher (see V-B07).

## V-B13 | — | NOT VERIFIED: no interstitial after the level-13 win in 08
Level 13 was won at 2:22, 69 s after the previous interstitial started (1:13) but 57 s after it closed (1:24.6), with a cold relaunch in between. 08 ran without `-adlog`, so whether "no ad" was the correct cooldown decision cannot be checked from the video. ads-log.txt (run3) only has the 05 launch lines.

---

## Seen again / proven by these videos (no new entry)
- **C-007 proven (stock variant):** one double tap on Hint spends both stocked hints (badge 2 → 1 → "+"), video/08-stress.mp4 at 0:43.3–0:43.7. No hint ghost visible. With 1 hint the second tap would cost 30 coins (C-007).
- **C-017 proven:** Restore with a *cancelled* Apple sign-in shows "No earlier purchase was found. Coins stay on the phone they were bought on.", video/07-all-menus.mp4 at 0:36.6–0:37.
- **C-018 related:** rewarded "Make room" hidden ("No video right now") until the consent flow has run, video/05-fail-and-revive.mp4 at 0:27 (see V-B08).
- **V-A01:** "Houses placed 0" after an ad, video/08-stress.mp4 at 1:25 (level 12); without an ad the real number (9, at 2:23).
- **V-A03 (fail path):** the iOS tracking prompt comes at the end of a *lost* level too, over the dimmed board, before Lights out, video/05-fail-and-revive.mp4 at 0:44.5–1:00 (`finishFail()` → `askConsentIfDue` before `overlay = .result`).
- **V-A07:** finished board flashes after the ad closes, video/08-stress.mp4 at 1:24.
- **V-A11:** "Night falls" sign over the board during play, video/08-stress.mp4 at 1:08–1:10.
- **V-A14:** interstitial test creative drawn small on black, video/06-modes.mp4 at 1:45.5–1:50.4 and video/08-stress.mp4 at 1:13–1:24.
- **S-A07 / S-B05:** no Language and no Ad choices in Settings, video/07-all-menus.mp4 at 0:15. **S-B04:** prices $17.99 / $3.99 / $6.99 / $1.99 / $3.99 / $8.99, video/07 at 1:08 and 1:18.

---

## Checked and OK
- Revive offer once per game: second fail after a revive goes straight to the result (05 at 0:42.8). After "Try again" a new game gets a new offer (05 at 4:13).
- Make room clears a 4 × 4 patch and the cleared houses count for the goal (21 → 14, 05 at 0:31), as GAME-DESIGN says. 100 coins taken once (150 → 50, seen in 06/07/08 coin pill); "100" greyed when coins < 100 (05 at 4:13, 06 at 0:29).
- No interstitial after a revived loss (05 at 1:02 – MONETIZATION "none if the game was revived"). Interstitial after a not-revived Daily loss, before the result (06 at 1:45.5).
- Lights out matches 21_lost (mayor asleep, Try again, Back to street); Try again deals a new set on the same board (05 at 4:05).
- No ad when leaving Pause (08 at 0:57); no app-open ad on any cold launch (4 launches + relaunch in 08) or on return from the Home Screen (08 at 1:19).
- Double taps: Shop / Street tabs, Level button, Pause, Resume, Undo, Next (twice) – each acts once (08). Random taps during play do nothing (08 at 0:24–0:34).
- Leaving mid-level via Pause and coming back restores board, tray, goals and stars (08 at 0:55 → 1:02).
- Kill and relaunch keeps coins, houses built and the next level (08 at 1:50).
- Every Settings toggle responds and returns; How to play replays onboarding and Skip returns to the Street; pass paywall X, daily gift X, resident card Close, locked resident toast, Daily tab month house (today 23 framed, not lit after a lost Daily – correct).
- No crash in any of the four videos.
- Sound NOT TESTED (no audio in simulator recordings). Privacy page content NOT verified (Safari still blank after 3 s, 07 at 0:38–0:40).
