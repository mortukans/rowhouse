# Rowhouse R01: bugs seen in the 390 x 844 extra captures (draft B)

Scope: the 57 files `review-R01/screens/390/level-*`, `popup-*`, `state-*` (iPhone 16e sim, iOS 27.3, Debug, `-preview` launch args from `app/Scripts/review-shots.txt`). I opened every file. I compared each with `handoff/04_LEVELS/levels.json` (level number, world, twist, goals, par), `handoff/02_DESIGN/GAME-DESIGN.md`, `SCREENS.md` and `strings.en.json`, the prototype (`handoff/03_PLAYABLE_PROTOTYPE/src/ui.js`) and the mockups in `handoff/06_SCREENS` (05, 14, 15, 17, 18, 21, 22, 23). I read `app/Game/App/PreviewRouter.swift` so I could tell router side effects from real bugs.

**What checks out in all captures:** level numbers, worlds (Cobble Lane 1-50 peach dusk and balloon, Canal Side water and boat, Snow Hill pines, Market Square stalls and bunting, Harbour Row lighthouse and night, Old Town Lights paper lanterns and light strings), the rule card for each twist (2 cat, 6 lantern, 16 colour, 31 mail, 51 tree, 101 snow, 151 party, 201 night; texts match `strings.en.json` word for word), goal types and starting counts for every level against levels.json, colour goal icons, the star countdown (`par[0]` minus pieces placed, the same as the prototype), the red tag on every 10th level, win coins (20 + 5 per star), Classic coins (score / 250, 5 to 60), mailbox and envelope positions with their letter counts (levels 60 and 300), cats and park trees on the right cells (trees are drawn as a tree or a fountain), the night look (lit windows, x2 badge, lamp post in the tray) on levels 240 and 290, and the resident unlock levels (3, 8, 14, 22, 32, 45, 60, 80, 105, ...).

Goal progress after N planner moves often looks large (for example level 140: 6 of 7 snow and 5 of 6 cats in 4 moves). The cells and counters agree with each other, so I did **not** count this as a bug. I did not re-simulate it.

Totals: **real app bugs P1 0 · P2 2 · P3 3. Capture or preview-router artefacts: 8 (all P3)**. **13 entries in all.**
In the table, 36 of the 57 files show what their name says, 16 do not, and 5 only partly.

---

## Real app bugs

## S-B01 | P2 | After all 300 levels the Street still offers "Level 300 / Hard" as if it were new
Where: Street (home) after level 300 is won, 390 x 844
Steps (launch args): `-preview -screen street -level 301`
Expected: GAME-DESIGN §"After level 300": Classic and Daily go on for ever, and all levels can be replayed for stars. The home button should show that the street is finished (for example replay, Classic, or "all done"). It should not look like the next new level.
Actual: "50 of 50 houses built" and the clock tower stand on plot 300, but the big red button still says "▶ Level 300 / Hard". Tapping it replays 300.
How often: always
Proof: screens/390/state-street-all-done.png (compare with state-street-level-300.png: the button looks the same)
Likely cause: `app/Game/Screens/Street/StreetScreen.swift`: `playLevel` = `min(plotCount, currentLevel)` and `isHard`, with no state for "finished" (same root as C-025 in BUGS-code.md).
Found by: developer

## S-B02 | P2 | Landmark wins after level 70 (for example level 300) do not say "New landmark"
Where: Win screen, every 10th level from 80 to 300
Steps (launch args): `-preview -screen win -level 300 -stars 3`
Expected: Prototype `ui.js` win (`h.mark ? T('win.landmark')`) and GAME-DESIGN: "Landmarks stand on every 10th plot and repeat in a cycle of seven." The win for a landmark plot shows "New landmark: <name>" (`win.landmark`). On level 300 that is the clock tower, which the new building on the win screen and the Street both show.
Actual: "Hard street done … House 300 joins Old Town Lights". There is no landmark line. The last level of the game gets no special message.
How often: always, for levels 80, 90 … 300 (only 10 to 70 match a landmark)
Proof: screens/390/popup-win-level-300.png, state-street-all-done.png (the clock tower is drawn on plot 300)
Likely cause: `app/Game/Screens/Meta/TownFolk.swift` `RHTown.landmarks` (`builtAtLevel: (offset + 1) * 10` makes only 7 plots, 10 to 70) together with `app/Game/App/RowhousePlayScreen.swift` `unlockFor(level:)`, which looks for an exact `builtAtLevel` match.
Found by: developer

