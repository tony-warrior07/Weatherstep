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

    /// Everything that changes while the session runs.
    nonisolated struct ContentState: Codable, Hashable {
        /// Session start, used to render a self-updating timer.
        ///
        /// The widget renders elapsed time with `Text(timerInterval:)` rather
        /// than a pushed per-second value, so the clock keeps ticking even if
        /// the app is suspended and we never spend update budget on time.
        let sessionStart: Date
        /// Distance in meters, matching `WorkoutSessionManager.totalDistance`.
        let distanceMeters: Double
        /// SF Symbol for the current weather condition, if weather is known.
        let conditionSymbol: String?
        /// Current temperature in Celsius, if weather is known.
        let temperatureC: Double?
        /// The most urgent safety condition in the session window, if any.
        /// When present, the Live Activity presents this instead of metrics.
        let alert: SafetyAlert?
        /// When this state was produced, for the widget's `staleDate`.
        let updatedAt: Date
    }
}

extension WorkoutActivityAttributes {
    /// The single activity kind this app supports today (Open Workout only —
    /// duration-goal and route modes are v2).
    static let openWorkout = WorkoutActivityAttributes(sessionKindLabel: "Open Workout")
}
