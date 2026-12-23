# Task: prepare the review zip for [GAME NAME]

Game: **[Slurp / SpikyNeighbors / LicketyFrogs / Rowhouse / BooSort]**
Round: **R01**

You built this iPhone game from its package (folders 01_PROMPTS to 09_AUDIO). The owner has found bugs. Your job now is to make **one zip that shows the exact state of the app**, so an independent reviewer can find every problem and write the fix list.

The reviewer cannot run the app. He sees only your zip. He will compare your screenshots with `06_SCREENS`, watch your recordings frame by frame, read your code and check your logs.

If you built several of the games, make one separate zip per game and finish one before you start the next.

## Rules

1. **Do not fix game bugs in this task.** Describe them. The screenshots, recordings and code must all come from the same build. Only a crash or build error that stops you from capturing may be fixed, and you must list it.
2. **Show the truth.** Do not skip, crop, retouch or hide a broken screen. A picture of a bug is more useful than a clean picture. Never use prototype or package pictures in place of real app captures.
3. **Do not guess.** If something was not tested, write `NOT TESTED` and why.
4. **You may add one debug-only helper** (`#if DEBUG`) that opens a chosen screen or level by launch argument, for example `-screen shop` or `-level 151`. It must not change the game itself. List it in `HANDOFF.md`.
5. **No secrets in the zip:** no passwords, API keys, certificates, `.p8`, `.p12`, provisioning profiles or real customer data. Replace a key with `REMOVED`.
6. You need a Mac with Xcode: a local Mac, the owner's Mac mini or a GitHub macOS runner. If you have none, stop and say so at once. Do not send drawings or HTML pictures in place of app captures.

## What the zip must contain

Name: `[Game]_R01_REVIEW.zip`

```
HANDOFF.md            the state of the app
BUGS.md               every bug you know about
STATUS.csv            every screen and feature with its state
OWNER-NOTES.md        copy the owner's own bug notes here, word for word
screens/390/          all screens at 390 x 844 points
screens/375/          key screens at 375 x 667 points
screens/440/          key screens at 440 x 956 points
video/                screen recordings
video/INDEX.md        what happens in each recording, with times
source/               the full Xcode project
logs/                 tests, build, ads, speed, crashes
```

## 1. HANDOFF.md

Use these headings and keep it factual:

1. **Build:** version, build number, date, git commit, Xcode version, minimum iOS, Debug or Release.
2. **How to run it:** exact steps from unzipping to the first screen, including launch arguments.
3. **Tested on:** each simulator and each real iPhone, with iOS version. Say clearly if no real iPhone was used.
4. **What is finished, half finished and missing.** Go through `02_DESIGN/SCREENS.md` and `02_DESIGN/GAME-DESIGN.md` point by point.
5. **What you changed from the package, and why.** Rules, numbers, texts, art, layout, everything.
6. **Architecture in one page:** main files, which file owns the rules, the board scene, the screens, saving, ads and purchases.
7. **Rules check:** does the Swift engine pass every case in the package's test vectors (`04_LEVELS`)? Give numbers, for example `61 of 63 pass`, and list the failures.
8. **Levels:** are all 300 levels loaded? Which were really played, and which were only checked by code?
9. **Ads and purchases:** test or real ad IDs, what works, what is a stand-in. List each product ID and price.
10. **Placeholders:** every picture, sound, text or link that is not final.
11. **Third-party code** with versions.
12. **Your own opinion:** the 5 weakest parts of this app, worst first.

## 2. BUGS.md

One entry per bug. Search actively for bugs, do not only list the ones you already know. Include every bug in the owner's notes and say whether you could repeat it.

```
## B-001 | P1 | Short title
Where: screen, level, device size
Steps: 1. ... 2. ... 3. ...
Expected: what the package or prototype does
Actual: what the app does
How often: always / sometimes (3 of 10) / once
Proof: screens/390/B-001.png, video/B-001.mp4
Likely cause: file and function, or UNKNOWN
Found by: owner / developer
```

- **P1:** crash, lost progress, wrong rule, level that cannot be won, stuck screen, wrong ad moment, purchase problem, unreadable text
- **P2:** a player would notice it: ugly, confusing, slow, cut off, wrong animation, wrong sound
- **P3:** small polish

## 3. STATUS.csv

One row per screen and per feature: `item, state, matches_reference, screenshot, bug_ids, note`

- `state`: done / partly / missing
- `matches_reference`: yes / small differences / no

## 4. Screenshots

**Main set, 390 x 844 points (1170 x 2532 pixels), for example an iPhone 16e simulator.** Folder `06_SCREENS` in the package is your list. Make one real capture for **every** picture in it, except the overview, and give it the **same file name**. The same screen in the same state, so both can be laid side by side. If the app does not have that screen, write `missing` in `STATUS.csv`.

Then add these, named `level-001.png` and so on:

- First level of each world: 1, 51, 101, 151, 201, 251
- Every level where something new starts (table below), with its rule card
- Hard and late levels: 10, 60, 140, 240, 290, 300
- Every popup, empty state, error state and offline state
- One picture for each bug you can show

