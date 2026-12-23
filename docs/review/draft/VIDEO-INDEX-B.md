# Video index (draft B) – R01, videos 05–08

All four videos: real app, Debug build, iPhone 16e simulator, iOS 27.3, 720 x 1558 px, H.264, 30 fps, no sound (`simctl` records no audio: sound NOT TESTED). Test log: `logs/run3/uitests.txt`.
Driven by XCUITest (menu taps) and the DEBUG robot: `-autoplayBad` (05, 06: plays badly on purpose to lose) or `-autoplay` (08). **The white circle is the robot's finger.**
`simctl` records only changed frames, so a long static screen is a real static screen.
Offset video time ≈ test-log `t` + 5.8 s (05), + 3 s (06), + 6 s (07), + 6 s (08).
Checked: every second of every video (1 fps contact sheets), static stretches confirmed with ffmpeg `freezedetect`, and 4–5 fps (08: every frame) around each fail, ad, double tap and the end of 06.

Abbreviations: HUD = top bar; "★★★ N" = houses left before the next star is lost.

---

## 05-fail-and-revive.mp4 — 4:37 (276.7 s)
`-uitest -startLevel 60 -autoplayBad -adlog`. Save carried over from runs 01–04? **No**: 150 coins = start coins, consent never asked yet (the seed skips levels 1–3, so the consent step after level 3 never ran).

| Time | What happens |
|---|---|
| 0:00–0:08 | Home Screen, UITests runner icon |
| 0:09–0:11 | Empty purple launch screen |
| 0:12–0:13 | Splash "Lighting the lamps" |
| 0:14–0:17 | Street "Canal Side", 150 coins, "9 of 50 houses built", red "Level 60 – Hard" |
| 0:18 | Level 60 opens (one frame of empty water background with the HUD while the board builds) |
| 0:19 | Level 60: goals 8 letters + 21 red houses, ★★★ 50, pre-filled board. **No banner** (Ads SDK not started: no consent yet) |
| 0:21–0:26 | Robot (bad mode) drops 3 pieces, nothing fits |
| 0:27 | **"No room left"** sheet: "So close. Still needed: 8 / 21", **"No video right now"** (no rewarded ad: SDK not started, see C-018), buttons "100" (coins) and "End game" |
| 0:30.5 | Test taps "100" (accessibility label "Make room, 100 coins") – revive **with coins, not with an ad** |
| 0:31 | Make room: a 4 × 4 patch leaves (red houses count: goal 21 → 14, as GAME-DESIGN "goals count"), new easy tray. Play goes on |
| 0:31–0:42 | Robot keeps dropping; test log claims "rewarded ad: waiting 30 s" but no ad was ever shown (test artefact) |
| 0:42.8–0:44.4 | Nothing fits again: board dims. **No second "No room left"** (once per game – correct) |
| 0:44.5 | **iOS tracking prompt** appears over the dimmed board, before the result (V-A03, same cause, fail path) |
| 1:00.6 | Test taps "Ask App Not to Track" |
| 1:01 | Board un-dims for one frame |
| 1:02 | **"Lights out"** – "The street is full.", Try again, Back to street. **No interstitial** (game was revived – correct per MONETIZATION.md) |
| 1:05 | Banner "AdMob Adaptive Banner – Test mode" appears under the sheet (SDK started by the consent answer) |
| 1:05–4:05 | Static Lights out (180 s; test waits for a second "No room left" that cannot come) |
| 4:05 | Test taps "Try again" (t=243.6) → level 60 rebuilt, same board, new deal, ★★★ 50, goals 8 / 21 |
| 4:06–4:12 | Robot plays badly, banner shown |
| 4:13 | "No room left" again – now with green **"Make room – Watch an ad"**, 100 greyed out (only 50 coins left) |
| 4:18 | Test ends; app terminated with the offer open. **The rewarded "Make room" ad is never tapped in this video** |
| 4:19–4:36 | Home Screen |

Not shown in 05: revive by rewarded ad, the ad itself, the interstitial after a not-revived loss in a street level.

---

## 06-modes.mp4 — 4:27 (267.3 s)
`-uitest -startLevel 30 -autoplayBad`, same simulator (save kept: 50 coins after the paid revive in 05).

