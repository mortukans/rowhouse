# R02 notes — agent C (play sheets, meta screens, daily gift sheet, RHStyle)

Written without a compiler; every API used already appears elsewhere in the project
(`RH.sheetFont`, `.dynamicTypeSize(...DynamicTypeSize.xxLarge)`, `.onChange(of:) { _, new in }`,
`EconomyRules()`, `services.analytics.log(.custom(name:params:))`).
No prices, product IDs, ad IDs, levels or engine code touched.

## B-017 · Dynamic Type on sheets

`RH.sheetFont(size, weight)` = `Font.custom(name, size: size, relativeTo: .body)`, so at the default
text size (Large) it is exactly the same size as `RH.font` — layouts at default size do not change.
(If the Baloo font is missing, the fallback is the fixed system font for both, as before.)

| File | What |
|---|---|
| `app/Game/Screens/Play/HelperSheet.swift` `HelperSheet.body` | "Not enough coins" 15 → `sheetFont`, `lineLimit(1)` + `minimumScaleFactor(0.8)` |
| `app/Game/Screens/Play/WinScreen.swift` `unlockLine` | "<name> moved in" 17, "See who lives here in Residents" 14, "New landmark: …" 17 → `sheetFont`; name line `lineLimit(1)` + `minimumScaleFactor(0.8)`, sub line wraps (`fixedSize(vertical)`) |
| `WinScreen.resultCard` | `.dynamicTypeSize(...DynamicTypeSize.xxLarge)` (same cap as `Sheet`; Win is full screen, not a `Sheet`) |
| `app/Game/UI/RHStyle.swift` `StatBox` | label 17 → `sheetFont` (already one line + 0.8). Used on Win and Classic over (both capped) |
| `app/Game/Screens/Meta/RHShopScreen.swift` | pass banner sub 14, "Remove Ads forever" 18, its sub 14, "Free coins" 21, "Watch an ad" 15, coin pack name 15, light name 15 → `sheetFont`; one-line ones got `lineLimit(1)` + `minimumScaleFactor(0.8)`. Scroll content capped at `.xxLarge` |
| `app/Game/Screens/Meta/PassScreen.swift` | "Quiet evenings in town" 17/19 (+ one line, 0.8), fine print 12/13, benefit rows 15/16, plan card title 16/18 (+ one line, 0.8), plan price 19/21, plan detail 13/14 → `sheetFont`. `ViewThatFits` capped at `.xxLarge` (it already falls back to compact, then scrolling) |

Already on `sheetFont` before this round (unchanged): Pause (`RHToggle`), Lost (`PlayLead`),
`PlayNoVideoLine`, Daily gift text.
Left fixed on purpose (buttons / signs / badges): GlossyButton titles, "See the pass" chip, "Try once" link,
Restore/Terms/Privacy links, "Popular" / "Save N%" badges, StreetSigns, numbers ≥ 22 pt.

Test: Settings → Accessibility → Larger Text → largest standard size (no accessibility sizes),
iPhone SE 375×667: Pause, Helper (poor + no video), Lost, Win (with resident), Shop, Pass —
nothing cut, nothing overlaps. Then default size: screens look identical to R01 captures.

## B-054 · Screens read what the code pays

New / changed API (all defaults keep today's numbers, so nothing changes until callers pass config):

- `HelperKind.price(rules: EconomyRules) -> Int` (`HelperSheet.swift`): hint → `rules.hintCost`,
  crane → `rules.boosterCost`, undo / van → `RowhouseRules.prices[rawValue] ?? defaultPrice`
  (no remote key for them). Today: 20 / 30 / 80 / 60, same as `RowhouseRules.prices`.
  `HelperSheet(price: nil)` now falls back to `kind.price(rules: EconomyRules())`.
- `RHShopScreen(…, economyRules: EconomyRules = EconomyRules())` — coin tiles show
  `coinPackSmall / coinPackMedium / coinPackLarge`, the same values `GameServices.store.onCoinPurchase` pays.
- `DailyGiftSheet.coins(nextGiftCoins:rules:hasPass:) -> Int` (static, `DailyGiftSheet.swift`):
  no pass → `nextGiftCoins`; pass → `max(nextGiftCoins, rules.passDailyCoins)`. Today 50 / 100.
- Extra (same idea): `PassScreen(…, economyRules: EconomyRules = EconomyRules())` — benefit rows show
  `passFreeHintsPerDay` free hints and `passDailyCoins` coins (today 3 / 100).

### Call sites the App agent must update (app/Game/App/*, app/Game/Screens/Street/StreetScreen.swift)

1. `RowhousePlayScreen.helperPrice(_:)` (line ~455): return
   `kind.price(rules: services.config.values.economy)` instead of `RowhouseRules.prices[...]`.
   The sheet (`helperSheet`, `canAfford`) and the payment (`buyHelper` → `spendCoins(helperPrice(kind), …)`)
   both already go through `helperPrice`, so they stay in step.
2. `RowhouseShell.shopScreen` (line ~506): add `economyRules: services.config.values.economy` (last argument,
   after `adAvailable:`).
3. `RowhouseShell.payGift()` (line ~426): compute the promise BEFORE claiming:
   `let promised = DailyGiftSheet.coins(nextGiftCoins: economy.nextGiftCoins, rules: services.config.values.economy, hasPass: store.isPass)`
   then `claimDailyGift()` and top up as now.
4. `StreetModel.giftAmount` (`StreetScreen.swift` line 26, today `hasPass ? 100 : 50`): must be the same
   number — e.g. turn it into a stored `var giftAmount: Int = 50` that the shell fills with the
   `DailyGiftSheet.coins(...)` call above when it builds the street model (or have payGift use `streetModel.giftAmount`
   once that is filled from the function). `DailyGiftSheet(amount: model.giftAmount, …)` then shows what is paid.
5. `RowhouseShell` `PassScreen(...)` (line ~693): add `economyRules: services.config.values.economy`
   after `onRetryPrices:`.

Test: debug remote config with other numbers (e.g. hintCost 35, boosterCost 90, coinPackSmall 700,
dailyGiftCoins [40], passDailyCoins 120): Helper sheet "Buy 1 · 35/90" and the coins taken agree; Shop tile
shows 700 and a test purchase pays 700; Daily gift sheet "Take 40" / "Take 120" with pass and the balance
grows by that. With the bundled config every screen shows exactly what it showed before.

## B-053 (part) · `skin_set`

`RHShopScreen` (`RHShopScreen.swift`): `@State askedSkin` is set when the player taps Use or the coin buy on
a light; `.onChange(of: selectedSkin)` sends
`services.analytics.log(.custom(name: "skin_set", params: ["skin": <raw id>]))` once the selection really becomes
that light. So no event for a failed buy (not enough coins), nor when a pass light falls back on its own.
`services` is the `@EnvironmentObject GameServices` the shell already injects (only read inside the
onChange, so the `#Preview`s without it still render). No caller change needed.

Test: Shop → Use an owned light → console (filter "analytics") shows `skin_set skin=moon` once; buy a coin light
with enough coins → one `skin_set`; without enough coins → none.
