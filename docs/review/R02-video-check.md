# Rowhouse R02: video check

Build: branch r02, commit 61a0511. Debug build on an iPhone 16e simulator (390 × 844, iOS 27.3), recorded on the owner's Mac mini. XCUITest made the menu taps; the DEBUG robot played the board (the white circle is its finger).
Inputs: `review-R02/video/01..10`, `review-R02/logs/videos-run/*`, `review-R02/logs/console-errors-videos.txt`.
Times are video m:ss (frame-checked at 5–10 fps where it matters). Log times are 2026-12-23 PST.

**Counts (73 rows in ISSUES.csv):** 18 PASS · 5 FAIL · 2 "no change needed" (seen as described) · 48 NOT TESTED.
**New bugs:** 1 × P1 (same cause as B-003), 2 × P3, plus 4 recording or test-script problems (T-R02-x) that are not app bugs.

## Results

| ID | Result | Proof | Note |
|---|---|---|---|
| B-001 | NOT TESTED | — | No pause, home or kill during a win animation in any video. |
| B-002 | NOT TESTED | — | No kill at "No room left" or during lights-out. |
| R01-01 | NOT TESTED | — | Needs a debug build with a short app-open time. |
| R01-02 | NOT TESTED | — | Needs a 120 s ad lifetime. |
| R01-03 | PASS | 01 0:11 "Lights on +84"; 01 1:30 "Double +164"; 04 1:00 "+2,804" | Solid white letters with a dark rim behind them. Easy to read. |
| R01-04 | PASS | 01 1:35.2 Combo x2; 02 2:35.4 x5; 04 1:10.7 x9; 04 1:14.4 x10 | Text stays inside the red sign. x10 is tight but inside. x12 not seen. |
| R01-05 | PASS | 08 0:56 Pause (no banner) → 0:57 Resume (banner back); 08 1:02 | Checked on level 12, not level 8. Win screens also have no banner (02 1:53.6). |
| R01-06 | PASS (sim) | 02 0:07, 06 0:06, 07 0:06 | The Rowhouse logo shows on the launch screen at once; no empty purple screen. Not tested after a phone restart. |
| R01-07 | NOT TESTED | — | Needs a real iPhone. |
| R01-08 | NOT TESTED | — | Needs flight mode. |
| R01-09 | NOT TESTED | — | Needs flight mode. |
| R01-10 | NOT TESTED | — | Needs a Release build (owner). |
| **B-003** | **FAIL (P1)** | 10 0:19.3–0:35.8 and in all 10 tries (table under video 10); `app-lines` 12:50:48.221 `tap=lightsOut.backToStreet` → 12:50:48.226 `shell action=goHome` | 10 of 10 times: after the tap, both buttons grey out and the **Lights out sheet stays on screen** (freezedetect: no screen change for about 16 s). The screen changes only when the test taps the hidden "Street" tab. The shell does switch route (the accessibility tree lists the Daily tab and "Play today"), but the play screen with the sheet stays on top of it. The player sees no way out. |
| B-004 | PASS | 02 0:32 "Houses placed 3" (level 4, after an ad); 02 1:53.6 "11" (level 7); 02 4:56 "65" (level 8); 03 1:18 "10"; 04 1:23.4 "19"; 08 1:30 "16" | Real numbers after every ad. `level_started level=5` is logged once (12:00:24 and 12:30:19). See N-03 for a double log on a double tap. |
| B-005 | PASS (win path) | 01 1:21–1:23 win screen, Next → 1:24–1:25 tracking question over the dimmed win card → 1:26 level 4; logs `win.next` 11:57:55.349, `consent_finished` 11:57:58.738 | Fail path NOT TESTED. |
| B-006 | PASS (partly) | 01 0:45 level 1 win, 01 1:21 level 3 win: "Double coins" button shown before the consent question | The ad button is there before consent but was not tapped. Hints were not used up. The Daily-only consent count was not tested. |
| B-007 | PASS | 08 0:49.2 Hint badge 2 → 1 after a double tap; `hint_used` logged once (12:26:33) | Undo double tap is also fine: one `booster_used undo`, toast "Nothing to undo yet" (08 0:43). The 1-hint case was not tested. |
| B-008 – B-010 | NOT TESTED | — | No pass, no gift-ad timing test, no leave at a revive offer. |
| B-011 | NOT TESTED | 06 classic: End game without "Make room" | No revived Classic game in any video. |
| B-012, B-013 | NOT TESTED | — | No 375 pt recordings. |
| B-014, B-015, B-016, B-017 | NOT TESTED | — | — |
| **B-018** | **FAIL (simulator)** | 05 0:19.3 rewarded end card "Reward granted ✕" → 05 3:13–8:03 Home Screen; `app-lines` has nothing after `ad_paid kind=rewarded` 12:14:15.702 until the next test; `uitests` t=429.7 "no second 'No room left' within 240 s", t=475.9 "no Try again" | Same as R01: after the rewarded "Make room" ad the game never comes back. The real-iPhone test asked for in ISSUES is still NOT TESTED. The recording of 05 stalled between 0:19 and 3:13 (T-R02-2), so the revive tap itself is not on video. |
| B-019 | PASS | 08 1:45 board before the kill → 1:46 kill → 1:56 the same board, cats 2, the same tray | Level 13 half played, force quit, reopened: the board is restored. |
| **B-020** | **FAIL** | 10 0:16.9–0:17.6 (Daily) and after every ad in 10; 06 1:29.0–1:29.9 (Classic) | The old "No room left" sheet still comes back for about 0.7–1 s after the interstitial. The numbers are now right (20/7, Score 41), but in 06 the green "Make room – Watch an ad" button is shown live during the flash. The purple curtain covers the board but not the sheet. |
| **B-021** | **FAIL** | 02 0:31.3–0:31.5, 02 1:53.1–1:53.2, 04 1:22.3–1:22.5, 08 1:29 | The finished board (HUD, banner) still shows dimmed for about 0.2 s while the curtain fades in. Then a plain purple screen stays 0.3 s (02) to 0.8 s (04 1:22.6–1:23.3) before the win card. Shorter than in R01, but the curtain is not there before the ad closes. |
| B-022 | NOT TESTED | 01 1:18.4–1:20 HUD ★★★ 2 at the win, 3 stars on the card | No win exactly on par was found. Where seen, the HUD and the card agree. |
| B-023 | PASS (2 of 2) | `app-lines` 11:58:58 and 12:30:18 `kind=interstitial result=shown … progress 4`; 02 0:26–0:31 | Not 5 fresh installs on wifi. |
| B-024 | PASS | 02 2:36.2–2:37.3; 04 1:11.4–1:12.65 | "Night falls" lasts about 1.3 s and is gone before the next drop lands (04 drop at 1:14.4). Small leftover: the sign is drawn over a fading "Combo x9 +726" (04 1:11.4) and "Combo x5" (02 2:36.2). |
| B-025 | PASS | 01 0:22.8 Skip → 0:22.9 none → 0:23.0 "Open my town" fades in | Never both on screen. |
| B-026 | No change (as described) | 02 0:26–0:31 full size; 09 5:41–5:46 small creative on black | Google test ad, as noted. |
| B-027 | PASS | 06 0:14–0:16 Daily tab (month house, "Play today"); `uitests` t=8.7 "B-027: Daily tab opened: ok" | |
| B-028 | PASS | 07 0:52–0:53 toast "Write to … The address is copied." | |
| B-029 | NOT TESTED | 08 0:17–0:18 (one Shop → Street double tap) | Not filmed 20 times. |
| B-030 | NOT TESTED | 09 18:15 Street "Classic Best 12,430"; 04 1:00 "+2,804" | Commas on the Street card and in the score words. No Classic HUD over 1,000 was filmed. |
| B-031 | PASS | 10 0:10 No room left; 06 1:37 Classic result | Both cards end above the helper row; the badge numbers can be seen. |
| B-032 | PASS (390) | 07 1:21 Shop | "Window lights" title shows above the tab bar without scrolling. 375 not tested. |
| B-033 | NOT TESTED | 07 1:10 paywall (390) | Not compared with 28_pass_year.png. |
| B-034 | No change (as described) | 07 0:14–0:33; `uitests` "not found: Language / Ad choices" | |
| B-035, B-036 | NOT TESTED | — | 375 only. |
| **B-037** | **FAIL** | `console-errors-videos.txt`: 4,426 "AVAudioSession Hang Risk" lines, about 106 at every launch (11:56:36–38) and about 1 per second during play | Still warns at start and on return. |
| B-038 | NOT TESTED | — | |
| B-039 | NOT TESTED | — | Not checked frame by frame. |
| B-040 | NOT TESTED | — | |
| B-041 | NOT TESTED | — | No held piece during home or pause (08 home press came during an ad). |
| B-042 | NOT TESTED | — | No Undo after a Street Party. |
| B-043 – B-046 | NOT TESTED | — | |
| B-047 | PASS | 07 0:36–0:39 Apple sign-in cancelled → Settings with no text | |
| B-048 | NOT TESTED | 07 1:28–2:11 | The "Free coins" tap landed while the Pass paywall was still open (T-R02-3). No rewarded ad, no log. |
| B-049 – B-055 | NOT TESTED | — | |
| B-056 | PASS (partly) | 06 1:30–1:40 Classic result: "Lines lit 0 · Parties 0 · Coins 5", shown without an ad | Party-after-resume and the 375 fit were not tested. See N-02. |
| B-057 | NOT TESTED | 07 0:14 "Daily reminder" row exists | Not switched on. |
| B-058 – B-063 | NOT TESTED | — | |

