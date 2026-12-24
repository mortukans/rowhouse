# R02 screen check (stills only)

Build: commit 3b9c08b, Mac mini, iOS 27.3 simulators, Debug, `-preview` router (Scripts/review-shots.txt).
New: scratchpad `r02-s/x/screens/{390,375,440}/` (109 files). Old: `review-R01-originals/screens/` (same names). Mockups: `handoff/06_SCREENS/`.
Method: old vs new pixel diff for all 109 files, then old | new | mockup side by side for each changed file, with zoomed crops where needed.

**Read this first:** most play-screen captures in R02 cannot be judged (see regression 1 and 2). Every fix that lives on a card over the board (win, lost, revive, classic over, pause, helper, twist) is **NOT VISIBLE** this round. The reason is the captures, not proof that the fix is missing.

| ID | Result | Proof file(s) | Note |
|---|---|---|---|
| R01-03 hollow words | NOT VISIBLE IN CAPTURES | 390/14_street_party.png | No still has "+164", "Double" or "Lights on". The 390/14_street_party board is empty (regression 1). The "One color, five times the points" line under the Street Party sign is clean and solid; in R01 it had the heavy rim. Check this in a video. |
| R01-04 combo sign | NOT VISIBLE IN CAPTURES | none | No still has a "Combo xN" sign. |
| B-012 SE top tags | PASS | 375/level-140.png, 375/level-001.png, 375/level-300.png | The "Level N" tag and the stars tag are now whole. In R01 the top of the level tag was cut off. |
| B-013 SE tray and badges | PASS | 375/level-140.png | The 4-high piece now sits inside its slot, about 6 pt from the top and about 10 pt from the bottom. In R01 it touched the top. The helper number badges now sit below the tray's rounded bottom; in R01 they overlapped it by about 7 pt. |
| B-014 all-done street | PASS (390) | 390/state-street-all-done.png | The button now says "Play Classic" with "All 300 houses are built" (in R01: "Level 300 / Hard"). It fits at 390. **Not captured at 375:** the key set has no all-done street, so the reviewer's 375 check is still open. |
| B-015 landmark text on level 300 win | NOT VISIBLE IN CAPTURES | 390/popup-win-level-300.png | The win card is not drawn (regression 2). |
| B-016 three goals (default text) | PASS | 375/level-300.png, 375/level-140.png | Three full numbers at 375 (15 / 3 / 6 and 1 / 5 / 1), nothing cut. Larger Dynamic Type was not captured. |
| B-022 HUD stars at exact par | NOT VISIBLE IN CAPTURES | none | No capture is at exactly the par drop. The HUD star meter looks the same as in R01. |
| B-027 | N/A | none | No still for this one; it needs a tap from the Street. |
| B-030 number format | PASS | 390/16_classic.png, 390/15_night.png, 390/state-classic-late.png, 390/state-night-seed-5.png | The HUD now shows "6,892", "11,703", "20,810" and "Best 18,420" with a comma. In R01 it used a space. Matches the mockup and the cards. |
| B-031 no room / classic over vs badges | NOT VISIBLE IN CAPTURES | 390/20_revive_offer.png, 390/23_classic_over.png | Neither card is drawn (regression 2). |
| B-032 shop | PASS | 390/27_shop.png, 375/shop.png, 440/shop.png | 390: the "Window lights" title and subtitle show, and a sliver (about 3 pt) of the card tops shows above the tab bar. That is just enough. 375: "Free coins" is now fully visible. The pass card is more compact and close to the mockup. 440 is fine. |
| B-033 pass header | **FAIL (partly fixed)** | 390/28_pass_year.png, 390/29_pass_month.png, 375/subscription.png, 440/subscription.png | Fixed: the mayor now stands on the sign, whole, with the feet visible. The SE close button moved down about 10 pt. **Still wrong:** the red balloon is still half hidden behind the left end of the "No-Ads Pass" sign at all three sizes. The fix list says to move it to the left edge at lantern height if it still sits behind the sign. Mockup 28_pass_year shows it at the left under the lanterns, next to the moon. |
| B-035 SE win card | NOT VISIBLE IN CAPTURES | 375/win.png | No win card on screen. The board shows instead (regression 2). |
| B-036 SE settings sign | PASS | 375/settings.png (also 390/30_settings.png, 440/settings.png) | One sign only. The "Cobble Lane" sign and progress bar are hidden while Settings is open. Note: the mockup layers Settings on top of the street sign instead, but the bug (two signs) is gone. |
| B-056 classic result coins box | NOT VISIBLE IN CAPTURES | 390/23_classic_over.png, 390/popup-classic-over-*.png | The result card is not drawn (regression 2). |
| B-057 settings reminder row | PASS | 390/30_settings.png, 375/settings.png, 440/settings.png, 390/state-settings-no-coins.png | The new "Daily reminder" row (off) shows. It fits at 375 and the card ends above the tab bar. |
| (changed) B-049 Restore label | PASS | 390/30_settings.png | The full-width button now says "Restore purchases". |
| (changed) Settings at 390/440 | OK | 390/30_settings.png | The card moved up because the street sign is hidden. No overlap. |

