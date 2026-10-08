import Foundation
import ActivityKit

/// Owns the Open Workout Live Activity lifecycle: request, update, end.
///
/// Lives in the app target because only the app can request and update an
/// activity; the widget extension renders it. Kept as a plain class (not a
/// view-facing store) since nothing in the UI renders from it — SwiftUI holds it
/// in `@State` purely for the reference's lifetime.
///
/// Every failure path is swallowed on purpose: a Live Activity is a glanceable
/// extra, and it must never be able to break or interrupt an actual workout.
final class LiveActivityController {
    private var activity: Activity<WorkoutActivityAttributes>?
    private var sessionStart: Date?
    /// Last state actually pushed, so updates can be skipped when nothing the
    /// widget renders has changed.
    private var lastPushed: WorkoutActivityAttributes.ContentState?

    /// Distance deltas smaller than this are not worth an update: the widget
    /// shows one decimal place of a kilometre.
    private static let distancePushThresholdMeters: Double = 10
    /// How long a state stays trusted before the system may mark it stale.
    private static let staleness: TimeInterval = 15 * 60

    var isActive: Bool { activity != nil }

    // MARK: - Lifecycle

    /// Ends activities left over from a previous launch (a crash or force-quit
    /// leaves them orphaned on the Lock Screen forever otherwise).
    func reconcileOnLaunch() async {
        for existing in Activity<WorkoutActivityAttributes>.activities {
            await existing.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Starts the activity for a new session. No-op if one is already running.
    func start(
        sessionStart: Date,
        distanceMeters: Double,
        forecast: SessionForecast?,
        alert: SafetyAlert?
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard activity == nil else { return }

        self.sessionStart = sessionStart
        let state = makeState(sessionStart: sessionStart, distanceMeters: distanceMeters, forecast: forecast, alert: alert)

        do {
            activity = try Activity.request(
                attributes: .openWorkout,
                content: ActivityContent(state: state, staleDate: Date().addingTimeInterval(Self.staleness)),
                pushType: nil
            )
            lastPushed = state
        } catch {
            // Live Activities can be refused (settings, unsupported device,
            // budget). Nothing to recover — the session continues without one.
            activity = nil
        }
    }

    /// Pushes new state, if the activity exists and anything visible changed.
    func update(distanceMeters: Double, forecast: SessionForecast?, alert: SafetyAlert?) async {
        guard let activity, let sessionStart else { return }

        let state = makeState(
            sessionStart: sessionStart,
            distanceMeters: distanceMeters,
            forecast: forecast,
            alert: alert
        )
        guard shouldPush(state) else { return }

        lastPushed = state
        await activity.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(Self.staleness)))
    }

    /// Ends the activity, leaving the final state visible so the completed
    /// session isn't yanked off the Lock Screen the instant it stops.
    func end() async {
        guard let activity else { return }
        let final = lastPushed
        self.activity = nil
        sessionStart = nil
        lastPushed = nil
        await activity.end(final.map { ActivityContent(state: $0, staleDate: nil) }, dismissalPolicy: .default)
    }

    // MARK: - Change detection

    private func makeState(
        sessionStart: Date,
        distanceMeters: Double,
        forecast: SessionForecast?,
        alert: SafetyAlert?
    ) -> WorkoutActivityAttributes.ContentState {
        WorkoutActivityAttributes.ContentState(
            sessionStart: sessionStart,
            distanceMeters: distanceMeters,
            conditionSymbol: forecast.map {
                $0.current.condition.symbolName(isDaylight: $0.current.isDaylight)
            },
            temperatureC: forecast?.current.temperatureC,
            alert: alert,
            updatedAt: Date()
        )
    }

    /// Compares only the fields the widget renders.
    ///
    /// `updatedAt` is deliberately excluded — it changes on every call, and
    /// treating that as a difference would defeat the whole throttle.
    private func shouldPush(_ candidate: WorkoutActivityAttributes.ContentState) -> Bool {
        guard let lastPushed else { return true }

        if lastPushed.alert != candidate.alert { return true }
        if lastPushed.conditionSymbol != candidate.conditionSymbol { return true }
        if lastPushed.temperatureC != candidate.temperatureC { return true }

        let delta = abs(candidate.distanceMeters - lastPushed.distanceMeters)
        return delta >= Self.distancePushThresholdMeters
    }
}