**Small and large phones.** On 375 x 667 and 440 x 956: home, map, level 1, level 140, level 300, win, fail, shop, subscription screen, settings.

Format: PNG straight from the simulator or iPhone, full screen, no frame around it, not resized.

```
xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl io booted screenshot screens/390/05_home.png
```

| Game | New rules start at level | Also capture |
|---|---|---|
| Slurp | 12 toppings, 23 big egg, 52 two heads, 102 tied pair, 152 ice, 202 pepper, 252 silver lid | a noodle halfway out, a bonk, Daily Bowl, Midnight Menu, Udo's kitchen |
| SpikyNeighbors | 16 sleeper, 51 ponds, 101 fog, 151 hose, 201 two by two | a hint with its explanation, a wrong placement, Daily Garden, Quick Game, My Garden |
| LicketyFrogs | 9 gold candy, 21 ice, 36 mystery frog, 51 best friends, 101 sleepy frog, 151 snail, 201 key | tongues in the air, all pads full, Daily Picture, Candy Rain, gallery, hats |
| Rowhouse | 2 cats, 6 lanterns, 16 color goal, 31 mailboxes, 51 trees, 101 snow, 151 Street Party goal, 201 early evening | dragging with preview, a row lighting up, night, Classic, Daily Block, residents |
| BooSort | 11 sleepyheads, 31 candle lock, 51 pumpkin lid, 101 shy ghost, 151 tall jar, 201 crystal jar | a ghost between jars, a family set free, Daily Haunt, All Night Long, the house |

## 5. Screen recordings

Real app, real speed, real touches. Turn on visible touches if you can. Do not speed up, cut or add music. MP4, H.264, at least 30 frames per second and 720 pixels wide.

| File | What to record | Length |
|---|---|---|
| 01-first-start.mp4 | Delete the app, install, open, full tutorial, levels 1 to 3 | 2 to 3 min |
| 02-ads-levels-4-to-8.mp4 | Levels 4 to 8 with every ad and the banner | 3 to 4 min |
| 03-new-rules.mp4 | The first level of each new rule, one after another | 3 to 5 min |
| 04-hard-level.mp4 | A late level (240 or higher) from start to win or fail | 1 to 3 min |
| 05-fail-and-revive.mp4 | Fail, revive with an ad, fail again, try again | 1 min |
| 06-modes.mp4 | Daily and endless, including game over | 2 min |
| 07-all-menus.mp4 | Every button on every menu, shop, subscription, settings, and back | 2 to 3 min |
| 08-stress.mp4 | Double taps, tapping during animations, leaving mid-level, app to background and back, force quit and reopen | 2 min |
| B-001.mp4 and so on | One short clip per P1 and P2 bug, starting a few seconds before it happens | 5 to 20 s |

```
xcrun simctl io booted recordVideo --codec=h264 video/01-first-start.mp4     (stop with Ctrl+C)
```

`simctl` cannot tap. Drive the app with an XCUITest that uses screen coordinates, or by hand. `simctl` also does not record sound, so take at least one recording on a real iPhone with sound if you have one. If not, write `sound NOT TESTED`.

In `video/INDEX.md` write the times, for example: `02-ads: 0:41 level 4 won, 0:43 ad, 0:49 ad closed, 1:32 banner appears`.

## 6. Source

The complete project, so the reviewer can point to the exact file and line: Swift files, tests, `project.yml` or `.xcodeproj`, `Info.plist`, privacy manifest, JSON and asset catalog.
Leave out: `DerivedData`, `build`, `.build`, `Pods`, `.git`, `.DS_Store`, user data and downloaded packages. Sound and art that are unchanged from the package may be left out if you write that in `HANDOFF.md`.

## 7. Logs

- `build.txt`: the last clean build, with all warnings
- `tests.txt`: full test output with the number passed and failed
- `ads-log.txt`: play or simulate levels 1 to 20 in a row and log each ad decision: level, time, shown or skipped, reason. Then replay level 2 once and log that too.
- `performance.txt`: frames per second, memory and start time on level 1, level 140, level 300 and in endless mode after 5 minutes. Say which device.
- `console.txt`: warnings and errors from one normal play session
- `crashes/`: every crash report, or a line that says there were none

## Before you send

- [ ] Every picture in `06_SCREENS` has a capture with the same name, or is marked `missing`
- [ ] Every P1 and P2 bug has steps and a picture or clip, or a reason why not
- [ ] Every owner note appears in `BUGS.md`
- [ ] All captures and the source come from the same build
- [ ] You opened every video and at least 10 pictures yourself, and they show what the name says
- [ ] No secrets in the zip
- [ ] The zip is about 100 MB or less. If it is bigger, compress the videos to 720 pixels wide. Never remove pictures or logs to save space. If it is still too big, put the videos in a second zip: `[Game]_R01_VIDEO.zip`

## Your reply

Send the zip and at most 12 lines: number of P1, P2 and P3 bugs, test results, number of screens captured out of the total, what is missing, and what you could not test.
