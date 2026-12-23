# Rowhouse R01: bugs seen in the 32 package-named captures (draft A)

Scope: `review-R01/screens/390/01_*.png` … `32_*.png` (iPhone 16e sim, iOS 27.3, Debug build, git a6eea3e, `-preview` launch args from `app/Scripts/review-shots.txt`; the capture script puts `-preview` in front). I opened every capture and its mockup with the same name in `handoff/06_SCREENS/`. I checked them against `handoff/02_DESIGN/SCREENS.md`, `GAME-DESIGN.md` and `strings.en.json`. I read `app/Game/App/PreviewRouter.swift` and `app/Scripts/review-capture.sh` so I could tell preview-router side effects apart from app bugs. No app code was changed.

**What checks out:** every visible text on screens 07–32 matches `strings.en.json` word for word. That covers the level/Classic tags, goal icons, "Something new / Snowy houses need two goes…", "Crane / Lifts away a 3 by 3 patch…", the pause rows, "No room left / Mayor Mittens can move a 4 by 4 patch…", "So close. Still needed:", "Lights out / The street is full.", "Moved in / House 24 joins Cobble Lane", "New best score", Daily, Residents, Otto's line, Shop, Pass benefits and terms, the gift texts and the advert placeholder. Board cells are 45 pt at 390 pt, as `SCREENS.md` asks. Each world has its own backdrop: Cobble balloon and trees, Canal boat and water, Snow Hill pines, Market stalls and bunting, Harbour lighthouse, Old Town paper lanterns. Win coins are 35 (20 + 5 × 3) and Classic coins are +57 for 14,248, the same as the mockups. The Daily grid starts on Tuesday 1 December 2026 in a Monday-first week.

**Preview data, not bugs:** board contents, goal counts, the star countdown, lit bulbs and tray pieces differ from the mockups because the router plays N planner moves on the real level. The mockups use other boards: 14 is level 164 in the mockup and level 23 in the app, and 16 uses the canal backdrop in the mockup. Classic "Best 18 420" is the router's `best: 18_420`. Daily shows today (23) because the router uses the real date. Shop and pass prices are App Store **sandbox USD** prices ($6.99 / $1.99 / $3.99 / $8.99 / $17.99 / $3.99). They are not the € design prices and not `Products.storekit` (7.99 / 1.99 / 4.99 / 9.99 / 19.99 / 3.99), so the run did not use the local StoreKit file. "Save 62 %" is correct for those prices.

Totals: **P1 1 · P2 1 · P3 6 (8 entries)**. Of these, S-A01, S-A02 and S-A08 are capture or debug-tool problems. It is possible that S-A01 and S-A02 also show a real app problem.

---

## S-A01 | P1 | The first six captures are blank: splash, onboarding 1–3, Street and level card cannot be reviewed
Where: 390 × 844 (iPhone 16e sim). The same happens on 440 × 956: `screens/440/home.png`, `map.png` and `level-001.png` are the same 86 KB blank image.
Steps (launch args): fresh boot and install (script warm-up: `-preview -screen street`, 25 s, terminate), then one launch per picture with a 6 s wait:
1. `-preview -screen splash`
2. `-preview -screen onboarding1` / `onboarding2` / `onboarding3`
3. `-preview -screen street -level 24 -coins 640`
4. `-preview -screen levelcard -level 23`
Expected: SCREENS 01–06: the splash with logo, "Block Puzzle", the waving mayor, eight houses and "Lighting the lamps" (at most 1.5 s); the onboarding board with the mayor's speech, "Step 1 of 3" and Skip; the Street home; the level card.
Actual: 01 is pure black with only the status bar, so the process had not drawn its first frame after 6 s. 02–06 are the same flat plum image (`RH.bg`) with the status bar and no content (md5 bc879ba0… for all five). From 07 on, every capture is drawn. Later Street-based screens that also wait 6 s (24, 25, 27, 30, 31) are fine.
How often: in this run, always for the first 6 launches on the 390 sim and the first 3 on the 440 sim. The 375 sim was not affected.
Proof: screens/390/01_splash.png, 02_onboarding_1.png, 03_onboarding_2.png, 04_onboarding_3.png, 05_street.png, 06_level_card.png (and screens/440/home.png)
Likely cause: UNKNOWN. The most likely cause is capture timing: `app/Scripts/review-capture.sh` `boot_sim` (a 25 s warm-up is not enough on the shared Mac mini) and `shoot` (6 s wait for these screens). The plum frame is `RowhouseShell.body` (`RH.bg.ignoresSafeArea()`) with `screen` not yet drawn, so a slow first frame on cold start cannot be ruled out. `capture.txt` also reports `crash files: 1`, which is not in the zip. Re-capture with a longer wait, and measure start time in `performance.txt`.
Found by: developer