## S-B03 | P3 | Scores are written two ways: "6 536" in the play header, "6,536" in cards
Where: Classic header (score and "Best" tag), night Classic. The Street, the Classic result card and the design all use a comma.
Steps (launch args): `-preview -screen classicover -seed 5 -moves 60` (or `-screen classic -seed 77 -moves 60`)
Expected: The design uses "8,640" and "Best 12,430" (15_night, 23_classic_over). The Street shows "Best 12,430".
Actual: The header shows "6 536" and "Best 6 536", while the card below shows "6,536" and "Best 6,536". Other headers show "Best 18 420", "20 810" and "2 745".
How often: always on this simulator locale
Proof: screens/390/popup-classic-over-seed-5.png, state-classic-late.png, state-classic-fresh.png, state-night-seed-5.png
Likely cause: `app/Game/Board/RowhouseBoardScene+Effects.swift` `BoardWords.number`, which uses the locale's grouping separator. `MetaKit.swift`, `PlayParts.swift` and `RowhouseStreet.swift` set `groupingSeparator = ","`.
Found by: developer

## S-B04 | P3 | Shop and pass prices in the captures do not match Products.storekit or MONETIZATION.md
Where: Shop, No-Ads Pass (yearly)
Steps (launch args): `-preview -screen shop -coins 0`, `-preview -screen pass -coins 0`
Expected: MONETIZATION.md and `app/Products.storekit`: yearly 19.99, monthly 3.99, Remove Ads 7.99, packs 1.99 / 4.99 / 9.99. `strings.en.json` gives "Save 58%" and "€1.67 a month".
Actual: The captures show yearly $17.99, monthly $3.99, Remove Ads $6.99 and packs $1.99 / $3.99 / $8.99, with "Save 62%" and "$1.50 a month". The currency is $, but the storekit storefront is IRL.
How often: always in these captures
Proof: screens/390/state-pass-year-no-coins.png, state-shop-no-coins.png, state-shop-rich.png
Likely cause: UNKNOWN. Most likely the scheme's StoreKit configuration or storefront (prices are converted, or a different `.storekit` is used), not app code. Check that the review build's scheme uses `app/Products.storekit`. It may not be a bug in the real App Store build.
Found by: developer

## S-B05 | P3 | Settings has no "Language" and no "Ad choices" row
Where: Settings sheet
Steps (launch args): `-preview -screen settings -coins 0`
Expected: SCREENS.md 30_settings lists Sound, Music, Vibration, Lift houses high, Language, How to play, Help, Privacy, **Ad choices**, Terms, Restore. "Ad choices opens Google's form again."
Actual: There is no Language row and no Ad choices row. Everything else is there, plus "Version 1.0".
How often: always on this simulator
Proof: screens/390/state-settings-no-coins.png
Likely cause: on purpose, per `app/Game/App/RowhouseSettingsSheet.swift` (Language hidden while the game is English only; Ad choices hidden when `ConsentManager.needsPrivacyRow` is false). NOT TESTED for a user in the EEA. Confirm the row appears there, because GDPR needs a way to change consent.
Found by: developer

---

## Capture and preview-router artefacts (the file does not show what its name says)

