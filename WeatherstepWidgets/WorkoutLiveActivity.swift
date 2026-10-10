import ActivityKit
import WidgetKit
import SwiftUI

// Lock Screen and Dynamic Island presentation for the Open Workout session.
//
// The activity-specific code below only maps ActivityKit state into the shared
// LiveActivityPresentation model. Layout, metric rendering, and alert behavior
// live in LiveActivityTemplate so another activity can reuse them unchanged.
//
// Two deliberate choices worth keeping:
//
// 1. Elapsed time is drawn with `Text(timerInterval:)`, not a pushed value. The
//    clock keeps ticking while the app is suspended or terminated, and the app
//    never spends Live Activity update budget on seconds.
// 2. Safety precedes comfort; both keep the timer and essential metrics visible.
//
// Colors come from `SafetySeverity.color` (semantic system colors), not the
// app's weather palette: a widget extension is a separate process and can't read
// the app's Theme, and semantic colors are the right call in a widget anyway.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LiveActivityTemplate.makeLockScreenView(
                presentation: WorkoutActivityPresentation.make(from: context)
            )
        } dynamicIsland: { context in
            LiveActivityTemplate.makeDynamicIsland(
                presentation: WorkoutActivityPresentation.make(from: context)
            )
        }
    }
}

private enum WorkoutActivityPresentation {
    static func make(
        from context: ActivityViewContext<WorkoutActivityAttributes>
    ) -> LiveActivityPresentation {
        let state = context.state
        let now = Date()
        let weatherIsStale = state.weatherIsStale(at: now)
        let detailText: String?
        if state.sessionEnd != nil {
            detailText = nil
        } else if context.isStale || weatherIsStale {
            detailText = "Weather outdated"
        } else if let temperature = state.temperatureC {
            detailText = String(format: "%.0f°", temperature)
        } else {
            detailText = nil
        }

        return LiveActivityPresentation(
            title: context.attributes.sessionKindLabel,
            icon: "figure.run",
            timerStart: state.sessionStart,
            timerEnd: state.sessionEnd,
            timerLabel: "Duration",
            metrics: [
                ActivityMetric(
                    id: "distance",
                    label: "Distance",
                    value: String(format: "%.1f km", state.distanceMeters / 1000),
                    systemImage: "figure.run"
                ),
                ActivityMetric(
                    id: "steps",
                    label: "Steps",
                    value: state.steps.map { String($0) } ?? "—",
                    systemImage: "shoe.2.fill"
                )
            ],
            detailText: detailText,
            detailSymbol: state.conditionSymbol,
            alert: state.sessionEnd == nil && !context.isStale && !weatherIsStale ? state.alert : nil,
            isStale: context.isStale && now.timeIntervalSince(state.updatedAt) >= 15 * 60 && state.sessionEnd == nil,
            deepLink: URL(string: "weatherstep://workout")
        )
    }
}

// MARK: - Previews

#Preview("Lock Screen — alert", as: .content, using: WorkoutActivityAttributes.openWorkout) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState(
        sessionStart: Date().addingTimeInterval(-1500),
        sessionEnd: nil,
        distanceMeters: 3240,
        steps: 4186,
        conditionSymbol: "cloud.bolt.rain.fill",
        temperatureC: 21,
        alert: SafetyAlert(
            id: "lightning",
            title: "Lightning risk",
            message: "Thunderstorms in your session window. Lightning is the hazard here — postpone if you can, or stay close to shelter.",
            severity: .severe,
            systemImage: "cloud.bolt.rain.fill"
        ),
        updatedAt: Date(),
        weatherUpdatedAt: Date()
    )
}

#Preview("Dynamic Island — calm", as: .dynamicIsland(.expanded), using: WorkoutActivityAttributes.openWorkout) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState(
        sessionStart: Date().addingTimeInterval(-600),
        sessionEnd: nil,
        distanceMeters: 1820,
        steps: 2374,
        conditionSymbol: "cloud.sun.fill",
        temperatureC: 17,
        alert: nil,
        updatedAt: Date(),
        weatherUpdatedAt: Date()
    )
}

#Preview("Dynamic Island — compact", as: .dynamicIsland(.compact), using: WorkoutActivityAttributes.openWorkout) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState(sessionStart: Date().addingTimeInterval(-600), sessionEnd: nil,
        distanceMeters: 1820, steps: 2374, conditionSymbol: "sun.max.fill", temperatureC: 17,
        alert: nil, updatedAt: Date(), weatherUpdatedAt: Date())
}

#Preview("Dynamic Island — minimal", as: .dynamicIsland(.minimal), using: WorkoutActivityAttributes.openWorkout) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState(sessionStart: Date().addingTimeInterval(-600), sessionEnd: nil,
        distanceMeters: 1820, steps: 2374, conditionSymbol: "cloud.rain.fill", temperatureC: 17,
        alert: SafetyAlert(id: "comfort.precipitation", title: "Rain ahead", message: "Bring a layer.",
            severity: .advisory, systemImage: "cloud.rain.fill", category: .comfort),
        updatedAt: Date(), weatherUpdatedAt: Date())
}

#Preview("Lock Screen — complete", as: .content, using: WorkoutActivityAttributes.openWorkout) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState(sessionStart: Date().addingTimeInterval(-600), sessionEnd: Date(),
        distanceMeters: 1820, steps: 2374, conditionSymbol: nil, temperatureC: nil,
        alert: nil, updatedAt: Date())
}
