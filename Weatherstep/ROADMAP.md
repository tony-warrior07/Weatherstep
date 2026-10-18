# Weatherstep — Roadmap

Solo dev, agent-assisted, first real app, developed alongside a
Business@school team. Master plan — keep in the project repo, update as
you go.

---

## 1. Executive Summary

Weatherstep is an iOS/watchOS app combining low-power daily step tracking
with GPS workout sessions and a **duration-aware predictive weather
engine** — instead of showing current conditions, it estimates how long a
session will take and shows how weather will change across that specific
window, with live mid-session alerts if conditions shift.

## 2. Core Problem

Outdoor athletes currently check multiple disconnected sources — a weather
app, a trail app, their own memory of past conditions — to guess whether a
session will be comfortable and safe, and none of those sources account
for their specific route, duration, or personal tolerance for uncertainty.
Weatherstep's job is to answer "what am I actually walking into," tailored
to *this* session, in one place.

**Status: not yet validated with real target users.** This is the single
highest-priority open item — see Section 6.

## 3. Competitive Landscape (summary)

| Competitor | Overlap | Why Weatherstep differs |
|---|---|---|
| Epic Ride Weather | Duration/route-aware weather | Cycling-only, requires GPX import, no GPS tracker or pedometer |
| RunWeather (Iustin Nita) | Duration-tailored forecast, conditions scoring | Running-only, no walking/hiking, no background step tracking |
| RunWeather (Hyunsang Labs) | Visual outfit/gear advice | Pure forecasting widget, no GPS tracking, no Live Activities |
| Strava / AllTrails | General outdoor tracking | Social/route-library focused; no duration-aware weather prediction |

No competitor combines background pedometer + active GPS tracking +
proactive, mid-session weather alerts in one low-clutter utility — that
combination is the actual product bet.

## 4. Product Decisions (from mentor/team review)

- **Safety alerts vs. comfort forecasting, split:**
  - *Safety* (always on, not user-togglable): official government warnings,
    forecast-derived lightning, severe wind, extreme cold/heat, heavy rain,
    and reduced visibility. Weatherstep does not infer flash-flood risk from
    precipitation probability; flood wording is shown only when an official
    warning supplies it.
  - *Comfort forecasting* (opt-in/toggleable): the duration-tailored
    "sunny now, rain by mile 4" timeline — respects that some users prefer
    not knowing in advance.
- **Vendor-lock-in mitigation:** weather-fetching code sits behind an
  internal `WeatherProvider` protocol, not called directly from
  views/business logic, so a WeatherKit terms/pricing/availability change
  only touches one implementation file.
- **Rejected features, with reasoning:**
  - *Personalized clothing recommendations* — too many ungeneralizable
    variables per garment (a 3°C-rated shell vs. a 12°C-rated one);
    unrealistic data-entry burden on users.
  - *Crowd-sourced trail condition notes* — cold-start problem; only
    useful once there's data, only gets data once useful. Google Maps'
    transit-fullness feature is the cautionary precedent even at Google's
    userbase scale.
- **Parked, unvalidated (v3+ candidate):** terrain/plant differentiator
  combining GBIF (species occurrence records), SoilGrids (soil
  composition/drainage), and OpenStreetMap trail-surface tags to predict
  ground conditions ("likely muddy here after rain") and surface nearby
  plant life. Technically feasible, genuinely differentiated, zero
  validated user demand — gated behind real user research, not v1/v2.
- **Monetization: deliberately undecided.** To be revisited with the
  Business@school team/mentors once v1 is validated — purchase-once vs.
  subscription vs. free is an open question, not a default assumption.
  Apple's Standard EULA is used in the meantime (see PRIVACY.md /
  IMPRESSUM.md for what *is* settled regardless of monetization model).

## 5. Architecture Overview

| Component | Technology | Function |
|---|---|---|
| Daily Step Tracking | CoreMotion (`CMPedometer`) / HealthKit | Low-power daily step/distance/calorie counting |
| GPS Session Tracking | CoreLocation | Open Workout mode: elapsed time, distance |
| Predictive Session Weather | WeatherKit, behind `WeatherProvider` | Safety alerts + opt-in duration-tailored comfort timeline |
| Glanceable UI & Alerts | ActivityKit / WidgetKit | Lock Screen & Dynamic Island safety alerts |
| Dashboard | SwiftUI / Swift Charts | Step counter, activity-calories chart |
| Data residency | No Weatherstep backend (v1) | App data and preferences stay on-device; Apple HealthKit, WeatherKit, and MapKit receive only the service requests described in PRIVACY.md |

## 6. User Validation Plan (required before public product validation)

Talk to 10–15 real runners/hikers — not team members or mentors. One core
question: *"How do you currently decide whether conditions will be okay
for a session, and where does that process annoy you?"*

Suggested recruiting channels: local running/hiking clubs, r/trailrunning,
r/hiking, university sport groups. Capture: do they already check weather
before sessions, what tools they use today, whether getting caught out
mid-session has actually happened to them, and their gut reaction to the
safety/comfort split concept described in plain language (not a
prototype — a one-paragraph description is enough at this stage).

**Gate:** this research is still open. The debug implementation proceeded so
the app can be tested end-to-end, but Weatherstep must not claim that the
safety/comfort concept is validated until the interviews and findings exist.