## S-A02 | P2 | Drag preview: the held piece covers its own ghost and the houses next to it
Where: Play, level 23, 390 × 844 (picture 13, "the most important picture of all")
Steps (launch args): `-preview -screen drag -level 23 -moves 6`
Expected: SCREENS 13 / mockup: the piece floats about one cell above the finger. Under it, the ghost with a white outline stays clearly visible, and the line that would clear is lit and framed.
Actual: the lit column frame (column 3) is right. But the lifted T-piece sits only about 0.4 cell above its ghost. It is drawn over the two-storey house in column 2 and the house in column 3, row 6. The ghost (row 8) is almost hidden under the piece and its shadow, and its white outline can hardly be seen. The picture reads as a pile of overlapping houses, not "piece in the air, drops here".
How often: always (this capture)
Proof: screens/390/13_drag_preview.png (compare handoff/06_SCREENS/13_drag_preview.png)
Likely cause: `app/Game/Board/RowhouseBoardScene.swift` `previewLift`: `let lift = (cell * 0.42).rounded()` plus `softShadow(... drop: lift * 0.7 + 6)`. This code is DEBUG-only staging. The real finger-drag offset ("Lift houses high above my finger" is on in 30) is NOT TESTED by any still picture and needs a video check.
Found by: developer

## S-A03 | P3 | Score and best score on the play screen use a space as thousands separator, other screens use a comma
Where: Play HUD in Classic and night (score and "Best" tag), 390 × 844
Steps (launch args): `-preview -screen classicover -seed 77 -moves 40` (also `-screen classic -seed 77 -moves 21`, `-screen night -seed 77 -moves 24`)
Expected: "14,248" and "Best 14,248" everywhere (mockups 15, 16, 23; `PlayNumber.grouped` says "English grouping, as in the design").
Actual: the HUD shows "14 248" and "Best 14 248", and on the same screen the result card shows "14,248" and "Best 14,248". Picture 16 shows "6 892" / "Best 18 420" and picture 15 shows "11 703". The Street "Best 12,430" uses a comma.
How often: always (on a device whose region groups with a space)
Proof: screens/390/23_classic_over.png, 16_classic.png, 15_night.png
Likely cause: `app/Game/Board/RowhouseBoardScene+Effects.swift` `BoardWords.number` (NumberFormatter with the device locale), used by `app/Game/Board/BoardHUD.swift` (score line ~197, best tag ~214). `PlayNumber.grouped` and `MetaKit` force en_US with ",".
Found by: developer