## S-B06 | P3 | `-screen play` on a rule level shows the rule card over the board, also "a few moves in"
Where: level-002, level-006, level-016, level-031 (4 moves in) and the first-of-world shots level-051, level-101, level-151, level-201
Steps (launch args): `-preview -screen play -level 2 -moves 4` (likewise for 6, 16, 31, 51, 101, 151, 201)
Expected: The board of that level after N moves, like the other level-* shots. The script comment expects the card only for 51, 101, 151 and 201, and says nothing about 2, 6, 16 and 31.
Actual: The "Something new" card covers the middle of the board in all 8 files. They are almost the same as the matching `-rule` shots. Only the counters and tray differ.
How often: always
Proof: screens/390/level-002.png, level-006.png, level-016.png, level-031.png, level-051.png, level-101.png, level-151.png, level-201.png
Likely cause: `app/Game/App/PreviewRouter.swift` `makeLaunch` case "play" calls `journey` without `seenTwist`. Capture again with the twist marked seen (or a `-seen` arg). In the real game the card shows only before the first move, so this is not a game bug.
Found by: developer

## S-B07 | P3 | Street Party capture on level 151 is hidden behind the rule card
Where: state-party-level-151
Steps (launch args): `-preview -screen party -level 151 -moves 5`
Expected: The red "Street Party" sign, bunting and confetti, as in 06_SCREENS/14_street_party.
Actual: Bunting and confetti show at the top, but the rule card covers the board and the sign. The goal still says party 1 (the sign is only cosmetic in the router).
How often: always
Proof: screens/390/state-party-level-151.png
Likely cause: `PreviewRouter.swift` case "party", the same as S-B06 (twist not marked seen).
Found by: developer

## S-B08 | P3 | Night capture has no lamp post in the tray
Where: state-night-seed-5 (and probably 15_night)
Steps (launch args): `-preview -screen night -seed 5 -moves 30`
Expected: GAME-DESIGN §night round: "a lamp post takes a random third slot". 06_SCREENS/15_night shows one. Levels 240 and 290 in this set show it correctly.
Actual: Night look and x2 badge, but the tray holds three ordinary pieces.
How often: always
Proof: screens/390/state-night-seed-5.png (compare level-240.png and level-290.png, which have the lamp post)
Likely cause: `PreviewRouter.swift` `classic(isNight:)` sets `state.night = 1` on a tray that was dealt by day. Not a game bug.
Found by: developer

## S-B09 | P3 | Win at 1 or 2 stars shows "Houses placed 19", which is the 3-star figure
Where: popup-win-1-star, popup-win-2-stars (level 24, par [19, 22])
Steps (launch args): `-preview -screen win -level 24 -stars 1`
Expected: For 1 star, 22 or more houses placed. For 2 stars, 19 to 21.
Actual: "Houses placed 19" in both. Stars and coins (25 and 30) are right.
How often: always
Proof: screens/390/popup-win-1-star.png, popup-win-2-stars.png
Likely cause: `PreviewRouter.swift` case "win": `houses = par.first` for every star count.
Found by: developer

## S-B10 | P3 | Resident card for a "new player" shows Otto unlocked while 0 of 12 have moved in
Where: popup-resident-card-new-player
Steps (launch args): `-preview -screen residentcard -level 1`
Expected: Real app: tapping a locked window shows the toast "Moves in at level 8" (`ResidentsScreen.swift:110`), not the card.
Actual: The full Otto card ("Bakes at four…") over "0 of 12 have moved in".
How often: always
Proof: screens/390/popup-resident-card-new-player.png
Likely cause: `PreviewRouter.swift` case "residentcard" always opens `RHTown.residents[1]`.
Found by: developer

## S-B11 | P3 | Level card for locked level 30 offers "Play"
Where: popup-level-card-later-030
Steps (launch args): `-preview -screen levelcard -level 30`
Expected: Only finished levels and the current level open a card (SCREENS.md 06, `StreetScreen.swift:140` `if id <= model.currentLevel`).
Actual: The level 30 card (empty stars, cat 7, pink 20) has a "Play" button while the current level is 24.
How often: always
Proof: screens/390/popup-level-card-later-030.png
Likely cause: `PreviewRouter.swift` case "levelcard" builds the card for any number. `LevelCardSheet` has no locked state, but the real Street never opens one, so this is not a game bug.
Found by: developer

