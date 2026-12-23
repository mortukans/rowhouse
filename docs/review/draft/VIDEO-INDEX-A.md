# Video index (draft A) – R01

All four videos: real app, Debug build, iPhone 16e simulator, iOS 27.3, 720 x 1558 px, H.264, 30 fps, no sound (`simctl` records no audio: sound NOT TESTED).
Driven by XCUITest (menu taps) and the DEBUG `-autoplay` robot (drags through the scene's real touch handlers). **The white circle is the robot's finger.**
Each recording starts about 3 s before the test starts. Offset video time ≈ test-log `t` + 5 s (app launch ≈ 0:05–0:06).
Checked: every second of every video (1 fps contact sheets), plus 3–5 fps around each win, ad and the end of 01.

Abbreviations: HUD = top bar; "★★★ N" in the HUD = houses left before the next star is lost.

---

## 01-first-start.mp4 — 1:25 (85.1 s)
Fresh install (`-uitest -autoplay -adlog -perflog`), onboarding, levels 1–3.

| Time | What happens |
|---|---|
| 0:00–0:05 | Home Screen; UITests runner icon appears at 0:04 |
| 0:06 | Rowhouse opens (app-switch zoom), 0:07–0:09 empty purple launch screen |
| 0:10 | Splash "Rowhouse – Block Puzzle – Lighting the lamps" |
| 0:11 | Onboarding step 1 of 3 (Mayor Mittens: "Drag these houses into the gap…"); hand pointer on tray piece |
| 0:13–0:14 | Robot drops piece, row lights ("Lights on +84") |
| 0:15 | Step 1 text changes to "Every window lights up. Lovely." |
| 0:16 | Step 2 of 3 (columns), harbour background |
| 0:19 | "Double +152" (row + column) |
| 0:21 | Step 3 of 3 (one-colour street), snowy background |
| 0:24–0:25 | "Street Party – One color, five times the points" (+403), confetti |
| 0:26 | "Open my town" button fades in **under the still-visible Skip button** (V-A10) |
| 0:27 | "Open my town" alone (test taps it) |
| 0:28–0:30 | Street "Cobble Lane", 150 coins, "0 of 50 houses built", plot marker 2 hidden by Mayor (V-A09) |
| 0:31 | Level 1 (goal: 2 houses, ★★★ 6). No banner, banner space kept free |
| 0:44 | Level 1 goal reached ("Cozy +84") |
| 0:47–0:48 | Win screen "Moved in", 2 stars, "House 1 joins Cobble Lane", Houses placed 5, Coins **0** (count-up cut short: Next tapped at 0:48 – robot artefact) |
| 0:49–0:50 | Level 2 rule card "Something new – Cats are sitting on the roofs…", Got it |
| 0:51 | Level 2 play (goal 2 cats) |
| 1:03 | Level 2 won |
| 1:05–1:08 | Win screen, 3 stars, Houses placed 5, Coins 0 → 35. No "Double coins" button (consent not given yet) |
| 1:09 | Level 3 (goal 3 cats) |
| 1:12 | Two cats fly to the counter (3 → 1) |
| 1:22.2 | Level 3 won (last cat home) |
| 1:22–1:24 | Board stays ~1.2 s (celebration, ad check skipped: goodwill levels) |
| 1:24.2 | App gone, Home Screen shows the **iOS tracking prompt "Allow 'Rowhouse' to track your activity…"** (asked right after the level-3 win, before the win screen; the test ended and the app was terminated at the same moment). Level 3 win screen never recorded. (V-A03, V-A12) |
| 1:25 | End |

Note: the test log claims "levels won (Next taps): 3" at t=66.1, but its third "Next" tap (t=63.1) came before level 3 had even started being played; level 3 was really won at 1:22 and its win screen is not in the video.

---

## 02-ads-levels-4-to-8.mp4 — 5:19 (319.5 s)
`-uitest -startLevel 4 -autoplay -adlog`, same simulator as 01 (save kept: 255 coins, seen twists kept).

| Time | What happens |
|---|---|
| 0:00–0:06 | Home Screen with the **tracking prompt left over from run 01** still on screen |
| 0:07–0:09 | App launches under the prompt (launch screen, splash) |
| 0:10 | Test taps "Ask App Not to Track"; Street, 255 coins, "3 of 50 houses built", plot 5 hidden by Mayor |
| 0:13 | Level 4 (goal 4 cats). No banner (correct, below level 6) |
| 0:17 | "Double +164", cats fly home |
| 0:23 | Level 4 won |
| 0:24 | **No interstitial** (ad log: rules allowed it, "noAdLoaded" – SDK started only ~14 s earlier) (V-A08) |
| 0:25–0:26 | Win screen, Houses placed 3, Coins 0 (Next tapped during count-up, robot) |
| 0:27 | Level 5 (goal 5 cats) |
| 0:37 | Level 5 won ("Combo x2 +164" at 0:36) |
| 0:38.6 | Interstitial starts (Google test ad, slides up from the bottom) — 1.6 s after the win, before the win screen: matches MONETIZATION.md |
| 0:43.7 | Ad close "X" appears (about 5 s) |
| 0:44.9 | Ad closed; **the play board with check marks flashes again for ~0.6 s** (V-A07) |
| 0:45.7–0:47 | Win screen "House 5 joins Cobble Lane", **Houses placed 0** (V-A01), "Double coins" button now present |
| 0:47 | Level 6 board + **banner appears** ("AdMob Adaptive Banner", Test mode). Banner from level 6 = correct |
| 0:48–0:49 | Level 6 rule card "Something new – Some houses carry a lantern…", Got it (banner dimmed behind) |
| 0:50 | Level 6 play (goal 4 lanterns) |
| 1:12→1:13 | Winning drop: HUD jumps from ★★★ 1 to **★★☆ 12** (V-A02) |
| 1:13 | Level 6 won ("Lovely +84") |
| 1:14–1:15 | No interstitial (ad log: tooSoon, 30 s < 60 s) – correct |
| 1:16–1:17 | Win screen, Houses placed 10 (no ad → number correct), Coins 0 (count-up cut by robot) |
| 1:18 | Level 7 (goal 6 cats), banner |
| 1:45 | "Night falls next round" pill |
| 1:46–1:47 | Level 7 won ("Combo x7 +564") |
| 1:49–1:54 | Interstitial (63 s after the last one – correct). Test ad creative drawn small in a black screen and moving |
| 1:55–1:56 | Win screen "House 7", **Houses placed 0** again (V-A01) |
| 1:57 | Level 8 (goal 6 cats, ★★★ 65) |
| 2:04 | Cats 5; the robot then cannot reach the last cats for a long time (robot weakness) |
| 2:32 | "Night falls next round"; 2:37 "Night falls – Double points this round", sky to night, lamp post in tray |
| 2:44 | "A new day in town" |
| 2:50 | Cats 3 |
| 3:07–3:09 | Night falls banner stays over the middle of the board while play continues; "Combo x12" drawn on top of it (V-A11) |
| 3:10 | Cats 2; 3:15 "A new day in town" |
| 3:40 | Cats 1 |
| 3:53, 4:38 | Night falls again |
| 4:43 | Level 8 won; HUD ★★★ 1 → ★★☆ 3 at the winning drop (V-A02) |
| 4:45–4:50 | Interstitial (169 s gap – correct) |
| 4:51–4:52 | Win screen, "Otto moved in – See who lives here in Residents", **Houses placed 0** (V-A01), all three stars still unlit when Next is tapped (robot) |
| 4:53 | Level 9 (goal 9 lanterns), banner |
| 5:13 | Test ends, app terminated mid-level |
| 5:14–5:19 | Home Screen |

---

## 03-new-rules.mp4 — 5:05 (305 s)
One relaunch per rule level with `-uitest -startLevel N -autoplay` (no `-adlog`). Same simulator, so the save from 01/02 is kept (430 → 535 coins, **seen rule cards kept**).

| Time | What happens |
|---|---|
| 0:06–0:08 | Launch, splash |
| 0:09–0:12 | Street, 430 coins, "1 of 50 houses built" |
| 0:13 | **Level 2 starts straight into play, no rule card** (cats card was already seen in run 01, see V-A04) |
| 0:27 | Level 2 won; no ad (progress 2) – correct |
| 0:28–0:55 | Win screen, 3 stars, Houses placed 5, Coins 35, "Double coins" (test waits 25 s for a "Got it" that never comes) |
| 0:56 | Relaunch (`-startLevel 6`); 0:57–1:01 empty purple launch screen |
| 1:02–1:04 | Splash; 1:05–1:07 Street, 465 coins |
| 1:08 | **Level 6 starts with no rule card** (lantern card seen in run 02); banner shown |
| 1:34 | Level 6 won; HUD shows **★★☆ 12** at the win |
| 1:36.5 | Board dims, 1:37–1:42 interstitial |
| 1:43–1:48 | Win screen: **3 stars** (HUD said 2 – V-A02), **Houses placed 0** (V-A01), Coins 10 → 35 |
| 1:49 | Relaunch (`-startLevel 16`); 1:50–1:52 launch screen, 1:53–1:54 splash |
| 1:55–1:58 | Street, 500 coins, "15 of 50 houses built" |
| 1:59 | Level 16 board, 2:00–2:03 rule card "Clear houses of this color…" (colour goal), Got it |
| 2:04 | Play, goal 10 blue houses |
| 2:20 | Level 16 won (HUD ★★☆ 3); app killed by the test at 2:21 – no ad, no win screen recorded |
| 2:22–2:26 | Relaunch, splash |
| 2:27–2:30 | Street "30 of 50 houses built", Level 31 |
| 2:31 | Level 31 board; 2:32–2:35 rule card mailbox "Each time a row or column over a mailbox lights up…", Got it |
| 2:36 | Play, goal 2 letters |
| 2:48 | Level 31 won |
| 2:50–2:51 | Interstitial starts (73 s after the previous ad – correct); app killed by the test at 2:52 mid-ad |
| 2:53–2:58 | Relaunch, splash |
| 2:59–3:01 | Street "Canal Side", 535 coins, 0 of 50, windmill |
| 3:02 | Level 51 board; 3:03–3:06 rule card park tree "Park trees stay where they are…", Got it |
| 3:07–3:23 | Play (goal 8 lanterns → 4 left), not finished; app killed at 3:24 |
| 3:25–3:30 | Relaunch (3 s blank purple screen, splash) |
| 3:31–3:33 | Street "Snow Hill" |
| 3:34 | Level 101; 3:35–3:38 rule card snow "Snowy houses need two goes…", Got it |
| 3:39–3:55 | Play (goal 3 snowy → 2), not finished; app killed at 3:56 |
| 4:00–4:05 | Splash, Street "Market Square" |
| 4:06–4:10 | Level 151 rule card bunting "Fill a row or column with one color to throw a Street Party", Got it |
| 4:11–4:27 | Play (goal 1 Street Party), not reached; app killed at 4:28 |
| 4:32–4:37 | Splash, Street "Harbour Row", lighthouse |
| 4:38–4:42 | Level 201 rule card lamp post "The evening starts early here…", Got it |
| 4:43 | Play (goal 22); 4:46 "Night falls next round"; 4:51 "Night falls"; 4:58 "A new day in town" |
| 5:00 | Test ends, app killed mid-level |
| 5:01–5:04 | Home Screen |

Rule cards seen in this video: 16, 31, 51, 101, 151, 201. Cards for 2 and 6: **not shown here, but shown in 01 at 0:49 (cats) and in 02 at 0:48 (lanterns)**.

---

## 04-hard-level.mp4 — 1:39 (98.8 s)
`-uitest -startLevel 240 -autoplay`.

| Time | What happens |
|---|---|
| 0:00–0:05 | Home Screen |
| 0:06–0:08 | Launch screen; 0:09–0:10 splash |
| 0:11–0:14 | Street "Harbour Row", 535 coins, "39 of 50 houses built", red "Level 240 – Hard" button |
| 0:15 | Level 240 board, goals 20 blue houses / 7 cats / 10 lanterns, ★★★ 25; banner appears at 0:16 |
| 0:19 | "Night falls next round"; 0:24–0:25 "Night falls" banner over the board while the robot plays |
| 0:25 | Cats goal done (check) |
| 0:31 | "A new day in town" |
| 0:56–0:57 | "Street Party" (+2,804), bunting, confetti |
| 1:01 | Blue houses done |
| 1:05–1:07 | "Night falls" again, "Combo x10 +1,601" drawn under/over the banner |
| 1:08 | Level 240 won (all three goals checked), HUD ★★★ 6 |
| 1:09.7 | Interstitial slides up (1.6 s after the win – correct); close X at 1:14.3 |
| 1:16.7–1:17.0 | Ad closed, play board + banner shown again for ~0.4 s (V-A07) |
| 1:17.3 | Win screen "Hard street done", "House 240 joins Harbour Row", "Sol moved in" |
| 1:18–1:26 | 3 stars, **Houses placed 0** (V-A01), Coins 0 → 35 |
| 1:27 | Test ends, app killed |
| 1:27–1:38 | Home Screen |

No fail, revive, lost screen or stuck state appears in any of the four videos (05–08 were not recorded in this run).
