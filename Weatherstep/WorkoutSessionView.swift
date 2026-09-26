import SwiftUI

// Workout screen: live timer + distance, route map, and one prominent
// start/stop control. Apple design philosophy — clarity (the timer is the only
// hero element while running), deference (no chrome competing with live data),
// depth (one accent on the primary action).
struct WorkoutSessionView: View {
    // Shared workout session manager.
    @ObservedObject var manager: WorkoutSessionManager

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 12) {
                if manager.isTracking {
                    liveSessionUI
                } else if manager.totalDistance > 0 {
                    sessionSummaryUI
                } else {
                    emptyStateUI
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 12)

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
        .appBackground() // background bleeds under the tab bar; content stays above it
    }

    // Live elapsed time and distance shown while a session is in progress; the
    // manager republishes these every second, re-rendering this view each tick.
    private var liveSessionUI: some View {
        VStack(spacing: 8) {
            Text(formatElapsed(manager.elapsedTime))
                .font(Theme.hero(60, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.primary)
            Text(String(format: "%.1f", manager.totalDistance / 1000) + " km")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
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
            }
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
    WorkoutSessionView(manager: WorkoutSessionManager())
}

#Preview("Summary — after a workout") {
    let manager = WorkoutSessionManager()
    manager.totalDistance = 3240
    manager.elapsedTime = 1500
    return WorkoutSessionView(manager: manager)
}