## New bugs

**N-01 · P1 · The Classic result "Street" button does not leave the result either (same cause as B-003)**
Where: Classic result ("New best score") after End game + interstitial, 390 × 844.
Steps: Classic → lose → End game → close the ad → Street.
Seen: 06 1:37.6 the buttons grey out (`tap=classic.street` 12:22:02.679, `shell action=goHome` 12:22:02.684). The card stays on screen with no change until the test ends at 1:41.0 (3.4 s), and the Street never shows. R01 06 2:34–2:36 showed the same thing; it was not flagged then.
Expected: the Street within 1 s.
Likely cause: every result button that goes through `leaveResult → consentDone → goHome` changes the shell route but leaves the play screen on top. Pause → "Back to street" (which skips this path) works: 08 1:02 → 1:03.

**N-02 · P3 · The Classic result score count-up stops at 30 of 41**
06 1:30.0–1:30.6 counts 5 → 9 → 13 → 19 → 24 → 30. Then the screen does not change at all for 6.8 s (freezedetect 90.6–97.4 s) while "Best 41" is shown under "30". It jumps to 41 only when the Street button is tapped (1:37.4).
Expected: the count-up runs to 41 in about 1 s.

**N-03 · P3 · A double tap on the level button logs `level_started` twice**
`app-lines`: `level_started level=12` at 12:26:05.015 and 12:26:05.104 (08 "double tap 'Level 12'"). `level_started level=13` at 12:27:40.438 and .517 (08 double tap after the reopen). Only one board opens, but the analytics count twice. This conflicts with B-004's "Analytics logs one level_started".