## S-B12 | P3 | Forced end sheets do not match the board under them
Where: popup-lost-level-001, popup-lost-level-240, popup-revive-level-240, popup-classic-over-short, popup-classic-over-seed-5
Steps (launch args): `-preview -screen lost -level 1 -moves 6`, `-preview -screen classicover -seed 77 -moves 10`
Expected: "The street is full" over a full board. "Good night, town" (`over.title`) unless the score is a new best.
Actual: "Lights out / The street is full" over a level 1 board that is mostly empty. Every Classic result says "New best score" with best = score, because the router sets best 0 and `isNewBest = true`. The "Good night, town" variant was never captured.
How often: always
Proof: screens/390/popup-lost-level-001.png, popup-classic-over-short.png, popup-classic-over-seed-5.png
Likely cause: `PreviewRouter.swift` cases "lost" and "classicover", and `RowhousePlayScreen` `.classicOver` (`isNewBest = true`).
Found by: developer

## S-B13 | P3 | Preview save makes the "new player" and early-level captures unrepresentative
Where: state-street-new-player, level-001, level-002, level-006 and level-010 (banner), popup-helper-crane-level-140
Steps (launch args): `-preview -screen street -level 1 -coins 0`, `-preview -screen play -level 1 -moves 2`, `-preview -screen helper -level 140 -moves 3`
Expected: A new player starts with 150 coins, no Classic best and no Daily streak. The banner is hidden before level 6 (only its space is kept). "Helper is empty" opens when a helper is at 0.
Actual: The new-player Street shows "Classic Best 12,430" and "3 day streak" (coins are 0 because of `-coins 0`). Every level 1 to 5 play shot shows "Banner ad here", because the router saves 23 or more levels as done. The crane "empty" sheet opens with the crane badge at 2 (the 06_SCREENS/18 mockup has the same badge).
How often: always
Proof: screens/390/state-street-new-player.png, level-001.png, popup-helper-crane-level-140.png
Likely cause: `PreviewRouter.swift` `seed()` (fixed best 12,430, streak 3) and `journey()` (`levelsDone: max(23, number - 1)`, `crane: 2` for "helper"). From these shots you cannot judge the ad gate or the empty-helper state. Use ads-log.txt and a capture with `crane: 0`.
Found by: developer

---

## Table: all 57 files

