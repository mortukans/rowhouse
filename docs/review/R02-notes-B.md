# R02 notes - agent B (app/Game/Board/*)

## B-051 VoiceOver crane

What changed
- `BoardAccess.swift`
  - new `BoardCraneSpot` (index, count, name).
  - `BoardAccessText.isHouse`, `cranePatch`, `craneCount`, `craneSpots`, `lifted`.
  - `cranePatch(_:)` is a read-only copy of the loop in `RowhouseEngine.crane(_:cell:)`. The engine's crane takes the
    **3 x 3 patch around the cell, cut at the board edge** (fits "4 x 4 or smaller"; the 4 x 4 patch is `revive`, not the
    crane). Engine not changed. If the engine patch ever changes, change `cranePatch` too.
  - `craneSpots(_:)`: one action per house cell (not empty, not park), "Lift the patch at row R, column C" (1-based),
    sorted by houses in its patch (most first, top-left first on a tie), at most 12.
- `RowhouseBoardScene.swift`
  - `craneFromAccess(at:) -> Bool`: same checks as the touch path (crane out, game not over, no drag, cell holds a house),
    puts the crane away and calls the same private `useCrane(at:)`.
  - `lastCraneLift`: houses taken by the last crane (`events.cleared.count`), set in `useCrane(at:)`.
- `RowhouseBoardModel.swift`
  - `@Published craneSpots`, filled by `refreshCraneSpots(_:)` only while `isPickingForCrane` and VoiceOver runs;
    called from `read`, `toggleCrane`, `voiceOverChanged`; emptied in `craneUsed`.
  - `lift(_:)`: the custom action; "No house there" if the scene refuses.
  - `craneUsed()`: posts announcement "Lifted N houses" ("Lifted 1 house") when VoiceOver runs (touch or action).
- `RowhouseBoardView.swift` `board`: while `craneSpots` is not empty the board element's custom actions are the crane
  spots instead of the 3 best moves, with hint "Crane ready. Swipe up or down to choose a patch to lift".

How to test
1. VoiceOver on, Journey level with houses, have a crane (helper bar).
2. Turn the crane on from the helper bar; focus the board; swipe up/down: "Lift the patch at row R, column C",
   at most 12, fullest patches first.
3. Double-tap one: patch disappears exactly like a tap, crane counter goes down, VoiceOver says "Lifted N houses";
   actions go back to the best moves.
4. Crane on then tap empty board (crane put away): actions go back to best moves.
5. Without VoiceOver nothing changes (craneSpots stays empty).

## B-053 (part) street_party / night analytics

What changed
- `RowhouseBoardModel.moved(_:)`: from the engine events of each move
  - `street_party` (`mode`, `level`, `count` = parties in that move) when `events.parties` is not empty;
  - `night` (`mode`, `level`) when `events.nightStart != 0`.
  - Logged with `services?.analytics.log(.custom(name:params:))`, same API as `tutorial_done` in RowhouseShell.
- Once per occurrence: `moved` runs once per placed piece (scene `onMove`), not per frame; the scene's delayed
  "night"/"party" signs are not used for logging, so a paused scene cannot drop or double them.
- Onboarding practice boards (`OnboardingBoards.swift`) create `RowhouseBoardScene` without `RowhouseBoardModel`,
  so they never log these.
- Note: Undo does not "un-log" an event; replaying the same move after undo logs it again (it did happen twice).

How to test
- Xcode console, filter "analytics": make a one-colour street -> one `street_party` line; fill the meter until night
  falls -> one `night` line. Onboarding practice board party -> no line.

No changes to levels, Rules engine, prices, product IDs, ad IDs. Not compiled here (no compiler on Windows).
