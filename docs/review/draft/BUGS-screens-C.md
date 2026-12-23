# Rowhouse R01 – size-specific screen bugs (375 x 667 and 440 x 956)

Read-only review of `review-R01/screens/375/` (iPhone SE 3rd gen, iOS 27.3) and `review-R01/screens/440/` (iPhone 16 Pro Max, iOS 27.3), each compared with the same screen at 390 (`screens/390/`) and the mockup in `handoff/06_SCREENS/`. Launch args come from `app/Scripts/review-shots.txt` (`[key]` section). The capture script adds `-preview` to every launch.

Counts: P1 0, P2 3, P3 4.

## S-C01 | P2 | Level tag and stars tag cut off at the top of the play screen on iPhone SE
Where: play screen (every level, plus the lost, revive and pause sheets on top of it), 375 x 667. 390 and 440 are fine.
Steps: 1. iPhone SE (3rd gen) simulator. 2. Launch with `-preview -screen play -level 140 -moves 4` (also `-level 1 -moves 2`, `-level 300 -moves 4`, `-screen lost -level 23 -moves 6`). 3. Look at the top card.
Expected: as at 390 and in `07_play_cobble.png`, the blue/red "Level N" tag and the dark stars tag sit fully visible on the top edge of the cream goal card.
Actual: the card starts at the very top of the screen. The top of the "Level 140" / "Level 300" / "Level 1" tag and the stars pill (stars and the "houses left" number) is cut off by the screen edge. About 7 pt of each 24 pt tag is missing, and only the bottom half of the stars shows.
How often: always (4 of 4 play captures at 375)
Proof: screens/375/level-001.png, screens/375/level-140.png, screens/375/level-300.png, screens/375/fail.png
Likely cause: `app/Game/Board/BoardHUD.swift` `BoardTopBar.body` / `card`: the bar has only `.padding(.top, 4)`, but both tags are overlays with `.offset(y: -11)`, so they reach -7 pt. The app hides the status bar (`RowhouseApp.swift:26 .statusBarHidden()`), so on a phone with no notch the top safe area is 0 and nothing pushes the bar down. On notch phones the safe area hides the problem. Fix idea: top padding of at least 12 to 14 pt when `safeAreaInsets.top < 20`.
Found by: developer

## S-C02 | P2 | Blank captures: 440 home, map and level 1 (and 390 01 to 06) show only the purple background
Where: 440 x 956: home, map, level-001. Also 390 x 844: 01_splash, 02_onboarding_1, 03_onboarding_2, 04_onboarding_3, 05_street, 06_level_card.
Steps: 1. Run `app/Scripts/review-capture.sh` (screens part). 2. Open the first captures of each freshly booted simulator.
Expected: the street (05_street.png) and level 1 at 440, and the 390 reference shots.
Actual: a flat `#2F1F4A` screen with the system status bar showing. The status bar is the clue: the app hides it on every screen, so the SwiftUI root had not drawn yet. In each folder it is always the first captures after `boot_sim` (440: shots 1 to 3; 390: shots 1 to 6). Every later capture is fine. So the street at 440 and level 1 at 440 are NOT TESTED, and there is no 390 street to compare the 375 street with (compared with the mockup only). The 440 settings capture shows the street behind its dim layer, and nothing there looks broken.
How often: always for the first launches after a simulator boot (9 of 9 blank files are the first in their run)
Proof: screens/440/home.png, screens/440/map.png, screens/440/level-001.png, screens/390/05_street.png
Likely cause: `app/Scripts/review-capture.sh` `shoot()`. It waits a fixed 6 s (street) or 12 s (board) after `simctl launch` and does not wait for the first frame of a cold app on a just-booted simulator. It is UNKNOWN whether the app's cold start is really over 12 s (worth checking in `logs/performance.txt` before blaming only the script). Recapture with a warm-up launch, or poll until the frame changes.
Found by: developer

