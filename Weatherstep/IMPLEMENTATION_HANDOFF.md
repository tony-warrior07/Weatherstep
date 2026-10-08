2026-10-06:
- Roadmap §7 v1 (location-driven static weather theming + Live Activity / Dynamic Island safety alerts): implementation work completed.
  - WeatherProvider abstraction + 3 conformances (Mock/OpenMeteo/WeatherKit) and WeatherStore wiring already on disk before this session.
  - Live Activity types in shared `WeatherstepActivity/` folder: `SafetyAlert.swift`, `WorkoutActivityAttributes.swift`, `SafetySeverity+Style.swift`.
  - `LiveActivityController.swift` in app target; `WeatherstepWidgets/` Widget Extension (bundle + `WorkoutLiveActivity.swift`) already present and compiled into the app.
  - App-side lifecycle is wired: `RootView` owns `LiveActivityController`, starts/updates on session tracking, ends on stop, and reconciles orphaned activities on launch; mid-session weather refresh every 5 minutes; alert banner driven by `SafetyAlertBanner.swift`.
  - `WeatherKitProvider` compiles; no entitlements added yet (WeatherKit runtime-fails until Apple Developer Program + capability, per TASKS.md Phase 0).

- Open-Meteo privacy language added to `PRIVACY.md §2(b)` (approximate location, sent only for the weather forecast; WeatherKit named as the intended v1 release source; Open-Meteo is the dev/test source).

- Documentation updated:
  - `TASKS.md`: Phase 0 mark updated.
  - `DECISIONS.md`: dated 2026-10-06 entries recorded (provider abstraction + 3 sources, fallback order, WeatherKit runtime failure until entitlement, palette is a Theme.swift change only, shared activity-attributes folder, live-activity wiring in RootView, PRIVACY.md §2(b) Open-Meteo update, SKIPPED ROADMAP §6 user-validation gate as a dated deviation, and the DEBUG prefilled @State decision).
  - `ROADMAP.md §7`: Milestone C marked DONE; Milestone D marked STARTED.

- Tests: skipped per user request. Confirmed the WeatherStore tests reference source types that exist in the codebase; the optional external WeatherKit test file has not been added.

- Build: `xcodebuild Weatherstep Debug iOS Simulator` succeeded (unsigned), including the WeatherstepWidgets extension. This was the verification step requested in this session.

Remaining from the original plan, still open and not blocking the build here:
- `WeatherstepTests/WeatherSourcePreferenceTests.swift` does not appear in the active target — file exists on disk but was checked in as excluded (last pbxproj changes before this session). Release/device signing is also guarded by TASKS.md Phase 0 (paid Apple Developer Program not yet in place).
- `PRIVACY.md` still has placeholder legal identity fields and is draft legal text — flagged in the doc itself and in TASKS.md §4.
- ROADMAP §6 user-validation gate remains skipped (logged as a deviation) — that gate was the pre-condition the original plan attached to the WeatherKit integration milestone.