Leftovers already covered by the FAIL rows above, not counted again: the purple screen of up to 0.8 s before the win card (B-021), the live "Make room" during the flash (B-020), and the Night-falls sign drawn over a fading combo word (B-024 note).

### Recording and test-script problems (not app bugs)
- **T-R02-1** B-003 test waits for the Street, but the Daily flow now ends on the Daily tab, so it always says "STUCK". The verdict above comes from the video, not from that check. It should wait for any tab screen and check that the Lights out sheet is gone.
- **T-R02-2** 05: the simulator recorder stalled. 0:19.3 jumps from level 59 play straight to the rewarded end card, which fills 0:19–3:13. The level 59 win, the ad, the level 60 fail and the "Make room" tap are not on video. 03 also lost the level 2 play (0:04 Home Screen → 0:07.5 last board).
- **T-R02-3** 07: "Free coins" was tapped while the Pass paywall was still open, so no rewarded ad ran.
- **T-R02-4** 09: the level 2 replay (`-preview -screen levelcard`) never happened; the Street shows "Level 24" from 18:15 to 20:50 (same as R01 T-13). In 06 the test taps "Pause" on the modal No-room sheet (no effect) and then relaunches, so the Daily loss is only in 10.

## Timelines for video/INDEX.md

### 01-first-start.mp4 (1:40)
| Time | What |
|---|---|
| 0:00–0:03 | Home Screen |
| 0:04–0:06 | Splash "Lighting the lamps" (no empty purple launch) |
| 0:07 | Onboarding step 1; the board is grey for one frame |
| 0:11 | "Lights on +84" (new solid words) |
| 0:16 | "Double +152" |
| 0:17–0:22 | Step 3; 0:21–0:22 Street Party +403 |
| 0:22.9 | Skip gone → 0:23.0 "Open my town" fades in (B-025 fixed) |
| 0:28 | Level 1 (straight from the onboarding) |
| 0:44–0:45 | Win, Houses placed 5, "Double coins" before consent |
| 0:47–0:48 | Level 2 rule card (cats) |
| 1:03 | Level 2 win |
| 1:19–1:20 | Level 3 won, HUD ★★★ 2 |
| 1:21–1:23 | Win card, 3 stars, Houses placed 5, Coins 35 → Next |
| 1:24–1:25 | Tracking question over the dimmed win card (B-005 fixed) |
| 1:26–1:36 | Level 4; 1:30 "Double +164"; 1:35 "Combo x2" inside the sign |
| 1:37 | Test ends; Home Screen |

