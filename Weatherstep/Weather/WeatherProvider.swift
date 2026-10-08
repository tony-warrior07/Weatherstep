import Foundation

/// The single seam between the app and any weather vendor.
///
/// One function, on purpose (TASKS.md Phase 3): views and business logic never
/// import WeatherKit or know a URL, so a WeatherKit terms/pricing/availability
/// change touches exactly one conformance file (ROADMAP.md §4).
protocol WeatherProvider {
    /// Fetches conditions for `coordinate` covering the next `duration`
    /// seconds, starting at the current moment.
    func fetchForecast(for coordinate: Coordinate, duration: TimeInterval) async throws -> SessionForecast
}

/// Errors a provider can surface. Deliberately coarse: the UI only needs to
/// distinguish "no weather available right now" from "we asked and it failed",
/// and the store degrades quietly either way.
enum WeatherProviderError: LocalizedError {
    /// The provider can't run in this build/environment (e.g. WeatherKit
    /// without the entitlement, or a missing subscription).
    case unavailable(reason: String)
    /// The request reached the network and failed.
    case requestFailed(underlying: Error)
    /// The response arrived but wasn't shaped the way we expect.
    case badResponse(reason: String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let reason):   return "Weather provider unavailable: \(reason)"
        case .requestFailed(let error):  return "Weather request failed: \(error.localizedDescription)"
        case .badResponse(let reason):   return "Unexpected weather response: \(reason)"
        }
    }

    /// True when the failure means "this provider is not usable here" rather
    /// than "this particular request failed", which is what the automatic
    /// source selection uses to decide whether to fall back.
    var isUnavailable: Bool {
        if case .unavailable = self { return true }
        return false
    }
}

/// Providers that need a network round trip share this so the request shape
/// (timeout, no caching surprises) stays consistent.
enum WeatherProviderDefaults {
    /// Weather is ambient context, never worth making the user wait on.
    static let requestTimeout: TimeInterval = 12
}

extension TimeInterval {
    /// Clamps a session duration to a sane forecast window: at least one hour
    /// of lookahead, never more than a full day.
    var clampedForecastWindow: TimeInterval {
        min(max(self, 3600), 24 * 3600)
    }

    /// Whole hours in the window, rounded up, for APIs that take an hour count.
    var forecastHours: Int {
        Int((self / 3600).rounded(.up))
    }
}