## 7. Version Scope

### v1 — MVP (validates whether the app is worth continuing)
- Daily step count, distance, active calories — **code done; HealthKit opt-in
  and physical-device verification pending**
- ONE workout mode only — **running**
- Open Workout session tracking (GPS start/stop/elapsed/distance) — **done**
- User validation (Section 6) — **not done, gates the next item**
- Safety alerts (always on) plus official WeatherKit warnings and comfort
  forecasting (opt-in four-hour timeline), behind `WeatherProvider` — **code
  done; WeatherKit capability/runtime verification pending**
- Live Activity / Dynamic Island safety alerts — **code done; visual/device
  review pending**
- Live workout duration, distance, and session-step metrics using a hybrid
  CMPedometer/HealthKit strategy — **code done; device verification pending**
- Local safety notifications for newly detected session alerts, deduplicated per
  workout — **code done; OS delivery verification pending**
- Completed workout export to Apple Health as an `HKWorkout` record; Weatherstep
  does not write duplicate step samples — **code done; device verification
  pending**
- Next-1-hour forecast for open/no-goal sessions — **done in code**
- Basic dashboard: real HealthKit activity metrics, weather header, timeline,
  map, calorie chart, and quick-start button — **code done**
- Static (non-animated) weather-state theming — **done in code**
- Compliance baseline: bundled full Privacy Policy and Impressum screens,
  `PrivacyInfo.xcprivacy`, safety disclaimer, and working App Store privacy/GDPR
  preparation — **code/docs done; public URL, App Store Connect entry, and
  legal review pending**

**Timeline:** ~4–6 months part-time (10–15 hrs/week), or ~6–10 weeks near
full-time. Still the only version worth a hard timeline commitment.

### v2 — Round out core session features (only after v1 validated)
- Set Duration Goal mode, Create New Route mode, 7-Day Goal Graph
- Animated weather-adaptive background
- Refined outfit-advice logic (plain conditions, not per-garment)

**Timeline:** ~4–6 weeks.

### v3 — Route library & retention features
- Re-use Saved Route, elevation/splits, ghost-pace comparison
- Improved Session History Log
- **Terrain/plant differentiator candidate**, if v1/v2 usage data or user
  interviews support it

**Timeline:** ~6–8 weeks.

### v4 — Platform expansion & social
- watchOS companion app, leaderboard preview, media controls
- **GDPR work becomes mandatory here** if leaderboard/cloud sync ships —
  a backend processing cross-user data is a materially different
  compliance situation than v1–v3's on-device-only model

**Timeline:** ~8–12 weeks.

## 8. Cumulative Timeline (part-time pace)

| Version | Adds | Est. duration | Running total |
|---|---|---|---|
| v1 | MVP + weather hook, App Store submission | 4–6 months | 4–6 months |
| v2 | Duration goals, routes-lite, animated UI | 4–6 weeks | ~5–7.5 months |
| v3 | Route library, retention, maybe terrain | 6–8 weeks | ~6.5–9.5 months |
| v4 | watchOS, social, real GDPR compliance work | 8–12 weeks | ~8.5–12.5 months |

## 9. Risk Register

| Risk | Mitigation |
|---|---|
| WeatherKit pricing/availability changes | `WeatherProvider` abstraction (Section 4) |
| Building v2+ before validating v1's core hook | Hard gate in Section 6 |
| Solo-dev scope creep (chart polish, Liquid Glass, tooltips) | Milestone discipline in TASKS.md; park extras explicitly |
| Budget constraints delay Apple Developer Program / WeatherKit | Free-tier dev confirmed sufficient until WeatherKit milestone specifically |
| Monetization model undecided | Explicitly deferred to team/mentor discussion, not blocking v1 build |
| Compliance gaps at submission time | TASKS.md compliance checklist, reviewed before first public TestFlight |

## 10. Tooling & Workflow

- **Xcode** — home base: building, simulator, entitlements, signing, App
  Store submission.
- **OpenCode (local models via LM Studio)** — in-editor agent inside Xcode
  (ACP) and VS Code, routine/boilerplate work.
- **Claude Code (VS Code)** — supplement for harder Apple-framework work
  (HealthKit, WeatherKit, ActivityKit).
- `TASKS.md` kept in sync with actual progress; git from commit #1,
  feature branches, diff review before merging; `DECISIONS.md` for
  non-obvious calls, periodically re-read to catch agent scope creep.

## 11. Open Decisions (revisit, don't forget)

- Monetization model (purchase vs. subscription vs. free) — team/mentor
  discussion pending
- Legal form for Impressum (individual vs. UG/GmbH via Business@school) —
  using individual template for now, upgrade later if the team
  incorporates
- Public Privacy Policy host (GitHub Pages vs. personal domain) —
  `docs/privacy.html` is prepared; the GitHub account issue must be resolved
  or another HTTPS host selected before submission
- Apple Developer Program membership and WeatherKit capability — pending;
  simulator/provider mapping is not runtime entitlement verification
- Whether the Business@school team ultimately uses Weatherstep as their
  phase 3 product, or Tony continues it independently either way (mentors
  explicitly said: keep building regardless)