| Time | What happens |
|---|---|
| 0:00–0:03 | Home Screen |
| 0:04–0:07 | Launch screen (blank purple) |
| 0:08–0:09 | Splash |
| 0:10–0:12 | Street "Cobble Lane", 50 coins, "29 of 50 houses built", Level 30 Hard |
| 0:12.7 | Test taps Street button "Daily Block – New board today" |
| 0:13 | **Daily Block board opens directly** (no Daily screen / month house, V-B03): HUD "Daily Block", goals 20 purple houses + 7 cats, ★★★ 26, banner |
| 0:14–0:28 | Robot plays badly |
| 0:29 | "No room left": still needed 20 / 7, **"Make room – Watch an ad"**, 100 (greyed, 50 coins), End game |
| 0:29–1:45 | Static sheet (76 s). Test taps the hidden Pause button at 0:58.8 (no effect – correct, sheet is modal), then waits for a Street that never comes (test artefact) |
| 1:45.0 | Test taps "End game" (t=102.3) → sheet dims |
| 1:45.5–1:50.4 | Interstitial (Google test ad, creative drawn small on black, V-A14) |
| 1:50.5–1:51.4 | **Old "No room left" sheet flashes back, now showing "Score 16" instead of the goals, Make room greyed** (V-B01) |
| 1:51.5 | "Lights out" (Daily): Try again, Back to street, banner under it |
| 1:52–4:18 | Static Lights out (147 s). The test thinks it is in Classic ("Classic: no game over within 150 s"): **Classic is never opened in this video** (test artefact) |
| 4:18.7 | Test taps "Back to street" (button shows its pressed state) |
| 4:18.9–4:22.1 | **Nothing happens for 3.4 s**, Lights out stays (V-B02) |
| 4:22.3 | Test tear-down, app terminated; Home Screen to 4:26 |

Not shown in 06: Classic (start, play, game over, Classic result), a won Daily Block, the Daily window lighting up, the 60-coin reward.

---

## 07-all-menus.mp4 — 3:11 (191.1 s)
`-uitest -startLevel 30` (no robot).

| Time | What happens |
|---|---|
| 0:00–0:06 | Home Screen; 0:06 app opens; 0:07–0:09 launch screen; 0:10–0:11 splash |
| 0:12–0:14 | Street, 50 coins, Level 30 |
| 0:15 | Settings sheet: Sound, Music, Vibration, Lift houses high, How to play, Help and contact, Privacy, Terms, Restore, Version 1.0. No Language, no Ad choices (S-A07) |
| 0:17–0:26 | Each toggle off and on again (Sound 0:17/0:18, Music 0:20/0:21, Vibration 0:22/0:23, Lift 0:25/0:26) – every toggle responds at once |
| 0:30 | "Language" / "Ad choices" not found (test) |
| 0:33.5 | Restore → 0:34–0:36 iOS "Sign in to Apple Account" (no StoreKit file active in this run) |
| 0:36.6 | Test taps Cancel → 0:37 toast **"No earlier purchase was found. Coins stay on the phone they were bought on."** after a *cancelled* sign-in (proves C-017) |
| 0:37.9 | Privacy → 0:38–0:40 app leaves to **Safari**; page still blank (Safari start page, address "…ortukans.github.io") when the test returns at 0:41 – content NOT verified |
| 0:41–0:43 | Back in app, Settings |
| 0:43.8 | Terms → 0:44–0:46 Safari, Apple's standard EULA (apple.com) |
| 0:47 | Back in app |
| 0:49.6 | "Help and contact" pressed → **nothing happens** (no mail sheet, no message; V-B05) |
| 0:54 | Test taps Close; 0:56.6 Settings again |
| 0:58.5 | "How to play" → onboarding step 1 of 3 (Mayor, hand pointer) |
| 1:04 | Skip → Street (not back to Settings) |
| 1:08 | Street "No-Ads Pass" button → pass paywall: yearly $17.99 (7 days free, "Save 62%"), monthly $3.99, Start 7 days free, Restore / Terms / Privacy (prices: S-B04) |
| 1:11 | Close (X) → Street |
| 1:13 | Daily gift sheet: "Watch an ad for 100", "Take 50 coins" |
| 1:16 | Close → Street (gift not taken) |
| 1:18 | Coin pill "+" → Shop tab |
| 1:22 | Shop tab tapped again (same screen) |
| 1:25 | "See the pass" → pass paywall over the shop |
| 1:30 | Test "taps $6.99" – the pass covers it, the coordinate tap lands on the pass text (nothing happens) |
| 1:34.4 | Test "taps Free coins" – the coordinate lands on **"Start 7 days free"** → 1:35 Apple sign-in (test artefact; trial purchase was started by the test, not by the Free coins button) |
| 1:37.9 | Cancel. No toast, pass stays |
| 1:38–2:08 | Static pass paywall (test waits 30 s for an ad that does not exist) |
| 2:09 | Pass closed (X) → Shop |
| 2:13–2:16 | $1.99 → Apple sign-in, Cancel (no message) |
| 2:18–2:21 | $3.99 → sign-in, Cancel |
| 2:23–2:26 | $8.99 → sign-in, Cancel |
| 2:27–2:45 | Shop. "In use", "500", "800", "Try once" (Window lights) are below the tab bar and never tapped (S-A05) |
| 2:46 | Residents tab: "4 of 12 have moved in" |
| 2:48–2:51 | Rosa card ("Knits scarves for the lamp posts."), Close |
| 2:53 | Locked window → toast "Moves in at level 32" |
| 2:59 | Daily tab: month house, windows 1–31, today (23) framed, "Play today" (not tapped) |
| 3:04 | Street tab |
| 3:08–3:10 | App terminated, Home Screen |

