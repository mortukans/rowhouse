# R02 notes, part D: tests for the saving rules, UI tests, R01-07 start-up

Branch `r02`. Nothing here was compiled or run: this machine has no Swift compiler. Every point below is **NOT TESTED** until the Mac mini (or CI) runs the unit tests and the RowhouseReview scheme.

## 1. Unit tests for the new saving rules (FIXES step 6)

New file `app/GameTests/RowhouseSavingRulesTests.swift`, 10 tests. `app/project.yml`: the test target now also compiles `Game/App/RowhouseProgress.swift` (it needs only Foundation and `Game/Rules`). If anyone adds app code to RowhouseProgress.swift, the test target stops compiling. Then take that line out of project.yml again.

**What is real in the tests:** RowhouseProgress and its open games (Codable), SaveStore (the 0.5 s write, `flush`, a new SaveStore reading the file the way a new launch does), Economy (the booking), and the engine. The lost and won boards are real engine games: careless play until "No room left", the level 1 win from the test vectors, and the real `RowhouseEngine.revive`.

**What is not real:** RowhouseBoardModel and RowhousePlayScreen need SpriteKit, SwiftUI and the app, so they are not in this target. The tests repeat their steps with the same calls in the same order (`ended` → `openGames[mode]`, `finishFail` → clear, `recordEndlessRun`, `classicCoins`, `flush`, `finishWin` → `recordJourneyWin` / `recordDailyWin` + `flush`). `restorable()` in the test is a **copy** of the guard in `RowhouseBoardModel.savedState()`. If that guard changes, the test does not notice. The timing parts (`reportsEndAtOnce`, Pause during the win animation, a kill 0.5 s after the drop) need the device steps in RETEST.md.

| Test | Point | What it shows |
|---|---|---|
| testLostClassicBoardComesBackWithItsOfferAfterAKill | B-002 | Lost Classic board written by the normal 0.5 s timer (no flush). A new launch gets the same board with `over 1, revived 0`, so the offer is due. Make room works on it. Nothing is booked yet. |
| testEndingTheRestoredClassicGameBooksItOnce | B-002 | End game on the restored offer: run count +1, best score, `classicCoins` paid once. The board is gone, so a later launch cannot book it again. |
| testLostStreetBoardKeepsItsOfferAndLeavesOtherModesAlone | B-010 | Lost street level, left at the offer: it comes back for its own level only, and its one revive works. A Daily left open earlier is untouched. |
| testARevivedAndLostAgainBoardDoesNotComeBack | B-010 | After the revive is used, there is no second offer. A won board is never restored. (Copied guard.) |
| testLostDailyBoardComesBackOnItsDayOnly | B-010 / B-063 | A lost Daily comes back on its own day, not the next day. |
| testLostBoardKeepsScoreAndCountsThroughTheSaveFile | B-002 | score, pieces, lines, parties, over and revived survive the progress coding. |
| testStreetWinIsOnDiskAtOnce | B-001 | Right after `recordJourneyWin` + `flush`, a "killed" launch has the stars, the highest level and the coins. Before the flush the file does not have them yet, which is why finishWin flushes first. |
| testDailyWinIsBookedForItsBoardDayAtOnce | B-001 | A Daily won after midnight is booked for its board's day, with coins, at once. |
| testReplayWinKeepsTheBestStars | B-001 | A replay never lowers the stars or pays twice. |

