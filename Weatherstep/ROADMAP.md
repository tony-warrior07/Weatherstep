# Weather-Predictive Workout Tracker — Roadmap

Solo dev, agent-assisted, first real app. This is the master plan: keep this file
(or its contents, moved into `TASKS.md`) in the project repo and update it as you go.

---

## Tooling

- **Xcode** — home base. Required for building, simulator, entitlements
  (HealthKit/WeatherKit/ActivityKit), signing, and App Store submission.
- **OpenCode (local models via LM Studio)** — in-editor agent, works inside
  Xcode (ACP) and VS Code. Use for routine/boilerplate work.
- **Claude Code (VS Code)** — supplement for the harder Apple-framework work
  (HealthKit entitlements, ActivityKit lifecycle, WeatherKit async APIs) where
  local model reliability is weaker.
- **VS Code** — secondary editor for review/diffs/lighter edits.

## Workflow

- `TASKS.md` in the repo root — phase checklists, agent reads/updates it each session.
- Git from commit #1. Feature branches, review the diff before merging to `main`.
  Only commit code that actually builds and runs.
- `DECISIONS.md` — one line per non-obvious judgment call (yours or the agent's).
- Test every change yourself in the simulator before moving to the next task —
  don't let unverified changes stack up.

---

## v1 — MVP: prove the weather hook (the app is worth building or it isn't)

**Scope:**
- Daily step count, distance, calories (CoreMotion / HealthKit)
- ONE workout mode only (pick running or hiking)
- Open Workout session tracking only (no duration goals, no routes yet)
- Predictive, duration-aware weather timeline — the core differentiator
- Live Activity / Dynamic Island weather alerts mid-session
- Basic dashboard: steps, one quick-start button, compact weather header + outfit advice
- Static weather-state theming (no animated particle background)

**Explicitly cut for v1:** duration-goal mode, route creation/reuse, leaderboard,
7-day goal graph, watchOS app, animated background, media controls overlay.

**Milestones (in order):**
1. Learn just enough Swift/SwiftUI to read agent output
2. Scaffold project, prove HealthKit permission + step read works
3. GPS session tracking (Open Workout only)
4. WeatherKit integration + predictive timeline (hardest part — budget extra time)
5. Live Activity / Dynamic Island alert
6. Dashboard polish + outfit-advice copy
7. TestFlight to 5–10 real runners/hikers
8. Fix issues found, submit to App Store

**Timeline:** ~4–6 months part-time (10–15 hrs/week), or ~6–10 weeks near full-time.

---

## v2 — Round out core session features

**Scope (add once v1 is live and validated):**
- Set Duration Goal mode (countdown-timer sessions)
- Create New Route mode (still no route *reuse* yet)
- 7-Day Goal Graph on dashboard
- Better outfit-advice logic, refined weather theming
- Animated weather-adaptive background (now worth the time)

**Timeline:** ~4–6 weeks, after v1 is stable and you have real usage feedback.

---

## v3 — Route library & retention features

**Scope:**
- Re-use Saved Route (load and follow an existing GPS track)
- Elevation profiles, split times
- Ghost-pace comparison against past runs
- Improved Session History Log

**Timeline:** ~6–8 weeks. This is where you start competing more directly with
AllTrails/Strava's route features — only worth it once v1/v2 retention justifies it.

---

## v4 — Platform expansion & social

**Scope:**
- watchOS companion app (session setup mirroring, wrist haptics, heart rate sync)
- Leaderboard Preview widget (friends ranking)
- Media player controls overlay (if still wanted — often redundant with system controls)

**Timeline:** ~8–12 weeks. watchOS alone roughly doubles engineering surface
(separate UI, separate sync/testing) — treat it as its own mini-project.

---

## Cumulative timeline (part-time pace)

| Version | Adds | Est. duration | Running total |
|---|---|---|---|
| v1 | MVP + weather hook, App Store submission | 4–6 months | 4–6 months |
| v2 | Duration goals, routes-lite, animated UI | 4–6 weeks | ~5–7.5 months |
| v3 | Route library, retention features | 6–8 weeks | ~6.5–9.5 months |
| v4 | watchOS, social | 8–12 weeks | ~8.5–12.5 months |

**v1 is the only version that matters for deciding whether this app is worth
continuing.** Don't commit to v2–v4 timelines until v1 is in real users' hands
and the weather-prediction hook is validated.

---

## Starting this week

1. Set up Xcode, confirm an empty SwiftUI project builds and runs on the simulator.
2. `git init`, first commit, create `TASKS.md` with the v1 milestone list above.
3. Work through a short SwiftUI basics tutorial before writing any real feature code.
4. Confirm OpenCode is working inside Xcode via ACP (not just VS Code).
5. Break v1 milestone 2 (HealthKit step read) into its first few checkboxes and start.
