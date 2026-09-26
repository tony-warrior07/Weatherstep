import Foundation
import CoreLocation
import Combine

// Tracks a single in-progress GPS session (live distance + elapsed time) without
// persisting routes or history. ObservableObject so SwiftUI can react to updates;
// the class itself contains no SwiftUI code.
final class WorkoutSessionManager: NSObject, ObservableObject {
    // Live state surfaced to the UI.
    @Published var isTracking: Bool = false
    @Published var elapsedTime: TimeInterval = 0
    @Published var totalDistance: Double = 0

    private let locationManager = CLLocationManager()

    // Last high-accuracy fix; distance accumulates between consecutive fixes.
    var lastLocation: CLLocation?

    // Per-second clock reference. Elapsed time is computed from this date rather
    // than counting ticks, so the displayed seconds do not drift if the run loop lags.
    var sessionStart: Date?

    // Drives the one-per-second elapsedTime refresh; invalidated on stopSession().
    var timer: Timer?

    // Discards fixes whose horizontal accuracy is worse than this (or invalid/negative),
    // because GPS noise while standing still would otherwise inflate totalDistance.
    private let maxAcceptableAccuracyMeters: Double = 20

    // NSObject subclassing requires a required designated initializer; delegate wiring runs here.
    required override init() {
        super.init()
        locationManager.delegate = self           // observe authorization changes and location updates.
        locationManager.desiredAccuracy = kCLLocationAccuracyBest  // best-quality fixes before the accuracy cutoff is applied.
        locationManager.requestWhenInUseAuthorization()             // trigger the when-in-use permission prompt.
    }

    // Begin tracking a new session: reset accumulated values, start the clock, and
    // ask CoreLocation for fixes. The first fix adds no distance (see lastLocation).
    func startSession() {
        lastLocation = nil  // discard any stale position so the first measured delta is zero.
        totalDistance = 0   // reset accumulated distance for this session.
        elapsedTime = 0     // clear elapsed time from any previous session.
        isTracking = true
        sessionStart = Date()

        timer?.invalidate()           // cancel a prior clock loop so a restart does not double-count seconds.
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, let start = self.sessionStart else { return }
            self.elapsedTime = Date().timeIntervalSince(start)
        }

        locationManager.startUpdatingLocation()
    }

    // End tracking but keep the final elapsedTime/totalDistance visible; nothing is saved.
    func stopSession() {
        isTracking = false
        timer?.invalidate()           // stop the clock without clearing values (final numbers stay on screen).
        timer = nil
        sessionStart = nil
        locationManager.stopUpdatingLocation()  // halt GPS to conserve power.
    }

    func updateDistance(from location: CLLocation) {
        // Skip fixes that are invalid (negative accuracy) or too noisy, so stationary drift does not count as movement.
        guard location.horizontalAccuracy >= 0, location.horizontalAccuracy <= maxAcceptableAccuracyMeters else {
            return
        }

        if let previousLocation = lastLocation {
            let delta = location.distance(from: previousLocation) // great-circle distance in meters between fixes.
            totalDistance += max(delta, 0)                        // clamp to non-negative; float noise can yield tiny negatives.
        }
        lastLocation = location  // remember this fix as the starting point for the next measurement.
    }

    #if DEBUG
    // Lets debug builds override workout data manually for UI tests or dashboard verification.
    func overrideWorkoutDataForDebug(elapsedTime: TimeInterval, totalDistance: Double) {
        self.elapsedTime = max(0, elapsedTime)
        self.totalDistance = max(0, totalDistance)
    }
    #endif
}

extension WorkoutSessionManager: CLLocationManagerDelegate {
    // Fires after requestWhenInUseAuthorization(); only begin updates once permission is actually granted.
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        guard status == .authorizedWhenInUse || status == .authorizedAlways else {
            return
        }
        if isTracking {
            manager.startUpdatingLocation()
        }
    }

    // Convert each new high-accuracy GPS fix into a distance delta and accumulate it.
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }  // locations is newest-first; use only the most recent fix.
        updateDistance(from: location)
    }
}