Not shown in 07: Ad choices, Language (not in the app), Free coins rewarded ad, daily gift ad / take, Window lights, Try once, Remove Ads purchase (only its sign-in), monthly plan, any completed purchase.

---

## 08-stress.mp4 — 2:54 (174.1 s)
`-uitest -startLevel 12 -autoplay`, then a kill and relaunch `-uitest -autoplay` (no start level).

| Time | What happens |
|---|---|
| 0:00–0:05 | Home Screen; 0:06–0:09 launch screen; 0:10 splash |
| 0:11–0:13 | Street, 50 coins, "11 of 50 houses built", Level 12 |
| 0:14.1 | Double tap "Shop" → Shop once (fine) |
| 0:15.4 | Double tap "Street" → **one frame (≈33 ms) of an empty purple screen** at 0:15.47, then the Street fades in (V-B06) |
| 0:18 | Double tap "Level 12" → one level 12 opens (fine). Goal 8 houses, ★★★ 18, banner |
| 0:24–0:34 | 12 single taps on random board / tray points while the robot plays: no effect, no crash |
| 0:36 | "Combo x2 +164" |
| 0:38.5 | Double tap Undo: Undo 3 → 2 (one undo), toast "Nothing to undo yet" for the second tap (fine) |
| 0:43.3–0:43.7 | Double tap Hint: **Hint badge 2 → 1 → "+" (0) – both hints spent by one double tap**, no hint ghost visible (proves C-007, stock variant) |
| 0:45 | "Combo x3 +243" |
| 0:49.5 | Double tap Pause → Paused sheet (one) |
| 0:51 | Double tap Resume → play (one) |
| 0:55.4 | Pause; 0:56.9 Back to street → 0:57 Street (no ad – correct) |
| 1:02.3 | Level 12 again → **board, goal 2, ★★★ 5 and tray restored** exactly as left (fine) |
| 1:06 | "Night falls next round"; 1:08–1:10 "Night falls – Double points this round" over the board (V-A11) |
| 1:11 | Level 12 won ("Combo x6") |
| 1:13 | Interstitial slides up |
| 1:14.3 | Home button: app to background **with the ad open** |
| 1:15–1:18 | Home Screen |
| 1:19 | Back to the app: the same interstitial is still shown; no app-open ad (correct, away < 4 h) |
| 1:21 | Close X appears; 1:24.6 ad closed |
| 1:24 | Old board flashes (V-A07) |
| 1:25 | Win "Moved in", House 12, **Houses placed 0** (V-A01), Coins 0 (count-up cut, V-A05) |
| 1:26 | Double tap Next → **one** level advance: Level 13 (goal 5 cats, ★★★ 23) |
| 1:26–1:40 | Level 13 played to cats 2, ★★★ 18 |
| 1:41 | Test kills the app from the foreground (XCUITest `terminate`) |
| 1:41–1:43 | Home Screen; 1:44–1:48 launch screen; 1:49 splash |
| 1:50 | Street: **85 coins, "12 of 50 houses built", Level 13** – progress and coins kept |
| 1:54 | Level 13 opened: **fresh board, cats 5, ★★★ 23** – the half-played board was not restored (V-B07) |
| 1:54–2:22 | Level 13 replayed, won at 2:22 |
| 2:22 | No interstitial (no ad log in this run; cannot say if correct, see "Not verified") |
| 2:23–2:24 | Win screen, Houses placed 9 (no ad → real number), Coins 0 → 14 (count-up cut by Next) |
| 2:25 | Double tap Next → one level: Level 14 (goal 6 cats) |
| 2:25–2:42 | Level 14 play, cats 6 → 2 |
| 2:43 | Test ends, app terminated mid-level; Home Screen to 2:53 |

Not shown in 08: a user force quit from the app switcher (the test kills from the foreground), background/foreground *during play* (only during an ad), taps during the win/coin animation, a double tap on a purchase or a rewarded button.
