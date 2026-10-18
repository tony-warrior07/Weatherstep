# Weatherstep Implementation Handoff

**Last updated:** 2026-10-13
**Repository:** `/Users/tonyl/Projects/Weatherstep`
**Purpose:** continue the safety/comfort notifications, Live Activity, Dynamic Island, CMPedometer, HealthKit, and workout-route work from a Mac with Xcode access.

## Important current status

The v1 implementation pass is complete using **Xcode 27.0 (27A5194q)** and the **iOS 27.0 iPhone 17 Pro Max simulator**. The app/widget test build succeeds, and **130 Swift Testing tests across 15 suites pass** using the simulator's direct `xctest` runner. The code now includes official WeatherKit warning mapping, WeatherKit-only Release selection, real opt-in HealthKit daily metrics, a four-hour comfort timeline, a dedicated Settings/legal surface, and a privacy manifest.

Normal `xcodebuild test` was retried on 2026-10-13 with a long timeout and reached test launch, but remains blocked by the local Xcode/CoreSimulator service connection (`DTServiceHubClient failed to bless service hub`); the test runner hung before establishing its app-host connection. The direct runner loads the same built test bundle with the app dylib, but does not verify app-host launch or UI integration. See the reproducible command below.

Physical-device HealthKit permissions/route writing, motion, notification delivery, and Lock Screen/Dynamic Island behavior remain unverified. Checkboxes in `TASKS.md` distinguish implemented behavior from these device checks.

The repository already had uncommitted work before this session. Preserve it. Do not reset or clean the working tree before reviewing `git status` and `git diff`.

### Changes in the Mac continuation

- Corrected the async SDK call to `HKWorkoutBuilder.addSamples(_:)`.
- Updated HealthKit/notification test doubles and session-scoped call sites, and repaired a missing `throws` declaration.
- Removed the deprecated notification authorization `.timeSensitive` option; the entitlement and severe-alert interruption level provide time-sensitive delivery.
- Included message changes in notification versioning, as required by the event-change contract.
- Preserved each source's highest valid observed step count during final reconciliation. Successful empty HealthKit queries yield zero; errors remain nil.
- Made completed exports idempotent before authorization, and kept a route retry's authorization failure in the “workout saved; route failed” state.
- Added injectable route-preference defaults for deterministic sensor tests; tests use fake pedometers and no location services.
- Bound active-workout weather requests to one hour. Kept the provider's inclusive next-hour endpoint and corrected its older test expectation.
- Made Live Activity expiry respect the weather timestamp even when newer sensor heartbeats arrive. Added compact/minimal/completed preview definitions and fixed freshness in existing preview fixtures.
- Added coverage for comfort thresholds/opt-in/priority, notification versions/races/retries/tap routing, step reconciliation and old callbacks, route filtering/preferences, export journaling/concurrency, shared Codable state, timer formatting, and update throttling.
- Added `.gitignore` for generated `.build/` contents; preserved existing build artifacts and prior source work.
- Added official WeatherKit warning/attribution mapping with stable provider-neutral IDs; unknown or non-English warnings remain visible instead of being guessed or suppressed.
- Added real HealthKit distance/active-energy/hourly reads behind an explicit Settings opt-in; removed generated dashboard calorie data and added honest empty/error states.
- Added the dedicated Settings tab, four-hour comfort timeline, offline legal document views, safety disclaimer, `PrivacyInfo.xcprivacy`, and hosting/App Store/GDPR preparation documents.

---

## Product requirements

### Workout steps and HealthKit

1. `CMPedometer` is the low-latency live source for steps while an Open Workout is running.
2. The app UI and Live Activity should update from the live pedometer value without waiting for HealthKit.
3. HealthKit is queried periodically during the workout as a fallback/comparison source. Apple Watch-delayed samples may make the HealthKit number larger than the live phone value.
4. At the end of a workout, query both sources again and retain the best/reconciled number in Weatherstep's local summary.
5. Save one workout to Apple Health containing:
   - workout activity type;
   - start/end dates and duration;
   - GPS distance;
   - the recorded GPS route when the user has enabled route export and permission exists.
6. Do **not** write the session step count as a separate HealthKit step sample. Apple Health receives steps from the phone/watch and an extra overlapping sample would double count.

### Safety and comfort

- Safety alerts are always evaluated and are not user-toggleable.
- Safety events can produce audible/banner notifications while the user is working out.
- Comfort forecasting is opt-in. Comfort notifications are passive/list-only and lower priority than safety.
- If a safety alert exists, suppress comfort notifications until the safety condition is gone.
- Identical events must be deduplicated for the current workout; an event that disappears and later returns is a new event.

