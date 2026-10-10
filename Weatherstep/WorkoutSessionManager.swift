import Foundation
import CoreLocation
import CoreMotion
import Combine

@MainActor
protocol SessionPedometer: AnyObject {
    var isStepCountingAvailable: Bool { get }
    func startUpdates(from start: Date, handler: @escaping (Int?) -> Void)
    func stopUpdates()
    func querySteps(from start: Date, to end: Date) async -> Int?
}

extension SessionPedometer {
    func querySteps(from start: Date, to end: Date) async -> Int? { nil }
}

@MainActor
final class MotionSessionPedometer: SessionPedometer {
    private let pedometer = CMPedometer()
    var isStepCountingAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    func startUpdates(from start: Date, handler: @escaping (Int?) -> Void) {
        guard isStepCountingAvailable else { handler(nil); return }
        pedometer.startUpdates(from: start) { data, error in
            let steps = error == nil ? data?.numberOfSteps.intValue : nil
            Task { @MainActor in handler(steps) }
        }
    }

    func stopUpdates() { pedometer.stopUpdates() }

    func querySteps(from start: Date, to end: Date) async -> Int? {
        guard isStepCountingAvailable else { return nil }
        return await withCheckedContinuation { continuation in
            pedometer.queryPedometerData(from: start, to: end) { data, error in
                continuation.resume(returning: error == nil ? data?.numberOfSteps.intValue : nil)
            }
        }
    }

}

/// In-memory session result. Step counts are for Weatherstep's summary only;
/// ExportableWorkout intentionally omits them from the Apple Health write.
nonisolated struct WorkoutSessionSummary: Equatable, Identifiable, Sendable {
    let id: UUID
    let startDate: Date
    let endDate: Date
    let duration: TimeInterval
    let distanceMeters: Double
    let liveSteps: Int?
    let healthKitSteps: Int?
    var route: [WorkoutRoutePoint] = []

    var displayedSteps: Int? {
        [liveSteps, healthKitSteps].compactMap { $0 }.max()
    }

    func reconciled(motion: Int?, health: Int?) -> Self {
        Self(id: id, startDate: startDate, endDate: endDate, duration: duration,
             distanceMeters: distanceMeters,
             liveSteps: [motion, liveSteps].compactMap { $0 }.filter { $0 >= 0 }.max(),
             healthKitSteps: [health, healthKitSteps].compactMap { $0 }.filter { $0 >= 0 }.max(),
             route: route)
    }
}

/// Owns sensors and session state. The session identifier guards delayed sensor
/// and HealthKit callbacks from crossing into a newer workout.
@MainActor
final class WorkoutSessionManager: NSObject, ObservableObject {
    @Published var isTracking = false
    @Published var elapsedTime: TimeInterval = 0
    @Published var totalDistance: Double = 0
    @Published private(set) var sessionSteps: Int?
    @Published private(set) var healthKitSessionSteps: Int?
    @Published private(set) var lastCompletedSession: WorkoutSessionSummary?
    @Published private(set) var sessionIdentifier: UUID?
    @Published private(set) var trackingMessage: String?
    @Published var includesRouteInExport: Bool {
        didSet { defaults.set(includesRouteInExport, forKey: "workout.exportRoute") }
    }
    private(set) var route: [WorkoutRoutePoint] = []
    private var recordsRoute = false
    var onSessionStarted: (() -> Void)?
    var onSessionStopped: ((WorkoutSessionSummary) -> Void)?
    var onMetricsChanged: (() -> Void)?

    private let locationManager: CLLocationManager?
    private let defaults: UserDefaults
    private let pedometer: SessionPedometer
    var lastLocation: CLLocation?
    var sessionStart: Date?
    var timer: Timer?

    required override init() {
        defaults = .standard
        includesRouteInExport = defaults.object(forKey: "workout.exportRoute") as? Bool ?? true
        pedometer = MotionSessionPedometer()
        locationManager = CLLocationManager()
        super.init()
        configureLocationManager()
    }

    init(pedometer: SessionPedometer, usesLocationServices: Bool = true, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        includesRouteInExport = defaults.object(forKey: "workout.exportRoute") as? Bool ?? true
        self.pedometer = pedometer
        locationManager = usesLocationServices ? CLLocationManager() : nil
        super.init()
        configureLocationManager()
    }

    private func configureLocationManager() {
        locationManager?.delegate = self
        locationManager?.desiredAccuracy = kCLLocationAccuracyBest
        locationManager?.activityType = .fitness
        locationManager?.distanceFilter = 5
    }