### 02-ads-levels-4-to-8.mp4 (5:44)
| Time | What |
|---|---|
| 0:07 | Logo launch screen |
| 0:08–0:11 | Splash |
| 0:12 | Street, Level 4 |
| 0:15–0:25 | Level 4 (0:23 Combo x2) |
| 0:26–0:31.2 | Interstitial (first allowed ad) |
| 0:31.3–0:31.5 | Board ghost (B-021) |
| 0:31.6–0:31.8 | Plain purple |
| 0:32 | Win, Houses placed 3 |
| 0:34 | Level 5 … |
| ≈1:50–1:53.0 | Level 7 ad |
| 1:53.1–1:53.5 | Ghost, then purple |
| 1:53.6 | Win, Houses placed 11 |
| 1:55.4 | Level 8 with banner |
| 2:35.4 | Combo x5 |
| 2:36.2–2:37.3 | Night Falls (1.2 s) |
| ≈4:5x | Level 8 ad |
| 4:56 | Win, Houses placed 65 |
| 4:57.2 | Level 9; test ends ≈5:2x |

### 03-new-rules.mp4 (5:07)
| Time | What |
|---|---|
| 0:06 | Logo |
| 0:07.5 | Last board of level 2 (play not recorded, T-R02-2) |
| 0:08.3–0:33 | Win card |
| 0:36 | Relaunch |
| 0:42 | Street, Level 6 |
| 0:45–1:09 | Level 6 (rule card already seen) |
| 1:12–1:16 | Ad |
| 1:18 | Win, Houses placed 10 |
| 1:27 | Relaunch |
| 1:39 | Level 16 card |
| 2:09 | Level 31 card |
| 2:42 | Level 51 card |
| 3:12 | Level 101 card |
| 3:48 | Level 151 card |
| 4:21 | Level 201 card |
| 4:27 | "Night falls next round" |
| 4:39 | "A new day in town" |
| 4:42 | Home Screen |

### 04-hard-level.mp4 (1:40)
| Time | What |
|---|---|
| 0:08 | Street, Level 240 Hard |
| 0:12 | Play |
| 0:20 | Night Falls with "Combo x2 +124" printed over it |
| 0:46 | Combo x5 |
| 1:00 | Street Party +2,804 |
| 1:10.7 | Combo x9 |
| 1:11.4–1:12.65 | Night Falls |
| 1:14.4 | Combo x10 +1,601 |
| 1:16–1:22.2 | Interstitial |
| 1:22.3–1:22.5 | Ghost |
| 1:22.6–1:23.3 | Plain purple (B-021) |
| 1:23.4 | "Hard street done", Houses placed 19, Coins 35 |
| 1:34 | Home Screen |

### 05-fail-and-revive.mp4 (8:03), recording damaged (T-R02-2)
| Time | What |
|---|---|
| 0:06 | Logo |
| 0:09 | Splash |
| 0:12 | Street, Level 59 |
| 0:14–0:19 | Level 59 play |
| 0:19.3–3:13 | Recorder stall; shows the rewarded end card "Flood-It! · Reward granted ✕" |
| 3:13–8:03 | Home Screen: the app never comes back after the rewarded ad (B-018) |

### 06-modes.mp4 (2:18)
| Time | What |
|---|---|
| 0:06 | Logo |
| 0:11 | Street |
| 0:14–0:16 | Daily tab after "Daily Block" (B-027 fixed) |
| 0:17–0:32 | Daily play |
| 0:33 | No room left |
| 0:34 | Relaunch (T-R02-4) |
| 0:43 | Street |
| 0:44–1:04 | Classic 0 → 33 |
| 1:05–1:10 | Home Screen |
| 1:11 | Back: Paused sheet |
| 1:12–1:19 | Play 33 → 41 |
| 1:20 | No room left, Score 41 |
| 1:24–1:28.9 | Interstitial |
| 1:29.0–1:29.9 | **No room left flashes back with a live "Make room" (B-020)** |
| 1:30 | Classic result "New best score", count 5 → 30 |
| 1:30.6–1:37.4 | Stuck at 30 (N-02) |
| 1:37.4 | 41 |
| 1:37.6 | Street tapped, buttons grey |
| 1:37.6–1:41.0 | **Result stays (N-01)** |
| 1:41 | Test ends; Home Screen |