### Live Activity

- The workout Live Activity must render on the Lock Screen and Dynamic Island.
- The date-based timer must continue ticking while the app is suspended.
- Live state should include duration, distance, steps, weather, and the most important alert.
- Safety must outrank comfort in the Live Activity.
- Ending a workout must freeze the timer using an end date and leave the final activity visible briefly.
- Starting a new workout must never be affected by orphan cleanup or async work from the previous workout.
- A future activity should be implementable by defining attributes, mapping state to a generic presentation model, and registering one widget.

---

## What was already present before this session

These parts were in the working tree before the latest edits:

- Weather provider abstraction with WeatherKit, Open-Meteo, and deterministic mock providers.
- `WeatherStore` with forecast loading, source fallback, safety alert evaluation, and weather-driven UI palette.
- `SafetyEvaluator` with lightning, wind, heat, cold, heavy-rain, and fog rules.
- In-app `SafetyAlertBanner` used by dashboard/workout UI.
- An initial `SafetyNotificationCoordinator` with authorization, foreground presentation, and per-session deduplication.
- An initial `LiveActivityController` that requested/updated/ended `WorkoutActivityAttributes` activities.
- A WidgetKit extension with `WorkoutLiveActivity` for Lock Screen/Dynamic Island.
- A first reusable `ActivityTemplate` abstraction.
- Background location mode and locked-screen location tracking configuration.
- CMPedometer live callbacks, periodic HealthKit step queries, and completed-workout export scaffolding.
- HealthKit workout-export tests and notification tests.

---

## What was changed in the latest implementation pass

### Shared alert model

Files:

- `WeatherstepActivity/SafetyAlert.swift`
- `Weatherstep/Weather/ComfortEvaluator.swift`
- `Weatherstep/Weather/SafetyEvaluator.swift`
- `Weatherstep/Weather/WeatherStore.swift`

Changes:

- Added `WeatherAlertCategory` with safety/comfort categories.
- Added optional alert occurrence metadata and notification versioning.
- Added `ComfortEvaluator` for near-term rain/snow, temperature-change, and wind-change advisories.
- Added opt-in `WeatherStore.comfortUpdatesEnabled` persistence.
- Added separate `comfortAlerts`, `sessionAlerts`, `activityAlert`, and `forecastLoadedAt` state.
- Changed the heavy-rain safety rule to use an explicit `.heavyRain` condition instead of treating two high precipitation probabilities as proof of flooding. Precipitation probability alone is not rainfall amount or flood risk.

### Notifications

File:

- `Weatherstep/SafetyNotificationCoordinator.swift`

Changes:

- Replaced the initial safety-only coordinator with a safety/comfort pipeline.
- Safety and comfort use different notification categories and interruption levels.
- Severe safety uses time-sensitive delivery; warning safety uses active delivery; comfort uses passive/list delivery.
- Notification requests include session and alert metadata.
- Authorization callbacks are guarded by session ID and authorization-generation token.
- Notification requests use unique IDs so changed alert versions do not overwrite unrelated pending requests.
- Foreground notifications remain visible.
- Tapping a notification posts `Notification.Name.openWeatherstepWorkout`, which selects the workout tab.
- Pending notifications are removed when their alert disappears or when the session ends.

### Live Activity and reusable template

Files:

- `Weatherstep/LiveActivityController.swift`
- `WeatherstepActivity/WorkoutActivityAttributes.swift`
- `WeatherstepActivity/WorkoutElapsedTime.swift`
- `WeatherstepActivity/SafetySeverity+Style.swift`
- `WeatherstepWidgets/ActivityTemplate.swift`
- `WeatherstepWidgets/WorkoutLiveActivity.swift`
- `WeatherstepWidgets/WeatherstepWidgetsBundle.swift`

Changes:

- Added a session ID to activity attributes.
- Added optional weather update timestamp and a pure `WorkoutActivityUpdatePolicy`.
- Added stale-weather/stale-activity presentation behavior.
- Added a generic presentation model with configurable style, metric count, detail display, alert treatment, deep link, timer, and metrics.
- Added a route for future activities to reuse the same template.
- Added a completed timer formatter.
- Added safety/comfort tint handling.
- Dynamic Island compact/minimal/expanded and Lock Screen views now share the same presentation template.
- Orphan activity cleanup captures activities before reconciliation and is intended to happen before a new session starts.

### CMPedometer, route capture, and HealthKit

Files:

- `Weatherstep/WorkoutSessionManager.swift`
- `Weatherstep/WorkoutRoutePoint.swift`
- `Weatherstep/HealthKitManager.swift`
- `Weatherstep/HealthKitWorkoutExporter.swift`
- `Weatherstep/WorkoutCoordinator.swift`
- `Weatherstep/RootView.swift`
- `Weatherstep/WorkoutSessionView.swift`
- `Weatherstep/Info.plist`
- `Weatherstep/Weatherstep.entitlements`

Changes:

- Added a `SessionPedometer.querySteps` boundary and final CMPedometer query.
- Added session route-point value storage and route capture from accepted Core Location fixes.
- Added a persisted “Attach GPS route to Apple Health workout” preference.
- Replaced the original callback-only HealthKit workout save with an async `HKWorkoutBuilder`-based export design.
- Added route export using `HKWorkoutRouteBuilder`, with 500-point batches.
- Added export journaling so retrying a failed route does not create another workout.
- Added session-scoped `WorkoutCoordinator` to own sensor callbacks, weather refresh, HealthKit comparison, notifications, Live Activity updates, and final export independently of tab view lifetime.
- Added workout deep-link handling and export/permission status UI.
- Added the route-export and notification usage configuration to the app files.

---

## Original compile/API risk checklist (resolved on the Mac)

The following is the original Linux-session checklist, retained for context. Items 1, 2, and 4–8 are resolved by compilation and test repairs. Item 3's real-device authorization semantics still need the manual checks below. Both targets compile all four shared Activity files, and the widget target compiles only shared/widget sources. No global actor-isolation setting was removed.

### 1. Update HealthKit test doubles for the changed callback type

`HealthStepStore.fetchStepCount` was changed from `(Double) -> Void` to `(Double?) -> Void` so query errors can remain distinguishable from a real zero. Update the mock in `WeatherstepTests/HealthKitManagerTests.swift` and any other conformers to use `Double?` and update assertions as needed.

### 2. Verify HealthKit async APIs against the selected SDK

Compile `Weatherstep/HealthKitWorkoutExporter.swift` and adjust exact signatures for:

- `HKHealthStore.requestAuthorization(toShare:read:)` async availability;
- `HKWorkoutBuilder.beginCollection`, `addMetadata`, `add`, `endCollection`, `finishWorkout`, and `discardWorkout`;
- `HKWorkoutRouteBuilder.insertRouteData` and `finishRoute(with:metadata:)`;
- `HKQuery.predicateForObjects(from:)` and metadata predicates;
- `HKWorkoutConfiguration` and `HKWorkoutBuilder` availability for the app deployment target.

If the SDK requires callback wrappers, keep the `WorkoutHealthStore` protocol async and adapt only the production store.

### 3. Verify HealthKit authorization semantics

`requestAuthorization` completion means the prompt completed; it does not by itself guarantee every requested write type. Confirm workout and route authorization behavior on a real device. Route export failure must leave the workout saved and expose a retryable “route failed” state.

### 4. Verify ActivityKit signatures and availability

Compile the following files in both app and widget targets:

- `WorkoutActivityAttributes.swift`
- `SafetyAlert.swift`
- `SafetySeverity+Style.swift`
- `LiveActivityController.swift`
- `WorkoutLiveActivity.swift`
- `ActivityTemplate.swift`

Check `ActivityContent`'s `relevanceScore` initializer, `Activity.activityState`, `DynamicIsland` modifiers, stale behavior, and WidgetKit `widgetURL` support in the installed SDK. Keep all shared data types Codable/Hashable and free of app-only dependencies.

### 5. Verify the Widget Extension target membership

The Xcode project uses synchronized folder groups. Confirm these files compile into the widget extension:

- `WeatherstepActivity/SafetyAlert.swift`
- `WeatherstepActivity/WorkoutActivityAttributes.swift`
- `WeatherstepActivity/SafetySeverity+Style.swift`
- `WeatherstepActivity/WorkoutElapsedTime.swift`
- `WeatherstepWidgets/ActivityTemplate.swift`
- `WeatherstepWidgets/WorkoutLiveActivity.swift`
- `WeatherstepWidgets/WeatherstepWidgetsBundle.swift`

Confirm app-only files do not accidentally enter the extension.

### 6. Check default-actor isolation warnings/errors

The app target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. Shared ActivityKit data is intentionally `nonisolated`. Keep UI/service coordinators on `@MainActor`; do not solve warnings by removing actor isolation globally.

### 7. Fix the test helper protocol implementation

`SessionPedometer` now has a default `querySteps` implementation, so existing mocks should compile. Add explicit mock query values where final CMPedometer reconciliation is tested.

### 8. Check app-side imports