| file | shows what name says (yes/no) | bug ids | note |
|---|---|---|---|
| level-001.png | yes | S-B13 | Lvl 1 Cobble Lane, 1 of 2 lines left, 2 tray pieces used, countdown 4 (6-2). Banner shown only because of preview save |
| level-002-rule.png | yes | | Cat card, cat goal 2, countdown 7 |
| level-002.png | no | S-B06 | Same rule card again; counters moved (3) |
| level-006-rule.png | yes | | Lantern card, lantern 4, countdown 10, board matches levels.json |
| level-006.png | no | S-B06 | Rule card on top; lantern 1 left |
| level-010.png | yes | S-B13 | Red Level 10 tag, line 9 + lantern 9, countdown 25 |
| level-016-rule.png | yes | | Colour card with purple house (boost 7), goal 10 |
| level-016.png | no | S-B06 | Rule card on top; colour 1 left |
| level-031-rule.png | yes | | Mailbox card, mail 2 |
| level-031.png | no | S-B06 | Rule card on top; mail 1 left |
| level-051-rule.png | yes | | Tree card, lantern 8, Canal Side sky with boat |
| level-051.png | no | S-B06 | First of world 2, board hidden by rule card |
| level-060.png | yes | | Red tag, mail 6 + red colour goal done, mailboxes with "2" on cells 27/39, trees on 28/36 |
| level-101-rule.png | yes | | Snow card (same as 17_twist_card), snow 3, Snow Hill pines |
| level-101.png | no | S-B06 | First of world 3, board hidden |
| level-140.png | yes | | Snow 1, green 5, cat 1; trees/fountain on corners as levels.json |
| level-151-rule.png | yes | | Party card, party 1, Market Square stalls |
| level-151.png | no | S-B06 | First of world 4, board hidden |
| level-201-rule.png | yes | | Night card (lamp post), red 22, Harbour lighthouse, meter 88 lit |
| level-201.png | no | S-B06 | First of world 5, board hidden |
| level-240.png | yes | | Night round (lamp post in tray), blue 17, cats done, lantern 8 |
| level-251.png | yes | | Old Town Lights lanterns, party 1, countdown 24 |
| level-290.png | yes | | Night, snow 4, mustard 11, lantern 7, lamp post in tray |
| level-300.png | yes | | Red 15, cat 3, mail 6; mail cells 17/31/41/52 correct |
| popup-classic-over-seed-5.png | partly | S-B03, S-B12 | 6,536, lines 25, +26 coins correct; header "6 536"; forced new best |
| popup-classic-over-short.png | partly | S-B12 | 929, +5 (min 5) correct; forced new best |
| popup-daily-gift-no-coins.png | yes | | Coin pill 0, 50 / 100 for ad |
| popup-helper-crane-level-140.png | no | S-B13 | Crane sheet correct (80 coins), but crane badge 2, so not "empty" |
| popup-level-card-hard-010.png | yes | | Red tag, 3 stars, line 10 + lantern 10, Play again |
| popup-level-card-hard-020.png | yes | | Red tag, cat 7 + colour 20 (colour 6), Play again |
| popup-level-card-later-030.png | no | S-B11 | Locked level offers Play |
| popup-level-card-next-024.png | yes | | Blue tag, 0 stars, cat 6, Play |
| popup-lost-level-001.png | no | S-B12 | "Street is full" over a mostly empty board |
| popup-lost-level-240.png | yes | | Lights out over night board; matches 21_lost |
| popup-pause-level-300.png | yes | | Pause sheet, level 300 header behind |
| popup-resident-card-new-player.png | no | S-B10 | Otto card while 0 of 12 moved in |
| popup-revive-level-240.png | yes | | "Still needed" blue 13 + lantern 6, Make room, 100 coins, End game |
| popup-win-1-star.png | partly | S-B09 | 1 star, 25 coins correct; houses placed 19 = 3-star figure |
| popup-win-2-stars.png | partly | S-B09 | 2 stars, 30 coins correct; houses placed 19 |
| popup-win-level-001.png | yes | | 3 stars, 35 coins, House 1, 6 houses (= par) |
| popup-win-level-300.png | yes | S-B02 | "Hard street done", 35 coins; no "New landmark" line for the clock tower |
| state-classic-fresh.png | yes | S-B03 | Empty board, score 0, header "Best 18 420" |
| state-classic-late.png | yes | S-B03 | 20 810 with space separator |
| state-drag-level-140.png | yes | | Lifted 5-house row with ghost on row 0, no line lit (no lighting move existed) |
| state-night-seed-5.png | no | S-B08, S-B03 | Night look + x2, but no lamp post in tray |
| state-party-level-151.png | no | S-B07 | Bunting/confetti, party sign hidden by rule card |
| state-pass-year-no-coins.png | yes | S-B04 | Pass yearly; coins not shown on this screen anyway; prices $17.99 |
| state-residents-all.png | yes | | 12 of 12, all portraits and names |
| state-residents-new-player.png | yes | | 0 of 12, locked with Level 3, 8, 14, 22, 32, 45, 60, 80, 105 |
| state-settings-no-coins.png | yes | S-B05 | No Language / Ad choices rows |
| state-shop-no-coins.png | no | S-B04 | Coin pill 0 but nothing changes; coin-priced window lights are below the fold |
| state-shop-rich.png | yes | S-B04 | 99,999 in pill; window lights below the fold |
| state-street-all-done.png | no | S-B01 | 50 of 50 and clock tower, but button "Level 300 Hard" |
| state-street-level-051.png | yes | | Canal Side, windmill on 50, water, Level 51 |
| state-street-level-151.png | yes | | Market Square bunting, stall on 150, Level 151 |
| state-street-level-300.png | yes | | Old Town Lights, 49 of 50, red Level 300 Hard |
| state-street-new-player.png | partly | S-B13 | 0 of 50, Level 1; Classic best and streak come from preview save |

Count: yes 36 · partly 5 · no 16 = 57. Most "no" rows are capture artefacts (S-B06 to S-B13), not game bugs.
