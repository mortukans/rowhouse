# R02 notes, agent A (shell, play screen, street, onboarding)

Not compiled here (no Swift compiler on this machine). Everything below is NOT TESTED until it is built and run on the Mac.

## B-029 · purple frame Shop → Street
- `RowhouseShell.screen` (`case .tabs`): a ZStack with `RH.sky(world: tabWorld, night: isNightNow).ignoresSafeArea()` behind `tabScreen`. `tabWorld` is the world of the next street level (`RowhouseStreet.world(of:)`).
- `RowhouseShell.tabSelection`: a binding for the tab bar that ignores a tap on the tab that is already open. Used by Street, Daily, Residents and Shop instead of `$tab`.
- Test: Shop → Street 20 times (also double taps), filmed: no plain purple frame. Tap Street while on Street: nothing moves.

## B-036 · two signs under Settings on 375 × 667
- `StreetScreen`: new init argument `hidesStreetSign: Bool = false`; the "Cobble Lane" sign and progress bar get opacity 0 (and are hidden from VoiceOver) while it is true.
- `RowhouseShell.streetScreen` passes `hidesStreetSign: showsSettings`.
- Test: 375 × 667, open Settings: one sign only. Close: the street sign is back.

## B-063 · yesterday's Daily Block dropped silently
- `RowhouseShell.playDaily()` (Daily tab "Play"): if the open Daily game has `day != RowhouseGenerator.dayNumber(for: Date())`, it is cleared (`clearOpenGame`) and the toast "A new day, a new board" shows. The rule is unchanged (the board never took an old day's game back, `RowhouseBoardModel.savedState`); the drop now happens in the shell, so the line shows once.
- Test: start a Daily, leave it, set the clock one day on, open the Daily: toast once, a fresh board. Open it again: no toast. A game left open the same day still resumes.

## B-003 · "Back to street" on Lights out did not react
- `RowhousePlayScreen.logResultTap(_:)` (DEBUG only): `NSLog("[RESULT] tap=… isBusy=… isLeaving=… route=… mode=… level=… adOpen=…")`. `route` is the play screen's overlay (`result(win)`, `result(lightsOut)`, `result(classicOver)`, `noRoomLeft`, …).
- Called on every button of Win, Classic over, Lights out (`LostSheet`) and No room left (`ReviveSheet`); in `leaveResult` when a tap is ignored (`leave.ignored`) and after the consent step (`leave.consentDone`); and on every change of `isBusy`, `isLeaving` and the overlay (`state.*`), because a tap swallowed by `.disabled(isBusy || isLeaving)` never reaches a closure.
- `RowhouseShell.logResultRoute(_:)` (DEBUG only): `[RESULT] shell action=next|retry|goHome route=… isBusy=…` when the play screen hands back.
- No timer or workaround added.
- Test: lose the Daily, End game, interstitial, Back to street, 10 times. Filter the console on `[RESULT]`. Expected each time: `tap=lightsOut.backToStreet isBusy=false isLeaving=false`, then `leave.consentDone`, then `shell action=goHome`. If it hangs, send the log (a missing `consentDone` points at `askConsentIfDue`; `isBusy=true` at the tap points at `finishFail`).

## B-053 (part) · analytics
- `tutorial_step` (kit `.tutorialStep(step)`): `OnboardingModel.logStep()`, called from `start(services:)` and `go(to:)`; once per step 1…3 per onboarding run (a restarted step or a second onAppear sends nothing). Also for Settings "How to play".
- `helper_got` (`.custom(name: "helper_got", params: ["kind", "source"])`): `RowhousePlayScreen.grantHelper(_:source:)`; source `ad` (helper sheet "Watch an ad") or `coins` (helper sheet "Buy 1").
- Not in my files: the start helpers in `RowhouseBoardModel.giveStartHelpers()` (suggest source `start`) and any shop / pass / gift helper grants. `street_party`, `night`, `skin_set` not done here.
- Test: console filter "analytics": onboarding shows `tutorial_step step=1`, `2`, `3` once each; a helper from the sheet shows `helper_got kind=hint source=ad` (or `coins`).

## Files changed
- app/Game/App/RowhouseShell.swift
- app/Game/App/RowhousePlayScreen.swift
- app/Game/Screens/Street/StreetScreen.swift
- app/Game/Screens/Onboarding/OnboardingModel.swift
