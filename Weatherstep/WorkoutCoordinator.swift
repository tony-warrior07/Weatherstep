import Foundation
import Combine

/// App-lifetime side effects, independent of tab/view tasks. Sensor callbacks
/// also drive updates while location tracking keeps the app running when locked.
@MainActor
final class WorkoutCoordinator: ObservableObject {
    let workout = WorkoutSessionManager()
    let health = HealthKitManager()
    let weather = WeatherStore()
    let activity = LiveActivityController()
    let notifications = SafetyNotificationCoordinator()
    let exporter = HealthKitWorkoutExporter()
    private var subscriptions = Set<AnyCancellable>()
    private var loop: Task<Void, Never>?
    private var weatherTask: Task<Void, Never>?
    private var healthTask: Task<Void, Never>?
    private var nextWeatherRefresh = Date.distantPast
    private var nextHealthRefresh = Date.distantPast

    init() {
        notifications.configure()
        workout.onSessionStarted = { [weak self] in self?.start() }
        workout.onSessionStopped = { [weak self] summary in self?.finish(summary) }
        workout.onMetricsChanged = { [weak self] in self?.tick() }
        weather.objectWillChange.sink { [weak self] in
            Task { @MainActor [weak self] in self?.publish() }
        }.store(in: &subscriptions)
        Task { await activity.reconcileOnLaunch() }
    }

    func foregrounded() {
        workout.refreshElapsedTime()
        notifications.refreshAuthorization()
        if workout.isTracking {
            nextWeatherRefresh = .distantPast
            tick()
        } else {
            Task { await weather.refresh() }
        }
    }

    private func start() {
        guard let id = workout.sessionIdentifier, let start = workout.sessionStart else { return }
        notifications.beginSession(id: id)
        health.requestAuthorization()
        activity.start(sessionIdentifier: id, sessionStart: start, distanceMeters: workout.totalDistance,
                       steps: workout.displayedSessionSteps, forecast: weather.forecast,
                       alert: freshWeather ? weather.activityAlert : nil, weatherUpdatedAt: weather.forecastLoadedAt)
        nextWeatherRefresh = .distantPast
        nextHealthRefresh = .distantPast
        tick()
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) } catch { return }
                guard let self, self.workout.sessionIdentifier == id else { return }
                self.tick()
            }
        }
    }

    private var freshWeather: Bool {
        guard let date = weather.forecastLoadedAt else { return false }
        return Date().timeIntervalSince(date) < 15 * 60
    }

    private func publish() {
        guard let id = workout.sessionIdentifier else { return }
        notifications.notifyIfNeeded(alerts: freshWeather ? weather.sessionAlerts : [], sessionID: id,
                                     comfortEnabled: weather.comfortUpdatesEnabled)
        activity.update(sessionIdentifier: id, distanceMeters: workout.totalDistance,
                        steps: workout.displayedSessionSteps, forecast: weather.forecast,
                        alert: freshWeather ? weather.activityAlert : nil, weatherUpdatedAt: weather.forecastLoadedAt)
    }

    private func tick() {
        guard let id = workout.sessionIdentifier, let start = workout.sessionStart else { return }
        publish() // Never hold alerts or sensor updates behind a HealthKit/network query.
        let now = Date()
        if now >= nextWeatherRefresh, weatherTask == nil {
            nextWeatherRefresh = now.addingTimeInterval(300)
            weatherTask = Task { [weak self] in
                guard let self else { return }
                await self.weather.refresh(force: true, duration: 3600)
                self.weatherTask = nil
                guard self.workout.sessionIdentifier == id else { return }
                self.publish()
            }
        }
        if now >= nextHealthRefresh, healthTask == nil {
            nextHealthRefresh = now.addingTimeInterval(60)
            healthTask = Task { [weak self] in
                guard let self else { return }
                let steps = await self.health.fetchSessionSteps(from: start, to: now)
                self.healthTask = nil
                self.workout.updateHealthKitSessionSteps(steps, for: id)
            }
        }
    }

    private func finish(_ summary: WorkoutSessionSummary) {
        loop?.cancel()
        loop = nil
        // Synchronous and scoped to the session, before ANY async export/query.
        notifications.endSession(id: summary.id)
        activity.end(sessionIdentifier: summary.id, distanceMeters: summary.distanceMeters,
                     steps: summary.displayedSteps, endedAt: summary.endDate)
        Task { await exporter.export(summary: summary) }
        Task {
            async let motion = workout.finalMotionSteps(for: summary)
            async let healthSteps = health.fetchSessionSteps(from: summary.startDate, to: summary.endDate)
            let reconciled = await summary.reconciled(motion: motion, health: healthSteps)
            workout.finalizeSession(reconciled)
        }
    }
}
