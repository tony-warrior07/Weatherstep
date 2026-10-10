import Foundation
import ActivityKit
import Combine

@MainActor
final class LiveActivityController: ObservableObject {
    @Published private(set) var statusMessage: String?
    private var activity: Activity<WorkoutActivityAttributes>?
    private var sessionStart: Date?
    private var sessionID: UUID?
    private var lastPushed: WorkoutActivityAttributes.ContentState?
    private var updateTask: Task<Void, Never>?
    // Capture once, BEFORE any new session starts. Cleanup can never end a new activity.
    private let orphaned = Activity<WorkoutActivityAttributes>.activities
    private var reconciled = false

    func reconcileOnLaunch() async {
        guard !reconciled else { return }
        reconciled = true
        for existing in orphaned where existing.activityState == .active || existing.activityState == .stale {
            await existing.end(nil, dismissalPolicy: .immediate)
        }
    }

    func start(sessionIdentifier: UUID, sessionStart: Date, distanceMeters: Double,
               steps: Int?, forecast: SessionForecast?, alert: SafetyAlert?, weatherUpdatedAt: Date?) {
        guard activity == nil else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            statusMessage = "Live Activities are disabled. You can enable them in Settings."
            return
        }
        self.sessionStart = sessionStart
        self.sessionID = sessionIdentifier
        let state = makeState(distanceMeters: distanceMeters, steps: steps, forecast: forecast,
                              alert: alert, weatherUpdatedAt: weatherUpdatedAt)
        do {
            activity = try Activity.request(
                attributes: WorkoutActivityAttributes(sessionKindLabel: "Open Workout", sessionIdentifier: sessionIdentifier),
                content: content(state), pushType: nil)
            lastPushed = state
            statusMessage = nil
        } catch {
            statusMessage = "Live Activity unavailable: \(error.localizedDescription)"
            self.sessionID = nil
            self.sessionStart = nil
        }
    }

    func update(sessionIdentifier: UUID, distanceMeters: Double, steps: Int?,
                forecast: SessionForecast?, alert: SafetyAlert?, weatherUpdatedAt: Date?) {
        guard let activity, sessionID == sessionIdentifier else { return }
        guard activity.activityState == .active || activity.activityState == .stale else {
            self.activity = nil
            statusMessage = "The Live Activity was dismissed. Workout tracking continues."
            return
        }
        let state = makeState(distanceMeters: distanceMeters, steps: steps, forecast: forecast,
                              alert: alert, weatherUpdatedAt: weatherUpdatedAt)
        guard WorkoutActivityUpdatePolicy.shouldPush(state, after: lastPushed) else { return }
        lastPushed = state
        let previous = updateTask
        let content = content(state)
        updateTask = Task {
            await previous?.value
            await activity.update(content)
        }
    }

    /// Detaches synchronously, so a new workout can start while ActivityKit ends
    /// the old one. Serialized behind updates so no late update revives its timer.
    func end(sessionIdentifier: UUID, distanceMeters: Double, steps: Int?, endedAt: Date) {
        guard let activity, sessionID == sessionIdentifier else { return }
        let final = makeState(distanceMeters: distanceMeters, steps: steps, forecast: nil,
                              alert: nil, weatherUpdatedAt: nil, endedAt: endedAt)
        let previous = updateTask
        self.activity = nil
        sessionID = nil
        sessionStart = nil
        lastPushed = nil
        updateTask = nil
        Task {
            await previous?.value
            await activity.end(ActivityContent(state: final, staleDate: nil),
                               dismissalPolicy: .after(endedAt.addingTimeInterval(15 * 60)))
        }
    }

    private func content(_ state: WorkoutActivityAttributes.ContentState) -> ActivityContent<WorkoutActivityAttributes.ContentState> {
        ActivityContent(state: state, staleDate: state.staleDate,
                        relevanceScore: state.alert?.isComfort == false ? 100 : 0)
    }

    private func makeState(distanceMeters: Double, steps: Int?, forecast: SessionForecast?,
                           alert: SafetyAlert?, weatherUpdatedAt: Date?, endedAt: Date? = nil) -> WorkoutActivityAttributes.ContentState {
        WorkoutActivityAttributes.ContentState(
            sessionStart: sessionStart ?? Date(), sessionEnd: endedAt,
            distanceMeters: distanceMeters, steps: steps,
            conditionSymbol: forecast.map { $0.current.condition.symbolName(isDaylight: $0.current.isDaylight) },
            temperatureC: forecast?.current.temperatureC, alert: alert, updatedAt: Date(),
            weatherUpdatedAt: weatherUpdatedAt)
    }
}
