# WearCost

iOS app that tracks **cost per wear** (CPW): net cost ÷ times worn. SwiftUI, SwiftData, Swift Charts; no third-party packages, no backend.

## Build and check

```sh
xcodebuild -project WearCost.xcodeproj -scheme "WearCost (Dev)" \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Replace `build` with `test` to run `WearCostTests` (Swift Testing, hosted in the app). Test models through `TestStore`, an in-memory wardrobe, and put new maths and rules somewhere a test can reach without a view.

A change is done when the tests pass, both schemes, `WearCost (Dev)` and `WearCost (Prod)`, build without warnings and the changed screen has been looked at in the simulator, in light and dark mode. Changes to layout also get a look at an accessibility text size.

Dev and Prod have separate bundle ids and separate data. Test destructive flows on a spare simulator or with **Settings > Add Sample Wardrobe**; the installed app may hold real wardrobe data.

New files under `WearCost/` and `WearCostTests/` join their target automatically (synchronized groups), so `project.pbxproj` only changes for build settings.

## Domain

- **Wear**: one `WearLog`. `totalWears` and `costPerWear` are computed from the logs. Log a wear by inserting a `WearLog`.
- **Net cost** (`netCost`) is the price plus care costs (`CareExpense`), less what the garment was sold for, never below zero. All cost maths uses it; `purchasePrice` is only for showing or editing the price itself.
- **Past garments** were sold or donated (`exitReason` is set) and keep their history. Query `WardrobeItem.inWardrobe` wherever pieces are logged, styled or planned, and `SavedOutfit.wearableItems` for the pieces of an outfit.
- **Trip**: a packing list. `PackingPlanner` decides how many pieces to bring and `StylistEngine.rankedCandidates` decides which, so weather rules live in the stylist only.
- An unworn garment's CPW is its full net cost, and its `cpwDropNextWear` is 0.
- **Average per wear** across the wardrobe is total net cost ÷ total wears, the same on Wardrobe and Analytics. A single outfit shows the mean of its pieces.
- **Tier** (high / moderate / low utility): cutoffs live in `ThresholdManager` and differ by currency (USD 2 and 10, INR 100 and 500). Users can override them.
- **Currency** switches the symbol only; amounts are never converted.

## Gotchas

- **Scale raw money before scoring it.** A constant tuned in dollars swamps every other signal in INR or JPY. `StylistEngine.pickBestCandidate` divides by a currency scale; do the same in new scoring.
- **`@Query` arrays lag behind inserts.** Code that creates garments and then logs them fetches from `modelContext` instead (see `DailyLogSheetView.commitOutfitLog`).
- **Category icons:** use `GarmentCategory.icon`. `trousers.fill` is a custom symbol in the asset catalog, so `Image(systemName:)` renders nothing for it.
- **Parse typed prices with `PriceInput.parse`**, which handles comma decimals and grouping.
- **Foundation Models calls** (`OutfitAnalysisService`) need a `.maximumCount` on arrays and `maximumResponseTokens`, or generation can run on for minutes. The photo is checked for clothing in a separate request first, because a prompt that lists wardrobe items makes the model "find" them in any picture.
- **Vision:** run `VNImageRequestHandler` synchronously off the main actor. Wrapping its completion handler in a continuation resumes twice on failure and crashes. Vision classification also fails on the simulator, so check that fallback on a device.
- **Weather** comes from Open-Meteo (`OpenMeteo`), free for non-commercial apps only. Show `WeatherCredit` wherever its data appears, and send it rounded coordinates. Weather that isn't from a forecast has `isLive == false` and is labelled as an estimate.
- **Backup:** every stored field also belongs in `WardrobeBackup`, its restore and its round-trip test, or a restore loses it. New ones are optional, so older files still open.
- **Info.plist** keys without an `INFOPLIST_KEY_` build setting go in `WearCost-Info.plist`, which Xcode merges with the generated one.
- **Changing a `@Model`** must keep existing stores opening. New models go in `WearCostStore.schema`; new fields are optional or have a default. A failed migration hits the `fatalError` in `WearCostStore`.
- The module defaults to `@MainActor` isolation; mark background work `nonisolated`.

## UI conventions

`Views/Shared/DesignSystem.swift` is the source for colours, cards, buttons, chips, metrics and garment tiles. Reuse or extend it before styling something in a screen.

- One accent (teal). `Color.accentFill` goes behind white text; `accentColor` is for tinted text and icons. `tierHigh/Moderate/Low` are only for tier meaning.
- Dynamic Type text styles, 44 pt touch targets, and amounts that are never truncated (`MetricRow` stacks at accessibility sizes).
- Attach a `confirmationDialog` to the button that opens it; iOS anchors the popover there.
- Copy is short, sentence-style and works for plural garment names ("Get the most from your Chinos today"). Use `Int.counted("piece")` for counts.
- Features that use AI suggest; the user confirms before anything is saved.

App icons are Icon Composer bundles: `AppIcon.icon` (Prod, teal) and `AppIcon-Dev.icon` (Dev, orange).
