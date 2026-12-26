# Funds

Funds is a visual budget management app for iOS 26.0+. Users define budget templates for the kinds of days they have (working from office, working from home, not working), assign a template to each weekday, and record spending per category each day. Daily, weekly, monthly, and yearly views show budget health with charts instead of forms and tables.

## Things you cannot tell from the code

- The app was renamed from Fundsee to Funds. Only user-facing names changed; targets, folders, schemes, the bundle ID and the App Group (`group.com.tsubuzaki.Fundsee`) keep the old name so existing data and CloudKit identity are preserved. The name "Funds" is not localized; keep it in Latin script in every language.
- The `.xcodeproj` was written by hand with synchronized folder groups. Adding a file to a target's folder adds it to that target; there are no per-file build entries to maintain.
- **BudgetKit/** is intentionally a shared source folder, not a framework. Its files compile into every target.
- Widget UIs are inspected through the per-family `FundseeWidgets (…)` schemes, which run the extension in the Simulator's widget preview host. There is no in-app debug surface for them; keep debug-only affordances out of the app.
- The models look over-constrained (every property defaulted, relationships optional, no unique attributes) because CloudKit requires it. Keep that shape.
- Carryover math is deliberately bounded: next-day carry resets at week boundaries, next-week carry reaches back exactly one week. These are product decisions, not bugs.
- Two past bugs to not reintroduce: `DateInterval.contains` includes its end instant, so day-in-week checks must be half-open; and two BarMarks at the same x silently stack in Swift Charts, which is why charts use `yStart`/`yEnd`.
- Notification report text is computed at schedule time and refreshed whenever `BudgetStore.revision` changes, so it is only as current as the app's last run. Accepted limitation; content extensions can't change the banner text.
- Expanding a plan reminder shows today's category grid through `FundseeNotifications`, a Notification Content Extension. It reads the App Group store when expanded, so the grid is live even though the banner isn't. `fundsee.reminder` appears in both `NotificationService.reminderCategoryID` and the extension's `Info.plist`; keep them equal. `UserNotificationsUI` must stay in the target's Frameworks phase: the code only uses a protocol from it, so autolinking drops it and the extension traps at launch, leaving a blank card.
- `FundseeNotifications` shows no localized strings of its own, so it has no string catalog. `CFBundleLocalizations` in its `Info.plist` is there so `Locale.current` matches the app and currency formats the same way.
- Plan reminders are scheduled as dated one-shots rather than repeating weekday triggers, because a repeating trigger can't skip a day overridden to another plan. The window is 14 days: it fits the engine's padding across a year boundary and at most 42 requests under the system's 64 pending limit. Reminders therefore stop if the app isn't opened for 14 days. Accepted limitation.
- Two devices can each add reminders to one plan and sync past the limit of 3, so `SyncDeduplication` trims to the oldest 3.
- There is no `AppIcon.appiconset`; the Icon Composer document `Fundsee/AppIcon.icon` is the only icon source.
- `DEVELOPMENT_TEAM` is intentionally empty. Simulator-only for now; devices and real CloudKit sync need a team plus the App Group and iCloud container registered.
- Localization keys are `Pascal.Case.Dotted`, never the English text. Strings with arguments use `String(localized: "Key.Path", defaultValue: "English with \(value)")` so the key stays symbolic and the English lives in one place. Plain SwiftUI literals (`Text("Tab.Today")`) take their English from the catalog's `en` entry.
- App Shortcut phrases live in `Fundsee/AppShortcuts.xcstrings`, keyed by the English phrase. The system requires that, so it is the one exception to symbolic keys. All phrases of one `AppShortcut` are a single entry, keyed by its first phrase, holding a `stringSet` of values; a separate key per phrase is never extracted, goes stale and loses its translations.
- App Intents run in the app process and must use `SharedModelContainer.current`, the same container the UI uses. A second CloudKit-mirrored container on the same store in one process is unsafe.
- Mutating intents finish with `IntentData.commit()`, which saves, reloads widgets, refreshes App Shortcut parameters and reschedules notifications itself. Siri can run an intent while no UI exists, so `ContentView`'s revision-driven reschedule can't be relied on.
- `SpendEntry` has no stable ID of its own, so `SpendRecordEntity.id` is the base64 JSON of its `persistentModelID`. Adding a `uuid` to `SpendEntry` would need a CloudKit schema change.
- The system allows at most 10 `AppShortcut`s and `FundsShortcuts` uses all 10, so a new one means retiring another. Every other intent is still available in Shortcuts.
- Siri AI (iOS 27.3 Developer Preview) can call only intents that conform to `ToolIntent`. Once an app has any tool, Siri stops using its App Shortcuts (Spotlight and the Action button still use them), so the tool set must cover every App Shortcut. The tools are listed in `SiriTools.swift`.
- `@AppIntent(.tool)`, `@AppEntity(.generable)` and `@Property(description:)` are iOS 27.3+, but the deployment target is 26.0. Existing intents therefore get `ToolIntent` through `@available(iOS 27.3, *)` extensions in `SiriTools.swift`. That produces the same metadata as the macro and keeps the intents available on 26. Only Siri-first types (`AssignPlansIntent`, `DayPlanAssignment`) are 27.3-only and use the macros directly. The project needs Xcode 27.3 to build.
- The tool set leaves out overlapping intents on purpose, so Siri picks reliably: "Check Budget Status" covers today's remaining and over-budget questions, "Check Affordability" covers per-category remaining, and "Set Plans for Days" covers single days and ranges. Icons, reminder editing, carryover and overall-budget getters, data export (it returns a file with nothing for Siri to say) and `LogPaymentIntent` aren't tools either. Their parameters must keep `description`s, which Siri uses to fill them.
- Only the Siri-first intents (`CheckAffordabilityIntent`, `AssignPlansIntent`) require device authentication (`authenticationPolicy = .requiresAuthentication`). Intents and entities from before Siri AI deliberately have none, so logging stays hands-free and existing Shortcuts and automations (Wallet, NFC, Apple Watch, CarPlay) keep running while the phone is locked. Don't add a policy to them.
- Siri skills live in `Fundsee/Skills.skillsbundle/Skills/<name>/SKILL.md`: frontmatter is only `name` (matching the folder) and a one-line `description`, the body is at most 10,000 characters, and the bundle holds no other files. Xcode compiles it into `Metadata.appintents/Skills.skillsc`. Skills and tools only work on a device built from Xcode or through internal TestFlight, never in the Simulator or for external testers.
- `QuickLogIntent` lives in `BudgetKit/Intents` because the Control Center control and the widget buttons need it in the widget extension. It runs in the foreground, so the system performs it in the app, where it hands a request to `AppNavigation` (also in BudgetKit) for `TodayView` to open the input sheet or the category picker. Widget buttons only open the app: the extension reads the store through a non-CloudKit container, so writing from it is unsafe.
- Spotlight indexes plans and the last year of records (`SpotlightIndex.refresh()`), rebuilt after every intent commit and every `BudgetStore.revision` change. Tapping a result runs `OpenRecordIntent` / `OpenPlanIntent`. `NSUserActivityTypes` in the app's `Info.plist` must list the activity types that `TemplateDetailView` and `SpendEntryEditorView` use to tell Siri what is on screen.
- `LogPaymentIntent` is meant for Wallet transaction automations. Without a category it reuses the category of the latest record whose note matches the merchant, so choosing a category once teaches it. It refuses payments in a currency other than the device's, rather than logging a foreign amount as local currency.
- `Localizable.xcstrings` exists in the app and widget targets. BudgetKit compiles into both, so any BudgetKit string must be present in both catalogs.
- `CloudKitSchema.ckdb` must start from `xcrun cktool export-schema --environment production` (team `YYM4Z6MU8F`, container `iCloud.com.tsubuzaki.Fundsee`), with only new fields added. `Decimal` maps to `DOUBLE`. Production fields can't be removed or retyped, so a hand-written file fails to import. Check it with `cktool validate-schema` before importing.
- Spending links to a category through `SpendEntry.categoryID` (the category's `uuid`); `categoryName` is only a snapshot. An entry whose category isn't part of that day's plan still matches by name, so switching a day's plan after logging keeps the tiles filled. Rows from before IDs existed are backfilled at launch with IDs derived from synced data (`DefaultData.legacyCategoryID`), so two devices upgrading at once write identical values instead of fighting over them in CloudKit. Never backfill with random UUIDs.
- Seeding can't wait for CloudKit (there is no reliable "first import done" signal), so a second device seeds before sync arrives. The seeded templates and categories therefore have fixed IDs (`seed.office`, `seed.office/0`, …), and `SyncDeduplication` merges copies at launch, on CloudKit imports and on foreground. The earliest `createdAt` wins, and only fields still at their defaults are filled from the losing copy. Ties with identical content are left alone, because two devices each deleting a different copy would lose both. Read settings through `.primary`, never `.first`.
- Weekly and monthly overall-budget entries are identified by `scope` alone; their `categoryName` is a localized label and must not be used for lookups.
- Weekly overall spending belongs to the month its week starts in, because that month carries the week's budget. Compare a month or year budget with `BudgetEngine.budgetedSpent(in:)`, not `spent(in:)`, which counts by date.
- Year totals leave out the budget of months before the first record (`BudgetEngine.trackingStart`), so months before the user had the app don't count as savings.
- The spending and plan sheets write through `ModelContext.commit`. It saves earlier pending edits first, so the rollback after a failed save undoes only the sheet's own change and trying again can't add a record twice.
- Settings, plan and onboarding screens report failed saves through the `saveFailed` environment binding, whose alert lives at the app root, because some of them save in `onDisappear`, when the screen can no longer present one. Sheets need their own `saveFailedAlert`, since the root can't present over them.
- Views get numbers from `BudgetStore` (in the environment), which caches one `BudgetEngine` per calendar year, padded by two weeks each side for carryover and boundary weeks. It invalidates on `ModelContext.didSave`, remote CloudKit changes, and foregrounding. Don't add whole-table `@Query`s for `SpendEntry` in views; spending history grows forever.
- Seeded template and category names are translated at insert time and then stored, so they are the user's data afterwards. `DefaultData.originalCategoryNames` keeps the pre-localization English names purely so the icon backfill still matches rows already on disk.

## User preferences (established in review, keep them)

- No comments in the source, including doc comments; write code that reads on its own instead. Anything genuinely non-obvious belongs in this file. `// MARK: -` section dividers are the one exception and stay.
- No em-dashes in user-facing copy.
- No status pills; convey state with progress bars and color.
- Toolbar Cancel/Done are label-less `Button(role: .cancel)` / `Button(role: .confirm)`.
- Navigation titles use `.toolbarTitleDisplayMode`, never `.navigationBarTitleDisplayMode`. The five tab roots are `.inlineLarge`; everything pushed or presented is `.inline`.
- Card/tile shadows appear in light mode only.

## Schemes

All schemes are shared, in `Fundsee.xcodeproj/xcshareddata/xcschemes`.

- **Fundsee** runs the app. Its launch arguments are pre-filled but disabled; tick them in the scheme editor instead of retyping.
- **FundseeWidgets** and **FundseeWidgets (Medium / Circular / Rectangular / Inline)** each run the extension in the Simulator's widget preview host, one per `WidgetFamily`. They differ only in the `_XCWidgetFamily` environment variable. Plain **FundseeWidgets** is `systemSmall`.

Adding a widget kind means updating `_XCWidgetKind` in all five.

## Working on this machine

Check UI changes on an existing iPhone simulator (the app is iPhone-only): build with `xcodebuild` by device ID, then launch, drive and screenshot with the T3 Device panel tools (`device_open`, `agent-device`, `device_screenshot`), not `simctl`. The app reads launch arguments that jump straight to a state; pass each one with `agent-device open --launch-args`:

- `-hasCompletedOnboarding YES`, `-onboardingStep N`, `-initialTab today|week|month|year|more`
- `-ringGuides YES` overlays the budget ring's outer edge, centerline and inner edge in thin red, for checking segment geometry.
- `-seedSampleData YES` fills the past 4 months with plausible entries; it skips today and any day that already has data, so it is safe on real data.
- `-AppleLanguages "(ja)"` (or `ko`, `zh-Hans`, `zh-Hant`) launches in that language, which is how the CJK layouts get checked.

`simctl uninstall` does **not** clear the data. The store lives in the App Group container (`group.com.tsubuzaki.Fundsee`), which survives uninstall; only `hasCompletedOnboarding` and friends go with the app container, so the app looks freshly installed while still holding old plans. To actually reset, delete `Library/Application Support/default.store*` from the group container under `~/Library/Developer/CoreSimulator/Devices/<device>/data/Containers/Shared/AppGroup/`.