Counts: **PASS 9** (B-012, B-013, B-014 at 390, B-016, B-030, B-032, B-036, B-057, B-049 label) / **FAIL 1** (B-033 balloon) / **NOT VISIBLE 7** (R01-03, R01-04, B-015, B-022, B-031, B-035, B-056; B-014 at 375 is also not captured) / **N/A 1** (B-027). The Settings layout change is fine and is not counted.

## Regressions (new in R02 captures)

1. **The board stops building on 390 and 440. The grid stays almost empty and the tray pieces stay tiny, frozen mid-animation, even after the 12 s wait.** In R01 the same arguments gave full boards.
   - 390: 07_play_cobble, 08_play_canal, 09_play_snow, 10_play_market, 11_play_harbour, 12_play_old_town, 13_drag_preview, 14_street_party, 15_night, 16_classic, 17_twist_card, 18_helper_sheet, 19_pause, 20_revive_offer, 21_lost, 22_win, 23_classic_over, level-001, level-002(-rule), level-006(-rule), level-010, level-016(-rule), level-031(-rule), level-051(-rule), level-060, level-101(-rule), level-140, level-151(-rule), level-201(-rule), level-240, level-251, level-290, level-300, popup-classic-over-seed-5, popup-classic-over-short, popup-helper-crane-level-140, popup-lost-level-001, popup-lost-level-240, popup-pause-level-300, popup-revive-level-240, popup-win-1-star, popup-win-2-stars, popup-win-level-001, popup-win-level-300, state-drag-level-140, state-night-seed-5, state-party-level-151, state-classic-late.
   - 440: level-001, level-140, level-300, win, fail.
   - 375 is NOT affected: level-001, level-140, level-300, win and fail all show full boards. 390/state-classic-fresh (0 moves) also looks normal.
2. **No play overlay appears in any capture at any size.** This covers the twist card, helper sheet, pause, No room left, Lights out, win, Classic over and the level-151 rule card. The street-level sheets (level card, gift, resident card, Settings, pass) still appear.
   - Files: every 390 file in the list above whose name says twist, rule, helper, pause, revive, lost, win or classic-over, plus 375/win.png, 375/fail.png, 440/win.png and 440/fail.png.
   - In 375/win.png and 375/fail.png the banner is hidden, which happens while a card is open (R01-05), yet no card is drawn. So the overlay state looks set but the card is not on screen. In 440/win.png, 440/fail.png and all 390 files the banner is still shown.
   - Possible cause (not proven): `startPreview()` waits 3.5 s and then sets the overlay. If the main thread or the scene is stuck, as regression 1 suggests, the card never shows. Candidates changed in this round: the R01-07 font registration off the main thread (`RowhouseApp.makeServices`) and the scene pause and first-draw logic (`RowhouseBoardScene.applyPause` / `RowhouseSceneView`).
   - **This needs a check on a real run before R02 can be signed off.** It may be a real hang in play, or it may only affect the preview captures.
3. **Minor, expected:** a home indicator line now shows at the bottom of many 390 captures, for example popup-level-card-*, popup-daily-gift-no-coins and popup-resident-card-new-player. Nothing else changed in those files.

No other changes. These are pixel-identical to R01: 05_street, 06_level_card, 24_daily, 25_residents, 26_resident_card, 31_daily_gift, 32_ad_placeholder, state-street-* (except all-done), state-residents-*, popup-level-card-hard-010, and 375/440 home.png and map.png. The splash and onboarding 1–3 differ only by animation phase.