### 07-all-menus.mp4 (3:11)
| Time | What |
|---|---|
| 0:06 | Logo |
| 0:10 | Street |
| 0:14–0:33 | Settings toggles (Daily reminder row present; no Language or Ad choices) |
| 0:36–0:38 | Restore → Apple sign-in, cancelled, no text |
| 0:41 | Privacy (Safari) |
| 0:46 | Terms (EULA) |
| 0:52–0:53 | Help toast "address is copied" (B-028 fixed) |
| 1:01–1:05 | How to play → Skip |
| 1:10 | Pass paywall |
| 1:16 | Daily gift |
| 1:21 | Shop (Window lights visible) |
| 1:28–2:11 | Pass paywall stays open; the Free coins tap was lost (T-R02-3) |
| 2:16–2:28 | Three coin packs → Apple sign-in, cancelled |
| 2:48 | Residents |
| 2:51 | Rosa card |
| 2:56 | "Moves in at level 32" |
| 3:02 | Daily tab |
| 3:06 | Street |

### 08-stress.mp4 (2:49)
| Time | What |
|---|---|
| 0:13 | Street |
| 0:17–0:18 | Shop / Street double taps |
| 0:21 | Level 12 |
| 0:22–0:33 | Random taps |
| 0:43 | Double-tap Undo → "Nothing to undo yet" |
| 0:49.2 | Double-tap Hint: badge 2 → 1 (B-007 fixed) |
| 0:56 | Pause (banner hidden) |
| 0:57 | Resume (banner back) |
| 1:02–1:03 | Pause → Back to street → Street (works) |
| 1:08–1:09 | Level 12 restored |
| 1:12–1:13 | Night Falls |
| 1:15 | Level won |
| 1:17 | Ad |
| 1:20–1:23 | Home during the ad |
| 1:24–1:28 | Same ad |
| 1:29 | Ghost |
| 1:30 | Win, Houses placed 16 |
| 1:32 | Level 13 |
| 1:45 | Board before the kill |
| 1:46–1:48 | Home Screen |
| 1:49–1:53 | Relaunch |
| 1:54 | Street, Level 13 |
| 1:56 | **Same board restored (B-019 fixed)** |
| 2:24 | Night Falls |
| 2:47 | Level 13 done |
| 2:48 | End |

### 09-ads-log-levels-1-to-20.mp4 (21:20)
Levels 1–20 in a row. The ad decisions are in `app-lines` (`[ADS]` lines): level 4 shown, 5–6 tooSoon, then shown/skipped by the 60 s gap (40 s from level 15).

| Time | What |
|---|---|
| 5:34 | Night Falls (level 8) |
| 5:41–5:46 | Small test creative on black (B-026) |
| 5:47 | Ghost |
| 5:48 | Level 8 win, Houses placed 65 |
| 17:55 | Level 19 win, Houses placed 30 |
| 18:00 | Level 20 |
| 18:10 | Relaunch for the level 2 replay |
| 18:15–20:50 | Street "Level 24", Classic Best 12,430; the replay never happens (T-R02-4) |
| 20:55 | Home Screen |

### 10-result-buttons-b003.mp4 (9:58)
Each try: Daily Block → Play today → lose → End game → interstitial → No room left flash → Lights out → "Back to street".

| Try | Ad ends | Back to street tapped (buttons grey) | Sheet still on screen until | Street shown (after the test taps the hidden Street tab) |
|---|---|---|---|---|
| 1 | 0:16.9 | 0:19.3 | 0:35.8 | 0:36 |
| 2 | ≈1:05 | 1:07.6 | 1:23.9 | 1:24.6 |
| 3 | ≈1:52 | 1:54.4 | 2:09.7 | 2:11 |
| 4 | ≈3:16 | 3:18.8 | 3:35.0 | 3:35.8 |
| 5 | ≈4:13 | 4:15.5 | 4:30.0 | 4:32.5 |
| 6 | ≈5:01 | 5:03.2 | 5:19.4 | 5:20.2 |
| 7 | ≈5:53 | 5:55.3 | 6:11.8 | 6:12.3 |
| 8 | ≈6:40 | 6:42.5 | 6:58.7 | 6:59.5 |
| 9 | ≈7:49 | 7:51.0 | 8:07.4 | 8:08 |
| 10 | ≈8:58 | 9:01.0 | 9:16.3 | 9:18 |

Result: 0 of 10 left the Lights out sheet within 1 s (B-003, P1). Every try also shows the No room left flash after the ad (B-020).