## S-A04 | P3 | "No room left" and Classic result cards cover half of the helper badges
Where: Play overlays, 390 × 844
Steps (launch args): `-preview -screen revive -level 23 -moves 6`; `-preview -screen classicover -seed 77 -moves 40`
Expected: mockups 20 and 23: the card ends above the helper row, so the helper buttons and their count badges stay whole under the dim layer.
Actual: the card's bottom edge cuts through the helper count badges. In 20 the tops of "3", "2", "2" stick out under the card. In 23 half a badge "2" shows at the bottom right corner of the card. The result looks clipped.
How often: always
Proof: screens/390/20_revive_offer.png, 23_classic_over.png
Likely cause: card height/offset in `app/Game/Screens/Play/ReviveSheet.swift` and `ClassicOverScreen.swift` (the cards are taller than the mockups'). Exact line UNKNOWN.
Found by: developer

## S-A05 | P3 | Shop: text wraps more than the design, and "Window lights" is half-hidden behind the tab bar
Where: Shop tab, first screen without scrolling, 390 × 844
Steps (launch args): `-preview -screen shop`
Expected: mockup 27: "No forced ads, daily hints and coins" on 2 lines and the Remove-ads subtitle on 2 short lines. The coin packs, Free coins, then the "Window lights" title, its subtitle "Change the glow of every window" and the first row of skins are visible above the tab bar.
Actual: the pass subtitle wraps to 3 lines ("No forced ads, / daily hints and / coins") because the text column is narrow next to "See the pass". Each card is taller, so everything moves down about 60 pt. The "Window lights" title is cut through the middle by the tab bar. Its subtitle and the skins cannot be seen until you scroll. The lights look missing.
How often: always
Proof: screens/390/27_shop.png
Likely cause: `app/Game/Screens/Meta/RHShopScreen.swift`: pass card text width and font size, and card heights. Exact line UNKNOWN.
Found by: developer

## S-A06 | P3 | Pass paywall header: balloon stuck behind the sign, mayor cut off at the waist
Where: No-Ads Pass, yearly and monthly, 390 × 844
Steps (launch args): `-preview -screen pass`; `-preview -screen passmonth`
Expected: mockups 28/29: the mayor stands whole above the "No-Ads Pass" sign, and the balloon floats free on the left.
Actual: the sign covers the mayor's lower body (no feet). The red-and-white balloon is a half circle peeking out from behind the left end of the sign. The whole header sits about 50 pt higher than the mockup, so the bulb string runs through the mayor's hat.
How often: always
Proof: screens/390/28_pass_year.png, 29_pass_month.png
Likely cause: header layout in `app/Game/Screens/Meta/PassScreen.swift` (z-order and offset of the balloon, mayor and sign). Exact line UNKNOWN.
Found by: developer

## S-A07 | P3 | Settings has no "Language" row and no "Ad choices" button
Where: Settings sheet (gear on the Street), 390 × 844
Steps (launch args): `-preview -screen settings`
Expected: SCREENS 30 / mockup: Sound, Music, Vibration, Lift houses…, **Language – English**, then How to play, Help and contact, Privacy, **Ad choices**, Terms, Restore. "Ad choices opens Google's form again."
Actual: no Language row, and five buttons with no Ad choices (How to play, Help and contact, Privacy, Terms, then Restore across the full width).
How often: always in this capture
Proof: screens/390/30_settings.png
Likely cause: done on purpose in `app/Game/App/RowhouseSettingsSheet.swift`: "no Language row while the game is English only", and Ad choices is shown only when `ConsentManager.needsPrivacyRow` is true. This sim was in a non-EEA region with mock ads. The Language change must be listed in HANDOFF §5. The EEA case (Ad choices visible and working) is NOT TESTED.
Found by: developer

## S-A08 | P3 | Debug banner stand-in does not look like the design's banner placeholder
Where: Play screens and play overlays (07–21, 23), 390 × 844
Steps (launch args): for example `-preview -screen play -level 23 -moves 8`
Expected: mockups: a 50 pt light strip with an "Advert" tag and "Banner ad space" in the game font, with the play background under it in the home-indicator area (GAME-DESIGN: banner 50 pt, at least 12 pt above it).
Actual: a plain grey block (60 pt plus the home-indicator area down to the screen edge) with "Banner ad here" in the system font and no "Advert" tag.
How often: always (DEBUG/mock ads only)
Proof: screens/390/07_play_cobble.png (same in 08–21, 23)
Likely cause: `app/GameKitLite/Sources/Ads/MockAdsManager.swift` `makeBanner` / `bannerHeight` (returns 60). The real AdMob banner is NOT TESTED in these pictures.
Found by: developer

---

## Table: the 32 package screens

| screen | matches_reference | bug ids | note |
|---|---|---|---|
| 01_splash | no | S-A01 | Pure black capture. Splash not reviewable |
| 02_onboarding_1 | no | S-A01 | Flat plum, no content |
| 03_onboarding_2 | no | S-A01 | Same blank image as 02 |
| 04_onboarding_3 | no | S-A01 | Same blank image as 02 |
| 05_street | no | S-A01 | Same blank image as 02. Street home not reviewable in the main set (it can be seen behind 30/31) |
| 06_level_card | no | S-A01 | Same blank image as 02 |
| 07_play_cobble | small differences | S-A08 | Layout and texts right. Board, goal 3 vs 6, star count 12 vs 16, 4 lit bulbs and a 1-piece tray are preview data (8 moves) |
| 08_play_canal | small differences | S-A08 | Letters and cats goals right. A house stands on the second mailbox (badge on the house). Preview data |
| 09_play_snow | small differences | S-A08 | Snowy houses, lanterns and pines right. Counts are preview data |
| 10_play_market | yes | S-A08 | Almost the same board as the mockup. Tray differs (preview data) |
| 11_play_harbour | yes | S-A08 | Lighthouse, snow and party goals right. Tray differs (preview data) |
| 12_play_old_town | yes | S-A08 | Board almost the same as the mockup, including the lamp post and mailboxes |
| 13_drag_preview | no | S-A02, S-A08 | Lit column frame right. Lifted piece covers the ghost and nearby houses. Level 23 vs mockup's 24 (launch args) |
| 14_street_party | small differences | S-A08 | Sign, subtitle, bunting, confetti and happy mayor right. No flying coins (the router holds the sign without a real party). Mockup is level 164 |
| 15_night | small differences | S-A03, S-A08 | Dark sky, all bulbs lit, x2 right. No lamp post in the tray: preview data (`PreviewRouter.classic` sets `night = 1` without a new deal). Space separator in "11 703" |
| 16_classic | small differences | S-A03, S-A08 | "6 892" / "Best 18 420" use spaces. Best value is the router's. All three tray pieces are pink (35 % party bias, seed 77). Not called a bug |
| 17_twist_card | yes | S-A08 | Text and art match |
| 18_helper_sheet | yes | S-A08 | Matches. The crane badge shows 2 behind the "helper is empty" sheet, because the router seeds crane 2 (the mockup also shows 2) |
| 19_pause | yes | S-A08 | Matches |
| 20_revive_offer | small differences | S-A04, S-A08 | Texts and buttons right. Card covers the helper badges. Tray nearly empty (preview data, not a real lost board) |
| 21_lost | yes | S-A08 | Matches. "The street is full" over a half-empty board is the same in the mockup (preview data) |
| 22_win | small differences | — | Texts, 3 stars, plot 22–25 strip, crane site and coins 35 right. Plot 24 shows 3 small stars (mockup 1, launch args `-stars 3`). The mayor partly covers the plot 26 tag |
| 23_classic_over | small differences | S-A03, S-A04, S-A08 | Card right. The HUD behind it shows "14 248" while the card shows "14,248" |
| 24_daily | small differences | — | Today = 23 (real date) vs mockup 22. Lit windows follow the router's day list. Layout matches |
| 25_residents | yes | — | Matches (4 of 12, lock levels 32/45/60/80/105) |
| 26_resident_card | yes | — | Matches. Otto's line wraps to 2 lines (larger font) |
| 27_shop | small differences | S-A05 | Sandbox USD prices, not the € design or `Products.storekit` (environment). Pass subtitle wraps to 3 lines, and "Window lights" is cut by the tab bar |
| 28_pass_year | small differences | S-A06 | Benefits, terms, Restore/Terms/Privacy and close button present. $17.99 / Save 62 % are sandbox prices. Header layout off |
| 29_pass_month | small differences | S-A06 | "Subscribe" and the monthly terms are right. Same header problem |
| 30_settings | no | S-A07 | No Language row and no Ad choices (on purpose / consent-dependent). Rest matches |
| 31_daily_gift | yes | — | Matches (texts, gift, 50/100) |
| 32_ad_placeholder | yes | — | Matches, with the extra "Reward after the ad" line for the rewarded version (`ad.reward`) |
