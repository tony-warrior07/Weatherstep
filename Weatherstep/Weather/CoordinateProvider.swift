import Foundation
import CoreLocation

/// Supplies the coordinate a weather forecast should be requested for.
///
/// A protocol for one reason: `WeatherStore` must be unit-testable without
/// CoreLocation, permissions, or a simulator location fix.
protocol CoordinateProvider {
    func currentCoordinate() async throws -> Coordinate
}

enum CoordinateProviderError: LocalizedError {
    case denied
    case timedOut
    case unavailable
    case superseded

    var errorDescription: String? {
        switch self {
        case .denied:      return "Location access was denied."
        case .timedOut:    return "Timed out waiting for a location fix."
        case .unavailable: return "No location fix available."
        case .superseded:  return "A newer location request replaced this one."
        }
    }
}

/// One-shot device location via CoreLocation.
///
/// Uses `requestLocation()` rather than continuous updates: weather theming needs
/// a position, not a track, and a single fix is the cheapest way to get one. The
/// `WorkoutSessionManager` separately keeps continuous updates going during an
/// active session, so nothing here competes with session tracking.
///
/// `desiredAccuracy` is deliberately coarse (~kilometre): a weather forecast
/// doesn't get better with a precise fix, and coarse accuracy is faster, cheaper,
/// and matches the "approximate location" wording in PRIVACY.md §2(b).
final class DeviceCoordinateProvider: NSObject, CoordinateProvider {
    private let manager = CLLocationManager()
    private var pending: CheckedContinuation<Coordinate, Error>?
    private var timeoutTask: Task<Void, Never>?

    /// How long to wait for a fix before giving up and letting the app keep
    /// working without weather.
    private let timeout: Duration

    init(timeout: Duration = .seconds(10)) {
        self.timeout = timeout
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func currentCoordinate() async throws -> Coordinate {
        // A second request while one is in flight supersedes the first, rather
        // than leaving a continuation alive forever.
        failPending(with: CoordinateProviderError.superseded)

        return try await withCheckedThrowingContinuation { continuation in
            pending = continuation
            if manager.authorizationStatus == .notDetermined {
                manager.requestWhenInUseAuthorization()
            }
            // requestLocation() triggers the when-in-use prompt when the
            // authorization state is still undetermined.
            manager.requestLocation()
            startTimeout()
        }
    }

    private func startTimeout() {
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(for: self.timeout)
            guard !Task.isCancelled else { return }
            self.failPending(with: CoordinateProviderError.timedOut)
        }
    }

    private func finish(_ result: Result<Coordinate, Error>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        guard let continuation = pending else { return }
        pending = nil
        continuation.resume(with: result)
    }

    private func failPending(with error: Error) {
        finish(.failure(error))
    }
}

extension DeviceCoordinateProvider: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else {
            failPending(with: CoordinateProviderError.unavailable)
            return
        }
        finish(.success(Coordinate(location.coordinate)))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // CoreLocation reports a denied permission through this same callback;
        // distinguishing it keeps the debug output honest about the cause.
        if let clError = error as? CLError, clError.code == .denied {
            failPending(with: CoordinateProviderError.denied)
        } else {
            failPending(with: CoordinateProviderError.unavailable)
        }
    }
}
