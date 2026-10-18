import Foundation

/// Build-time source policy, injectable so Release behavior can be asserted by
/// Debug tests without changing the compiled configuration.
enum WeatherSourceBuildPolicy: Equatable, Sendable {
    case debug
    case release

    static var current: Self {
        #if DEBUG
        return .debug
        #else
        return .release
        #endif
    }
}

/// Which weather source the app should use, as chosen by the user (DEBUG menu)
/// or by default.
enum WeatherSourcePreference: String, CaseIterable, Codable, Sendable {
    /// In Debug, try WeatherKit and fall back to Open-Meteo when it isn't usable
    /// here. Release source selection is governed by `candidateSources`.
    case automatic
    /// WeatherKit only. Fails visibly rather than being answered by another
    /// service.
    case weatherKit
    /// Open-Meteo only. Real data for development, no API key needed.
    case openMeteo
    /// Deterministic sample data. DEBUG builds only.
    case mock

    var displayName: String {
        switch self {
        case .automatic: return "Automatic"
        case .weatherKit: return "WeatherKit only"
        case .openMeteo: return "Open-Meteo only"
        case .mock:      return "Sample data"
        }
    }

    /// Only `.automatic` is allowed to fall through to another service. An
    /// explicit choice is respected so a failure stays visible instead of being
    /// quietly answered by a different provider.
    var allowsFallback: Bool { self == .automatic }

    /// Sample data must never be served from a Release build: fake weather in a
    /// shipped app would be actively misleading, not just unpolished.
    static var allowsMock: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// The sources to attempt, in order.
    ///
    /// Release has one source by policy, regardless of a stored or explicit
    /// preference. Debug retains the fallback and sample-data behavior used by
    /// development and tests. The injected policy, rather than the test target's
    /// own compilation mode, controls this pure selection function.
    ///
    /// - Parameters:
    ///   - weatherKitUsable: false once a WeatherKit call has failed as
    ///     unavailable for this launch.
    ///   - buildPolicy: injectable to test both configurations from Debug.
    func candidateSources(
        weatherKitUsable: Bool,
        buildPolicy: WeatherSourceBuildPolicy = .current
    ) -> [WeatherSource] {
        guard buildPolicy == .debug else { return [.weatherKit] }

        let sources: [WeatherSource]
        switch self {
        case .automatic: sources = weatherKitUsable ? [.weatherKit, .openMeteo] : [.openMeteo]
        case .weatherKit: sources = [.weatherKit]
        case .openMeteo: sources = [.openMeteo]
        case .mock:      sources = [.mock]
        }
        return sources
    }

    // MARK: Persistence

    static let defaultsKey = "weather.sourcePreference"

    /// The stored preference, falling back to `.automatic` for a missing or
    /// unrecognized value (e.g. one written by an older build).
    static func stored(in defaults: UserDefaults = .standard) -> WeatherSourcePreference {
        guard let raw = defaults.string(forKey: defaultsKey),
              let preference = WeatherSourcePreference(rawValue: raw) else {
            return .automatic
        }
        // A Release build must not honor a stored "mock" from a debug session.
        if preference == .mock && !allowsMock { return .automatic }
        return preference
    }

    func store(in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: Self.defaultsKey)
    }
}

/// Builds the concrete provider for a source.
///
/// The one place that knows which types exist, so `WeatherStore` can be handed a
/// stub factory in tests and never touches the network or WeatherKit.
enum WeatherProviderFactory {
    static func make(for source: WeatherSource) -> WeatherProvider {
        switch source {
        case .weatherKit: return WeatherKitProvider()
        case .openMeteo:  return OpenMeteoProvider()
        case .mock:       return MockWeatherProvider()
        }
    }
}

/// Debug-only knobs that need to survive a refresh.
///
/// Stored in UserDefaults rather than threaded through the provider factory so
/// that changing the sample condition is exactly like changing the source
/// preference: one persisted value, read when the provider is constructed. The
/// mock is never selected in a Release build, so nothing here can affect a
/// shipped app.
enum WeatherPreferences {
    static let mockConditionKey = "weather.mockCondition"

    /// The condition `MockWeatherProvider` should simulate.
    static func storedMockCondition(in defaults: UserDefaults = .standard) -> WeatherCondition {
        guard let raw = defaults.string(forKey: mockConditionKey),
              let condition = WeatherCondition(rawValue: raw) else {
            return .partlyCloudy
        }
        return condition
    }

    static func storeMockCondition(_ condition: WeatherCondition, in defaults: UserDefaults = .standard) {
        defaults.set(condition.rawValue, forKey: mockConditionKey)
    }
}
