import Foundation
import ActivityKit

// See SafetyAlert.swift for why this file is shared between the app target and
// the WeatherstepWidgets extension rather than duplicated in each.
//
// ActivityKit requires this exact type (name and encoding) on both sides: the
// app requests and updates the activity, the widget extension decodes it to
// render the Lock Screen and Dynamic Island presentations.

/// Attributes for the Open Workout Live Activity.
///
/// Static attributes describe the session as a whole and never change for the
/// life of the activity; everything that moves lives in `ContentState`, because
/// ActivityKit prefers (and budgets for) frequent `ContentState` updates only.
/// `nonisolated` because ActivityKit encodes this value in the app and decodes
/// it in the widget extension's process — a main-actor-isolated conformance
/// cannot cross that boundary (see SafetyAlert.swift for the same reasoning).
nonisolated struct WorkoutActivityAttributes: ActivityAttributes {
    /// Static data for one workout session.
    let sessionKindLabel: String
    var sessionIdentifier: UUID? = nil

    /// Everything that changes while the session runs.
    nonisolated struct ContentState: Codable, Hashable {
        /// Session start, used to render a self-updating timer.
        ///
        /// The widget renders elapsed time with `Text(timerInterval:)` rather
        /// than a pushed per-second value, so the clock keeps ticking even if
        /// the app is suspended and we never spend update budget on time.
        let sessionStart: Date
        /// Session end, present only after the workout has stopped. Keeping the
        /// end date in the state lets the widget freeze the final duration while
        /// it remains visible on the Lock Screen.
        let sessionEnd: Date?
        /// Distance in meters, matching `WorkoutSessionManager.totalDistance`.
        let distanceMeters: Double
        /// Steps taken during this session. This is normally supplied by
        /// CMPedometer while the session is live, with HealthKit used as the
        /// reconciliation/fallback source in the app target.
        let steps: Int?
        /// SF Symbol for the current weather condition, if weather is known.
        let conditionSymbol: String?
        /// Current temperature in Celsius, if weather is known.
        let temperatureC: Double?
        /// The most urgent safety condition in the session window, if any.
        /// When present, the Live Activity presents this instead of metrics.
        let alert: SafetyAlert?
        /// When this state was produced, for the widget's `staleDate`.
        let updatedAt: Date
        var weatherUpdatedAt: Date? = nil

        func weatherIsStale(at now: Date) -> Bool {
            weatherUpdatedAt.map { now.timeIntervalSince($0) >= 15 * 60 } ?? true
        }

        /// Sensor heartbeats must not extend the life of an older forecast.
        var staleDate: Date {
            let metricsExpiry = updatedAt.addingTimeInterval(15 * 60)
            guard let weatherUpdatedAt else { return metricsExpiry }
            return min(metricsExpiry, weatherUpdatedAt.addingTimeInterval(15 * 60))
        }
    }
}

/// Pure update policy shared with tests. A heartbeat keeps unchanged metrics
/// from becoming stale; alerts bypass the ordinary sensor-update throttle.
nonisolated enum WorkoutActivityUpdatePolicy {
    static func shouldPush(_ next: WorkoutActivityAttributes.ContentState,
                           after previous: WorkoutActivityAttributes.ContentState?) -> Bool {
        guard let previous else { return true }
        if next.alert != previous.alert || next.sessionEnd != previous.sessionEnd { return true }
        let age = next.updatedAt.timeIntervalSince(previous.updatedAt)
        if age >= 60 { return true }
        guard age >= 15 else { return false }
        return next.conditionSymbol != previous.conditionSymbol
            || next.temperatureC != previous.temperatureC
            || next.weatherUpdatedAt != previous.weatherUpdatedAt
            || next.steps != previous.steps
            || abs(next.distanceMeters - previous.distanceMeters) >= 10
    }
}

extension WorkoutActivityAttributes {
    /// The single activity kind this app supports today (Open Workout only —
    /// duration-goal and route modes are v2).
    static let openWorkout = WorkoutActivityAttributes(sessionKindLabel: "Open Workout")
}
