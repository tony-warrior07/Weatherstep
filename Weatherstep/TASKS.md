# Weatherstep — TASKS

Granular checklist. Check off as you go; keep in sync with DECISIONS.md.

2026-10-13 implementation continuation: app/widget build-for-testing succeeds,
the direct simulator runner passes 130 tests across 15 suites, and privacy
resources validate. Normal `xcodebuild test` still reaches test launch but is
blocked by the local DTServiceHub service-hub connection before the app-host
runner establishes its connection (see IMPLEMENTATION_HANDOFF.md).
Implementation checkmarks below do not imply physical-device or WeatherKit
entitlement verification.

## Phase 0 — Setup
- [x] Xcode installed, empty SwiftUI project builds and runs on simulator
- [x] Git repo initialized, first commit
- [ ] Apple Developer Program paid membership (needed before WeatherKit,
      external TestFlight, and App Store submission — not before)

## Phase 1 — Core MVP (dev)
- [x] Learn just enough Swift/SwiftUI to read agent output
- [x] Scaffold project, prove HealthKit permission + step read works
- [x] Basic Dashboard: real HealthKit step count, distance, active calories,
      calories-by-hour chart, weather header, and quick-start button
- [x] GPS session tracking (Open Workout mode only) — WorkoutSessionManager
      + WorkoutSessionView
- [x] Hybrid session steps: live CMPedometer updates with HealthKit
      reconciliation/fallback; do not write duplicate step samples to HealthKit
- [x] Export each completed workout to Apple Health as an `HKWorkout` record
- [x] Locked-screen workout tracking configuration: location background mode,
      motion/HealthKit permission descriptions, and date-based Live Activity timer
- [x] Tab navigation between dashboard/workout (confirm this was an
      intentional follow-up request vs. agent scope creep — see
      DECISIONS.md 2026-09-07 entry)

## Phase 2 — Validation (product gate; implementation may proceed in debug)
- [ ] Write a short interview script (see ROADMAP.md Section 6)
- [ ] Recruit 10–15 real runners/hikers (not team/mentors)
- [ ] Conduct interviews, write up findings in a short notes doc
- [ ] Decide: does the safety/comfort split concept land as-is, or need
      adjustment, before building it

## Phase 3 — Weather engine
- [x] Design safety-vs-comfort weather split in detail (what counts as a
      "safety" condition vs. "comfort"); user validation of this decision is
      still open in Phase 2
- [x] Build `WeatherProvider` protocol/interface (one function, e.g.
      `fetchForecast(for:duration:)`) before touching WeatherKit directly
- [x] Implement a WeatherKit-backed conformance to `WeatherProvider`
      (compiles; runtime access still needs paid membership/capability)
- [x] Map WeatherKit government-issued alerts into provider-neutral official
      safety alerts with source/details links; retain heuristics without
      inferring flash-flood risk from precipitation probability
- [x] Wire up safety alerts (always-on) using the provider
- [x] Opt-in next-hour comfort advisories and passive notifications, suppressed
      by safety alerts
- [x] Wire up four-hour comfort forecasting timeline with a dedicated Settings
      tab and persisted opt-in toggle
- [x] Add next-1-hour forecast for Open Workout sessions
- [x] Live Activity / Dynamic Island safety alert UI with duration, distance,
      session steps, weather, and completed-session timer freeze
- [x] Local safety notifications with per-session alert deduplication
- [x] Reusable Live Activity presentation template for additional activity types
- [x] Dashboard polish: weather header, official-provider attribution,
      plain-conditions outfit advice, static weather theming, and no
      per-garment personalization (rejected, see ROADMAP.md Section 4)

## Phase 4 — Compliance (before first public TestFlight)
- [x] Add `PrivacyInfo.xcprivacy` to the app target (declares `UserDefaults`
      reason `CA92.1` and tracking disabled)
- [ ] Fill out App Privacy Nutrition Label in App Store Connect (Health &
      Fitness + Location categories; not linked to identity; not used for
      tracking)
- [ ] Host PRIVACY.md content as a web page with a stable URL (needed for
      App Store Connect submission field); `docs/privacy.html` is prepared,
      but the host is intentionally undecided
- [x] Add in-app Privacy Policy and Impressum screens (Settings → Privacy &
      Legal) using the bundled Markdown documents
- [x] Add the safety-disclaimer language to Settings and directly below active
      safety alerts
- [x] Replace the draft document's personal-data placeholders with the current
      controller details; legal publication/review is still pending
- [ ] Before monetizing or scaling past a small TestFlight group: get
      Privacy Policy, Impressum, and any future ToS reviewed by a lawyer

## Phase 5 — Testing & Launch
- [x] Repair Apple SDK/test API mismatches and add safety/comfort, step/route,
      export-retry, and Live Activity policy regression coverage
- [x] Build app and widget targets, build test bundle, and run static analysis
- [x] Run 130 unit tests in the simulator (direct `xctest` runner)
- [ ] Restore normal Xcode app-host test execution after local DTServiceHub failure
- [ ] Visually review Lock Screen and all Dynamic Island preview variants
- [ ] Verify motion/GPS while locked, HealthKit workout/route writes and route
      retry, OS notifications, and immediate stop/start isolation on an iPhone
- [ ] TestFlight to 5–10 real runners/hikers
- [ ] Fix issues found in testing
- [ ] Submit to App Store

## Housekeeping (DECISIONS.md)
- [x] Dedupe the duplicate 2026-09-05 entry (ActivityCaloriesChartView
      background color, logged twice)
- [ ] Confirm the 2026-09-07 TabView/navigation addition was requested,
      not the agent overriding the "no navigation yet" instruction from
      the WorkoutSessionView prompt

## Not scheduled (v2+, see ROADMAP.md)
- [ ] Set Duration Goal mode
- [ ] Create New Route mode
- [ ] 7-Day Goal Graph
- [ ] Animated weather-adaptive background
- [ ] Route reuse, elevation/splits, ghost-pace
- [ ] watchOS companion app
- [ ] Leaderboard preview
- [ ] Terrain/plant differentiator (gated behind validation)
- [ ] Monetization implementation (gated behind team/mentor decision)
