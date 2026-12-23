# R01 review capture: shared contract (for the agents building it)

Goal: one CI run on a GitHub macOS runner produces every capture for `Rowhouse_R01_REVIEW.zip`
(see the owner's brief, copied in `docs/review/PROMPT-REVIEW-HANDOFF.md`).
Rule: **no game bug fixes.** Only DEBUG-only tooling (`#if DEBUG`) that does not change the game.

## Launch arguments (all DEBUG only)

Existing (PreviewRouter, keep as is): `-preview -screen <name> [-level N] [-moves M] [-seed S] [-coins C] [-night]`.

New:

| Argument | Meaning | Owner |
|---|---|---|
| `-uitest` | Running under XCUITest. Nothing else changes (no skipping of tutorial, consent or ads). | robot agent (reads), UI test agent (passes) |
| `-startLevel N` | Before the shell starts, seed a save as if levels 1..N-1 were won with 3 stars, onboarding done, so the real Street shows level N as next. Real app flow otherwise. | robot agent |
| `-autoplay` | The board plays itself at human pace through the REAL drag path of the scene (touch began → moved in ~20 steps over ~0.7 s → ended), with a visible round finger marker. Planner's best move. ~1.2 s pause between moves. Also solves the 3 onboarding boards. Never taps menus. | robot agent |
| `-autoplayBad` | Same, but chooses the worst legal move (to reach "No room left" fast). | robot agent |
| `-perflog` | Every 2 s print one line: `[PERF] t=<s> screen=<street/play/...> level=<n or classic> fps=<int> memMB=<int>` and once at start `[PERF] launch_to_first_frame_ms=<int>`. | robot agent |
| `-adlog` | Print one line per ad decision from AdDirector: `[ADS] t=<s> level=<n> mode=<journey/daily/classic> kind=<interstitial/appOpen/banner/rewarded> result=<shown/skipped> reason=<text>`. | robot agent |

All `[PERF]` / `[ADS]` lines go through `NSLog` so `xcrun simctl spawn <udid> log stream` and `simctl launch --console-pty` both see them.

## Accessibility identifiers the UI tests may rely on

UI tests find buttons by their visible label text (e.g. "Next", "Play", "Skip", "Level 24", "Classic", "Daily Block", tab names "Street" "Daily" "Residents" "Shop"). The robot agent adds `accessibilityIdentifier`s only where a control has no text (pause = `pause`, settings gear = `settings`, close X = `close`, helper buttons = `helper.undo` / `helper.hint` / `helper.crane` / `helper.truck`, coin pill = `coins`), DEBUG-neutral (identifiers are harmless in release).

## Files

- Robot agent: `app/Game/**` and `app/GameKitLite/**` (DEBUG tooling only), new file `app/Game/App/ReviewTools.swift`.
- UI test agent: new `app/UITests/ReviewTests.swift`, `project.yml` (adds target `RowhouseUITests` + scheme test entry).
- CI agent: new `.github/workflows/review.yml`, new `app/Scripts/review-shots.txt`, new `app/Scripts/review-capture.sh`.