`RootView` uses `UIApplication.openSettingsURLString`. If the SDK does not make UIKit available transitively through SwiftUI, add `import UIKit` to `RootView.swift`.

---

## Mac/Xcode verification sequence

Run these commands in Terminal on the Mac from the repository root.

### Select Xcode

Use the installed application that contains the required iOS SDK. Examples:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
# or, if the project uses the beta SDK:
sudo xcode-select -s /Applications/Xcode-beta.app/Contents/Developer
xcode-select -p
xcodebuild -version
xcrun simctl list devices available
```

Do not change the project deployment target merely to make the build work. First use the Xcode version expected by the project (`LastUpgradeCheck = 2700`, iOS deployment target 26.6 in the current project).

### Inspect schemes and targets

```sh
xcodebuild -project Weatherstep.xcodeproj -list
```

Expected schemes include `Weatherstep` and `WeatherstepWidgets`.

### Build the app and extension

Replace the simulator name with one actually installed:

```sh
xcodebuild \
  -project Weatherstep.xcodeproj \
  -scheme Weatherstep \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
  -derivedDataPath .build/xcode \
  build

xcodebuild \
  -project Weatherstep.xcodeproj \
  -scheme WeatherstepWidgets \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
  -derivedDataPath .build/xcode \
  build
```

The app scheme should build/embed the extension. The second command is useful for isolating WidgetKit compiler errors.

### Run tests

```sh
xcodebuild \
  -project Weatherstep.xcodeproj \
  -scheme Weatherstep \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
  -derivedDataPath .build/xcode \
  test
```

If the scheme auto-creates a test plan and does not run the tests as expected, use:

```sh
xcodebuild -project Weatherstep.xcodeproj -scheme Weatherstep \
  -showTestPlans
```

### Verified fallback for the local Xcode test-service failure

Run from the repository root with an iOS simulator already booted. This executes the built unit-test bundle directly inside the simulator, bypassing Xcode's failing service-hub/app-host launch path:

```sh
xcodebuild -quiet -project Weatherstep.xcodeproj -scheme Weatherstep \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' \
  -derivedDataPath .build/xcode-test build-for-testing

DEVELOPER="$(xcode-select -p)"
RUNTIME="$(xcrun simctl getenv booted IPHONE_SIMULATOR_ROOT)"
APP="$PWD/.build/xcode-test/Build/Products/Debug-iphonesimulator/Weatherstep.app"
SIMCTL_CHILD_DYLD_LIBRARY_PATH="$APP:$DEVELOPER/Platforms/iPhoneSimulator.platform/Developer/usr/lib" \
SIMCTL_CHILD_DYLD_FRAMEWORK_PATH="$DEVELOPER/Platforms/iPhoneSimulator.platform/Developer/Library/Frameworks" \
  xcrun simctl spawn booted "$RUNTIME/Developer/usr/bin/xctest" \
  "$APP/PlugIns/WeatherstepTests.xctest"
