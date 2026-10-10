import SwiftUI

// Workout screen: live timer + distance, next-hour conditions, safety alerts,
// route map, and one prominent start/stop control. Apple design philosophy —
// clarity (the timer is the only hero element while running), deference (no
// chrome competing with live data), depth (one accent on the primary action).
struct WorkoutSessionView: View {
    // Shared workout session manager.
    @ObservedObject var manager: WorkoutSessionManager

    // Same forecast the dashboard uses; read here for the next-hour line and the
    // always-on safety banner.
    @ObservedObject var weatherStore: WeatherStore

    @Environment(\.weatherPalette) private var palette

    var body: some View {
        ScrollView {
        VStack(spacing: 20) {
            VStack(spacing: 12) {
                if manager.isTracking {
                    liveSessionUI
                } else if manager.totalDistance > 0 || manager.elapsedTime > 0 || manager.displayedSessionSteps != nil {
                    sessionSummaryUI
                } else {
                    emptyStateUI
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 12)

            // Safety wins the space when it needs to: shown regardless of
            // session state, because a decision not to start is a safety
            // outcome too.
            if let alert = weatherStore.mostUrgentAlert {
                SafetyAlertBanner(alert: alert)
            }

            if let trackingMessage = manager.trackingMessage {
                Label(trackingMessage, systemImage: "location.slash")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            nextHourForecast
            Toggle("Comfort forecasts & notifications", isOn: $weatherStore.comfortUpdatesEnabled)
                .font(.footnote)
            if weatherStore.comfortUpdatesEnabled, weatherStore.mostUrgentAlert == nil {
                ForEach(weatherStore.comfortAlerts) { SafetyAlertBanner(alert: $0) }
            }
            if !manager.isTracking {
                Toggle("Attach GPS route to Apple Health workout", isOn: $manager.includesRouteInExport)
                    .font(.footnote)
            }

            // Route map — mirrors the dashboard card so both screens read as one app.
            MapSnapshotCard(coordinate: manager.lastLocation?.coordinate)
                .frame(height: 280)
                .themedCard(padding: 0)

            Spacer(minLength: 0)

            // Single toggle that starts or stops the session; wide pill keeps a
            // generous one-handed tap target near the thumb.
            startStopButton
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
        }
        .appBackground() // background bleeds under the tab bar; content stays above it
    }

    // MARK: - Session state

    // Live elapsed time and distance shown while a session is in progress; the
    // manager republishes these every second, re-rendering this view each tick.
    private var liveSessionUI: some View {
        VStack(spacing: 8) {
            Text(formatElapsed(manager.elapsedTime))
                .font(Theme.hero(60, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.primary)
            HStack(spacing: 24) {
                sessionMetric(
                    value: String(format: "%.1f", manager.totalDistance / 1000) + " km",
                    label: "Distance"
                )
                sessionMetric(
                    value: manager.displayedSessionSteps.map { String($0) } ?? "—",
                    label: "Steps"
                )
            }
            if let healthSteps = manager.healthKitSessionSteps {
                Text("Apple Health comparison: \(healthSteps) steps")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // Final time and distance preserved after stopSession() leaves its values in
    // place for display rather than resetting them.
    private var sessionSummaryUI: some View {
        VStack(spacing: 8) {
            Text("Workout complete")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
            HStack(spacing: 32) {
                summaryMetric(value: formatElapsed(manager.elapsedTime), label: "Time")
                summaryMetric(value: String(format: "%.1f", manager.totalDistance / 1000) + " km", label: "Distance")
                summaryMetric(value: manager.displayedSessionSteps.map { String($0) } ?? "—", label: "Steps")
            }
            if let summary = manager.lastCompletedSession {
                Text("Motion: \(summary.liveSteps.map(String.init) ?? "—") · Apple Health: \(summary.healthKitSteps.map(String.init) ?? "—") steps")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func sessionMetric(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func summaryMetric(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Theme.hero(28, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // Placeholder shown when the user has not yet started or completed a session.
    private var emptyStateUI: some View {
        VStack(spacing: 8) {
            Image(systemName: "figure.run")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
            Text("Tap \"Start Workout\" to begin tracking\nyour distance and time.")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Weather

    /// The v1 "next-1-hour forecast" for open/no-goal sessions: one line, only
    /// the parts that would change a decision.
    @ViewBuilder
    private var nextHourForecast: some View {
        if weatherStore.comfortUpdatesEnabled, let hour = upcomingHour {
            HStack(spacing: 8) {
                Image(systemName: hour.condition.symbolName(isDaylight: hour.isDaylight))
                    .foregroundStyle(palette.accent)
                Text("Next hour: \(hour.condition.displayName), \(String(format: "%.0f°", hour.temperatureC))")
                    .foregroundStyle(.secondary)
                if hour.precipitationProbability >= 0.3 {
                    Text("· \(Int((hour.precipitationProbability * 100).rounded()))% rain")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The next hour after the current one, falling back to the current hour
    /// when the window is only an hour long.
    private var upcomingHour: HourlyWeather? {
        guard let hourly = weatherStore.forecast?.hourly, !hourly.isEmpty else { return nil }
        return hourly.count > 1 ? hourly[1] : hourly[0]
    }

    // MARK: - Controls

    // Button label and role derive from tracking state — one control, no
    // confirmation step, consistent with the minimal Open Workout mode.
    private var startStopButton: some View {
        Button {
            if manager.isTracking {
                manager.stopSession()
            } else {
                manager.startSession()
            }
        } label: {
            Text(manager.isTracking ? "Stop Workout" : "Start Workout")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
        .tint(manager.isTracking ? Theme.stop : Theme.accent)
    }

    // Formats seconds as hh:mm:ss when an hour or more has elapsed, otherwise
    // mm:ss with zero-padded minute/second fields; formatting lives in the view
    // so WorkoutSessionManager stays a plain data holder.
    private func formatElapsed(_ time: TimeInterval) -> String {
        let totalSeconds = Int(time)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return "\(hours):\(String(format: "%02d", minutes)):\(String(format: "%02d", seconds))"
        } else {
            return "\(minutes):\(String(format: "%02d", seconds))"
        }
    }
}

#Preview("Stopped — before any workout") {
    WorkoutSessionView(manager: WorkoutSessionManager(), weatherStore: WeatherStore(sourcePreference: .mock))
}

#Preview("Summary — after a workout") {
    let manager = WorkoutSessionManager()
    manager.totalDistance = 3240
    manager.elapsedTime = 1500
    return WorkoutSessionView(manager: manager, weatherStore: WeatherStore(sourcePreference: .mock))
}

#Preview("Tracking — thunderstorm alert") {
    let manager = WorkoutSessionManager()
    manager.isTracking = true
    manager.elapsedTime = 922
    manager.totalDistance = 2410
    let store = WeatherStore(sourcePreference: .mock)
    store.seedForecast(MockWeatherProvider.sample(condition: .thunderstorm))
    return WorkoutSessionView(manager: manager, weatherStore: store)
        .environment(\.weatherPalette, Theme.palette(for: .thunderstorm, isDaylight: true))
}