    func startSession(at start: Date = Date()) {
        guard !isTracking else { return }
        let id = UUID()
        lastLocation = nil
        totalDistance = 0
        elapsedTime = 0
        // Availability doesn't imply permission. Until the first callback,
        // HealthKit can supply a fallback instead of being hidden by a fake zero.
        sessionSteps = nil
        route.removeAll()
        recordsRoute = includesRouteInExport
        healthKitSessionSteps = nil
        lastCompletedSession = nil
        trackingMessage = nil
        sessionIdentifier = id
        sessionStart = start
        isTracking = true

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshElapsedTime() }
        }
        startLocationUpdatesIfAuthorized()
        if locationManager?.authorizationStatus == .notDetermined {
            locationManager?.requestWhenInUseAuthorization()
        }
        pedometer.startUpdates(from: start) { [weak self] steps in
            Task { @MainActor [weak self] in
                guard let self, self.isTracking, self.sessionIdentifier == id else { return }
                self.sessionSteps = steps.map { max(0, $0) }
                self.onMetricsChanged?()
            }
        }
        onSessionStarted?()
    }

    var displayedSessionSteps: Int? {
        if !isTracking, let lastCompletedSession { return lastCompletedSession.displayedSteps }
        return sessionSteps ?? healthKitSessionSteps
    }

    func refreshElapsedTime() {
        guard isTracking, let start = sessionStart else { return }
        elapsedTime = max(0, Date().timeIntervalSince(start))
    }

    func updateHealthKitSessionSteps(_ steps: Int?, for id: UUID) {
        guard isTracking, sessionIdentifier == id, let steps else { return }
        healthKitSessionSteps = max(0, steps)
        onMetricsChanged?()
    }

    @discardableResult
    func stopSession(at endDate: Date = Date()) -> WorkoutSessionSummary? {
        guard isTracking, let start = sessionStart, let id = sessionIdentifier else { return nil }
        let stoppedAt = max(start, endDate)
        elapsedTime = stoppedAt.timeIntervalSince(start)
        timer?.invalidate()
        timer = nil
        pedometer.stopUpdates()
        locationManager?.stopUpdatingLocation()
        locationManager?.allowsBackgroundLocationUpdates = false
        let summary = WorkoutSessionSummary(
            id: id, startDate: start, endDate: stoppedAt, duration: elapsedTime,
            distanceMeters: totalDistance, liveSteps: sessionSteps,
            healthKitSteps: healthKitSessionSteps,
            route: route.filter { $0.timestamp <= stoppedAt }
        )
        lastCompletedSession = summary
        sessionStart = nil
        sessionIdentifier = nil
        isTracking = false
        onSessionStopped?(summary)
        return summary
    }

    /// Applies the final HealthKit reconciliation only to the session that
    /// produced the query. A new workout can therefore start while the prior
    /// query is still finishing without inheriting its step count.
    @discardableResult
    func finalizeHealthKitSessionSteps(_ steps: Int?, for id: UUID) -> WorkoutSessionSummary? {
        guard !isTracking, let summary = lastCompletedSession, summary.id == id else {
            return nil
        }
        let result = summary.reconciled(motion: nil, health: steps)
        lastCompletedSession = result
        sessionSteps = result.liveSteps
        healthKitSessionSteps = result.healthKitSteps
        return result
    }

    func finalizeSession(_ summary: WorkoutSessionSummary) {
        guard !isTracking, lastCompletedSession?.id == summary.id else { return }
        lastCompletedSession = summary
        sessionSteps = summary.liveSteps
        healthKitSessionSteps = summary.healthKitSteps
    }

    func finalMotionSteps(for summary: WorkoutSessionSummary) async -> Int? {
        await pedometer.querySteps(from: summary.startDate, to: summary.endDate)
    }

    func updateDistance(from location: CLLocation) {
        guard isTracking, CLLocationCoordinate2DIsValid(location.coordinate),
              location.timestamp <= Date().addingTimeInterval(5),
              location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 20 else { return }
        if let start = sessionStart, location.timestamp < start { return }
        if let previous = lastLocation {
            guard location.timestamp > previous.timestamp else { return }
            totalDistance += max(0, location.distance(from: previous))
        }
        lastLocation = location
        if recordsRoute { route.append(WorkoutRoutePoint(location)) }
        onMetricsChanged?()
    }

    private func startLocationUpdatesIfAuthorized() {
        guard isTracking, let manager = locationManager else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            trackingMessage = nil
            // Active, user-started fitness tracking works while locked using
            // When In Use authorization; no Always location permission needed.
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
            manager.pausesLocationUpdatesAutomatically = false
            manager.startUpdatingLocation()
        case .denied, .restricted:
            trackingMessage = "Location is disabled. GPS distance and background updates are unavailable."
        default:
            break
        }
    }

    #if DEBUG
    func overrideWorkoutDataForDebug(elapsedTime: TimeInterval, totalDistance: Double) {
        self.elapsedTime = elapsedTime.isFinite ? max(0, elapsedTime) : 0
        self.totalDistance = totalDistance.isFinite ? max(0, totalDistance) : 0
    }

    func overrideSessionStepsForDebug(_ steps: Int?) {
        sessionSteps = steps.map { max(0, $0) }
    }
    #endif
}

extension WorkoutSessionManager: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        startLocationUpdatesIfAuthorized()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // CoreLocation batches are chronological. Process every accepted fix.
        for location in locations { updateDistance(from: location) }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code == .denied {
            trackingMessage = "Location is disabled. GPS distance is unavailable."
        }
    }
}