```

Latest result: **130 tests in 15 suites passed**. The initial XCTest “Executed 0 tests” line is expected: these are Swift Testing tests, whose discovery/results follow it. No successful app-host `.xcresult` was produced by this fallback.

### Run static checks

```sh
git diff --check
xcodebuild -project Weatherstep.xcodeproj -scheme Weatherstep \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max' analyze
```

---

## Automated coverage and remaining integration checks

The unit cases below are covered by the passing suite. Widget visual review, actual OS delivery/permission handling, and app-host integration are still manual/device checks rather than claims made by unit tests.

### Comfort evaluator

- Clear now → rain next hour creates one comfort alert.
- Existing precipitation does not create a duplicate rain alert.
- Five-degree apparent-temperature change creates warming/cooling alert.
- Wind change below the safety threshold creates a comfort alert.
- Safety events remain separate from comfort events.
- Stable forecast input produces stable IDs/version values.

### Notification coordinator

- Identical safety alert is delivered once per session.
- Changed severity/title/message/effective occurrence is delivered again.
- Alert disappearance removes only its pending request.
- Alert reappearance is deliverable again.
- Comfort delivery is suppressed when safety is present.
- Comfort delivery works only when the preference is enabled.
- A delayed authorization callback from an old session is ignored.
- Ending session A cannot clear pending state for session B.
- Foreground safety uses banner/list/sound; foreground comfort uses list only.
- Notification tap posts the workout deep-link event.

### CMPedometer/session manager

- Live CMPedometer callback updates session steps.
- Query result is used during final reconciliation.
- A delayed callback from an old session is ignored.
- Route samples reject invalid/noisy/out-of-window locations.
- Route samples stop after the session ends.
- Route preference controls whether points are retained.
- Summary preserves route points and both step-source values.

### HealthKit exporter

- Exported value payload has no steps; production sample-writing code was also reviewed (only distance is added). Actual Apple Health duplicate-sample verification remains a device check.
- Workout saves exactly once on repeated export attempts.
- Route saves after workout save.
- Route failure does not create a second workout on retry.
- Exporter recovers an existing workout ID through the mocked metadata lookup when the local journal is missing; actual HealthKit lookup remains a device check.
- Permission denial leaves the local completed summary intact.
- Empty route still saves the workout normally.
- Export status distinguishes workout failure from route failure.

### Activity state/template

- Codable round trip with alert, comfort event, no weather, and completed end date.
- Update policy ignores sub-threshold metric changes but pushes safety changes.
- Completed timer is stable and does not use a future ticking interval.
- Stale weather is labeled rather than shown as current.
- Preview definitions compile for Lock Screen (alert and completed), Dynamic Island expanded, compact, and minimal states; **visual review remains pending**.
- Confirm the widget and app decode the exact same shared types.

---

## Device/manual verification checklist

The simulator is useful for UI/compiler checks but cannot fully validate motion, HealthKit, route writing, notification authorization, or Dynamic Island behavior. Use a physical iPhone with a development-signed build.

1. Grant When In Use location permission.
2. Grant Motion & Fitness permission.
3. Grant HealthKit read step access and write workout/distance access.
4. Grant route access if prompted.
5. Start a workout.
6. Lock the phone and confirm:
   - timer continues;
   - Live Activity remains visible;
   - location indicator is expected;
   - route samples continue when permitted.
7. Use the DEBUG mock weather source to trigger thunderstorm, severe wind, heat, cold, heavy rain, fog, rain-ahead, and temperature-change conditions.
8. Confirm one safety notification per event version.
9. Confirm comfort notifications are absent until the toggle is enabled.
10. Confirm safety suppresses comfort notifications.
11. Stop the workout.
12. Confirm the activity freezes and dismisses according to its policy.
13. Confirm the workout appears in Apple Health with distance and duration.
14. Open the workout in Apple Health and verify the route map is attached.
15. Verify no duplicate step sample was added by Weatherstep.
16. Retry after temporarily denying route permission; verify only the route is retried.
17. Force-quit/relaunch during a workout and confirm orphan Live Activity cleanup does not terminate a newly started workout.
18. Start a second workout immediately after stopping the first and confirm notification/activity/export state remains session-specific.

---

## Future Live Activity template workflow

To add a new activity later:

1. Add a new `ActivityAttributes` type under `WeatherstepActivity/`.
2. Keep attributes and `ContentState` `Codable`/`Hashable` and free of app-only types.
3. Add a small controller under the app target that owns request/update/end for that activity.
4. In the widget extension, create a mapper returning `LiveActivityPresentation`.
5. Call:

```swift
LiveActivityTemplate.makeLockScreenView(presentation: presentation)
LiveActivityTemplate.makeDynamicIsland(presentation: presentation)
```

6. Customize only `ActivityStyle` or pass a local style value.
7. Add the new widget to `WeatherstepWidgetsBundle`.
8. Add preview states and Codable tests.
9. Register the app-side lifecycle with `WorkoutCoordinator` or a separate coordinator.

Do not duplicate the Lock Screen/Dynamic Island layout in the new activity file.

---

## Repository cleanliness

At handoff time, `git status` showed pre-existing and new uncommitted changes, including:

- modified app, weather, activity, test, and project files;
- deleted/recreated `Weatherstep/IMPLEMENTATION_HANDOFF.md`;
- new coordinator, comfort, route, exporter, and template files;
- an untracked `.build/dd/` directory generated by a previous build attempt.

Before committing, inspect:

```sh
git status --short
```

Generated `.build/dd/` and the new `.build/xcode-app/`, `.build/xcode-widget/`, and `.build/xcode-test/` outputs are ignored, not deleted. Two previously tracked `.build` marker files remain tracked. Stage only source, test, project, and documentation files that belong to this feature.

## Recommended next action

Treat the DTServiceHub/app-host failure as a local Xcode/CoreSimulator issue to
investigate separately; the direct simulator runner is currently the verified
automated fallback. Next perform the physical-device checklist above. Prioritize
WeatherKit entitlement/runtime access, route-permission denial/retry,
locked-screen motion/GPS updates, safety-versus-comfort delivery, immediate
stop/start session isolation, and the new Settings/legal screens. Review the
Lock Screen/Dynamic Island previews visually. The compile/unit-test pass is
complete; real HealthKit, WeatherKit, and ActivityKit behavior is the next
integration gate.