## S-C03 | P2 | Tray too short on iPhone SE: a tall piece fills its whole well and pokes out, and the helper badges sit on the tray
Where: play screen, tray and helper bar, 375 x 667 (level 140; any level that deals a 4-high piece).
Steps: 1. iPhone SE simulator. 2. `-preview -screen play -level 140 -moves 4`. 3. Look at the third tray slot (green 4-high L piece) and the helper buttons under it.
Expected: as at 390, the piece sits inside its well with air around it. The well has clear space under it before the helper buttons.
Actual: the 4-high piece fills the full well height, and its top pokes above the well's top edge. The helper bar starts about 2 pt under the tray, so the round count badges (3, 2, 2, 2) overlap the tray's bottom rim. At 390 the gap is about 15 pt and the piece has about 20 pt of air.
How often: always at 375 for 4-high pieces; the badge overlap is always at 375
Proof: screens/375/level-140.png (compare screens/390/level-140.png)
Likely cause: `app/Game/Board/RowhouseBoardScene.swift` `layout()`: on SE the scene is about 491 pt high, the cell is limited by width (43 pt), spare is only about 18 pt, so the tray is about 95 pt and `rest` is about 7 pt. Then `RowhouseBoardScene+Tray.swift` `traySize()`: `lowest = min(26, (trayFrame.height - 12) / high, …)` beats `fitted` (17.75 for 4-high), so the piece becomes 83 pt in an 83 pt well. `trayCentre()` puts the centre 3 pt above the middle (`-(h-8)/2 - 1`), so the piece pokes out at the top. The helper bar padding (`RowhouseBoardView.swift` `.padding(.bottom, viewHeight >= 640 ? 20 : 12)`) leaves nothing between the tray and the badges.
Found by: developer