**Finding (not fixed, Board/* is not my file):** `RowhouseBoardModel.ended` does not call `save.flush()`. It relies on SaveStore's 0.5 s timer. The offer comes after the ~2 s lights-out, so a kill **at the offer** is safe (that is what the first test shows). A kill **within 0.5 s of the losing drop** brings back the board from one move earlier, because `moved()` → `saveOpenGame` is debounced the same way. Suggestion for the Board owner: in `ended`, after `progress = copy`, add `services?.save.flush()`. That would also cover a kill during the first half second of the win animation for the open-game entry. (`finishWin` already flushes the booking.)

## 2. UI tests (`app/UITests/ReviewTests.swift`)

- **test01FirstStart:** after the third Next (level 3 result), it waits up to 40 s and answers the consent form and the tracking question. It logs `B-005: first consent/tracking question after Next #N (expected 3): ok/WRONG`. A form seen during levels 1–3 shows up as N < 3. If level 3 is lost, the question comes on Try again, and the line shows N = 2.
- **test05FailAndRevive:** after the level 59 win, 40 s (was 12) with the reject labels, so the consent that now comes on Next is answered before the relaunch. It logs a `B-005:` line.
- **test06Modes:** "Daily Block" must open the Daily tab: it waits for "Play today" / "Play it again" and logs `B-027: Daily tab opened: ok`, or WRONG. Then it taps play.
- **test10ResultButtons (new, B-003):** `-startLevel 30 -autoplayBad -adlog`. Each try: Street → Daily Block → Play today, lose, End game, close the ad if one comes, Back to street. It logs `[UITEST] B-003 try N: ok (0.xx s)`, `SLOW (...)` (street over 1 s), or `STUCK (...)` with the buttons on screen. A try where the consent/tracking question comes first is logged as `question first (not counted)`. It stops after 10 counted tries (13 at most), then writes `B-003 summary`. The time starts just before the tap and includes XCTest's own wait after a tap. Treat a SLOW as "look at the video", not as proof of a hang. "Street" means the big `Level N` button is visible. If Back to street lands on the Daily tab instead, the try shows as STUCK with the button list.
- `Scripts/review-capture.sh`: test10 added (video `10-result-buttons-b003.mp4`). The `B-003 / B-005 / B-027` lines are collected in `logs/r02-checks.txt`.
- The play screen agent already logs `[RESULT] tap=… isBusy= isLeaving= route=` (B-003 step 2) in RowhousePlayScreen, so ReviewTools adds nothing for that.

## 3. R01-07 start-up

What runs at start and when:

| Step | Before | Now |
|---|---|---|
| `GameServices.init` | App struct, before the first frame. Light: config plist, save file read, no ad SDK, no UMP call, no audio decode | unchanged |
| Fonts (`FontRegistry`, all .ttf registered + parsed) | lazily on the first `RH.font`, on the main thread inside the first frame | started in a background task in `RowhouseApp.makeServices`. The lazy static is thread-safe, so the first `RH.font` waits for it at worst. No change in behaviour |
| `GameServices.start()`: sounds (all AVAudioPlayers + the whole music loop decoded to PCM, 1.4 MB m4a), notifications, StoreKit, remote config, consent refresh, ad SDK start for returning players | in the shell's `.task`, so it could run before the first frame was committed | same steps, same order, after `FirstFrames.wait()` (2 display frames, at most 0.5 s). **Ads and consent never start before the first screen is drawn** |
| `levels.json` (96 KB, 300 levels) | first `RowhouseLevelBook.level()` call, on the main thread during the first Street/level frame | `RowhouseApp.warmUp()` reads it once after the first frames, while the splash (≈1.35 s) runs. Same book, same data |
| Big images | none decoded before the first frame by code (splash uses `logo` and `mittens_wave` from the catalog). The largest sprite, `pass_hero@3x` (0.7 MB), is only used on the pass screen | unchanged |

DEBUG with `-perflog`: new lines `[PERF] mark=services_ready|first_frames|levels_ready ms=…`, next to the existing `launch_to_first_frame_ms`.

Files: `GameKitLite/Sources/App/GameServices.swift` (`start()` waits for the first frames; new `FirstFrames` helper), `Game/App/RowhouseApp.swift`, `Game/App/ReviewTools.swift` (`mark`).

Not done, and worth measuring first:
- `AudioManager.prepare` still runs on the main thread (now during the splash, not before the first frame). Decoding the music loop on a background queue would be the next real gain. It lives in the kit (`Feel`), outside my files.
- The splash itself lasts about 1.35 s by design (RHSplashScreen). Of the 3.0–3.8 s to the first board, about 1.35 s is this animation.
- R01-07's target (<2 s cold start on a real iPhone) is **NOT TESTED**. It needs a device measurement (`-perflog`, or Instruments App Launch) before and after.