## S-C04 | P3 | Win card almost touches the bottom edge on iPhone SE
Where: win screen, 375 x 667
Steps: 1. iPhone SE simulator. 2. `-preview -screen win -level 24 -stars 3`.
Expected: like 390 and `22_win.png`, the reward card has a clear margin under it (about 40 pt at 390).
Actual: the card's bottom edge is about 7 pt from the screen edge. The "Double coins" and "Next" buttons are complete, but the card looks pushed off the bottom. The street scene above is cut tighter (only plots 21 to 26).
How often: always
Proof: screens/375/win.png
Likely cause: `app/Game/Screens/Play/WinScreen.swift` (body: the card's bottom padding comes only from the safe area, which is 0 on SE). Not checked line by line.
Found by: developer

## S-C05 | P3 | Settings on iPhone SE: the "Settings" sign sits on top of the dimmed "Cobble Lane" sign
Where: settings sheet over the street, 375 x 667
Steps: 1. iPhone SE simulator. 2. `-preview -screen settings`.
Expected: like 390 and `30_settings.png`, the sheet's "Settings" sign sits below the street's "Cobble Lane" sign, clear of it.
Actual: on the short screen the sheet moves up, and the top half of the dimmed "Cobble Lane" sign shows straight above the "Settings" sign. They read as one doubled sign. Everything in the sheet still fits and nothing is cut.
How often: always
Proof: screens/375/settings.png
Likely cause: `app/Game/Screens/Meta/SettingsSheet.swift` / `RowhouseSettingsSheet.swift`: the card is vertically centred, with no compact offset for heights under 700. The street's title sign is not hidden under the sheet.
Found by: developer

## S-C06 | P3 | Pass screen on iPhone SE: Mayor Mittens is hidden behind the title sign, and the close button is 4 pt from the top
Where: No-Ads Pass (subscription), 375 x 667
Steps: 1. iPhone SE simulator. 2. `-preview -screen pass`.
Expected: like 390 and `28_pass_year.png`, the mayor stands above the "No-Ads Pass" sign under the lantern string.
Actual: the compact layout makes the mayor about 76 pt tall and pulls the sign up over him (`padding(.top, -10)`). Only his head and chest show, and the lantern string crosses his hat. The close (X) button sits about 2 to 4 pt from the top edge. All prices, the "Start 7 days free" button, the legal text and the Restore/Terms/Privacy links fit on screen; nothing is cut.
How often: always
Proof: screens/375/subscription.png
Likely cause: `app/Game/Screens/Meta/PassScreen.swift` `lanternScene(compact:)` (sceneHeight 84, mayorHeight 76) and `content(compact:)` (sign at `.padding(.top, compact ? -10 : -14)`). The close button's top padding does not add room when the top safe area is 0.
Found by: developer

## S-C07 | P3 | Shop on iPhone SE: "Free coins – watch an ad" is below the fold, with only a sliver showing above the tab bar
Where: shop, 375 x 667
Steps: 1. iPhone SE simulator. 2. `-preview -screen shop`.
Expected: like 390, the coin packs are followed by the "Free coins / Watch an ad" row in view, which shows there is more to scroll.
Actual: the coin packs end right above the tab bar. Only about 4 pt of the next card's top edge shows, so the free-coins (rewarded) row and "Window lights" are easy to miss. The list does scroll (`ScrollView`), so nothing is unreachable.
How often: always
Proof: screens/375/shop.png
Likely cause: `app/Game/Screens/Meta/RHShopScreen.swift` (fixed card heights; no compact size for heights under 700).
Found by: developer

## Earlier suspicion: three goals overflow the top card on 375 x 667
NOT reproduced at default text size. Level 140 (3 goals: 1 / 5 / 1) and level 300 (3 goals: 15 / 3 / 6) both fit inside the cream card at 375. The last number ("6") ends about 4 to 5 pt inside the card's right edge, so there is almost no room to spare. Card width at 375 is about 237 pt (375 − 56 pause − 66 mayor − 4 − 4 − 8). The worst case, three two-digit counts, needs about 255 pt and depends on `minimumScaleFactor(0.7)` shrinking the numbers. With Dynamic Type (`big` up to 1.3) it would very likely overflow. That case was NOT TESTED: there is no capture with large text or with three two-digit goals.

## Table

| size | file | ok/bug ids | note |
|---|---|---|---|
| 375 | home.png | S-C02 (no 390 street to compare) | Street matches the mockup. The cat covers the "25" plot label, but the mockup does the same. Tab bar, Level 24, Classic and Daily all fit. |
| 375 | map.png | S-C02 | Same file as home.png (identical md5); the street is the map |
| 375 | level-001.png | S-C01 | Level tag and stars cut at the top; board 43 pt cells, fine |
| 375 | level-140.png | S-C01, S-C03 | 3 goals fit; tray piece pokes out; badges on the tray |
| 375 | level-300.png | S-C01 | 3 goals fit with about 5 pt to spare |
| 375 | win.png | S-C04 | Card about 7 pt from the bottom edge |
| 375 | fail.png | S-C01 (behind the dim layer) | "Lights out" card OK, buttons in view |
| 375 | shop.png | S-C07 | Free coins row below the fold |
| 375 | subscription.png | S-C06 | All purchase info and legal links fit; mayor hidden |
| 375 | settings.png | S-C05 | Doubled sign; Language and Ad choices rows missing at every size (not size-specific; see the 30_settings mockup) |
| 440 | home.png | S-C02 | Blank capture: NOT TESTED |
| 440 | map.png | S-C02 | Blank capture (identical to home.png): NOT TESTED |
| 440 | level-001.png | S-C02 | Blank capture: NOT TESTED |
| 440 | level-140.png | ok | Board 51 pt cells, tray roomy, top bar clear of the Dynamic Island, banner above the home indicator |
| 440 | level-300.png | ok | Same as level-140 |
| 440 | win.png | ok | Card clears the home indicator |
| 440 | fail.png | ok | |
| 440 | shop.png | ok | Free coins and Window lights in view |
| 440 | subscription.png | ok | Some empty space under the links; acceptable |
| 440 | settings.png | ok | Street visible behind the sheet looks normal |
