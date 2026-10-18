import Foundation
import CryptoKit

// Provider-agnostic weather vocabulary. Nothing in this file knows that
// WeatherKit or Open-Meteo exist — providers translate into these types, which
// is the whole point of the WeatherProvider abstraction (ROADMAP.md §4).

/// A coarse weather state, reduced to the distinctions the UI actually uses:
/// which SF Symbol to draw, whether it is precipitating, and whether it is
/// serious enough to matter for safety.
///
/// Keeping this small (rather than mirroring every WeatherKit condition) means
/// a provider's mapping table is the only place that grows.
enum WeatherCondition: String, CaseIterable, Codable, Sendable {
    case clear
    case mostlyClear
    case partlyCloudy
    case overcast
    case fog
    case drizzle
    case rain
    case heavyRain
    case snow
    case thunderstorm

    /// SF Symbol for this condition. Day/night matters because the same sky
    /// reads differently at 2 AM, and the theming depends on getting it right.
    func symbolName(isDaylight: Bool) -> String {
        switch self {
        case .clear:        return isDaylight ? "sun.max.fill" : "moon.stars.fill"
        case .mostlyClear:  return isDaylight ? "sun.min.fill" : "moon.fill"
        case .partlyCloudy: return isDaylight ? "cloud.sun.fill" : "cloud.moon.fill"
        case .overcast:     return "cloud.fill"
        case .fog:          return "cloud.fog.fill"
        case .drizzle:      return "cloud.drizzle.fill"
        case .rain:         return "cloud.rain.fill"
        case .heavyRain:    return "cloud.heavyrain.fill"
        case .snow:         return "cloud.snow.fill"
        case .thunderstorm: return "cloud.bolt.rain.fill"
        }
    }

    /// True for anything falling out of the sky, used by the outfit advice.
    var isPrecipitating: Bool {
        switch self {
        case .drizzle, .rain, .heavyRain, .snow, .thunderstorm: return true
        case .clear, .mostlyClear, .partlyCloudy, .overcast, .fog: return false
        }
    }

    /// Short plain-language name for the weather header.
    var displayName: String {
        switch self {
        case .clear:        return "Clear"
        case .mostlyClear:  return "Mostly clear"
        case .partlyCloudy: return "Partly cloudy"
        case .overcast:     return "Overcast"
        case .fog:          return "Fog"
        case .drizzle:      return "Drizzle"
        case .rain:         return "Rain"
        case .heavyRain:    return "Heavy rain"
        case .snow:         return "Snow"
        case .thunderstorm: return "Thunderstorms"
        }
    }
}

/// Conditions at a single moment.
struct WeatherSnapshot: Equatable, Codable, Sendable {
    let date: Date
    let condition: WeatherCondition
    /// Air temperature in Celsius.
    let temperatureC: Double
    /// Perceived "feels like" temperature in Celsius — this, not the air
    /// temperature, is what the heat/cold safety rules use.
    let apparentTemperatureC: Double
    /// Sustained wind speed in meters per second.
    let windSpeedMPS: Double
    /// Probability of precipitation, 0...1.
    let precipitationProbability: Double
    let isDaylight: Bool
}

/// Conditions for one hour of the forecast window.
struct HourlyWeather: Equatable, Codable, Identifiable, Sendable {
    var id: Date { date }
    let date: Date
    let condition: WeatherCondition
    let temperatureC: Double
    let apparentTemperatureC: Double
    let windSpeedMPS: Double
    let precipitationProbability: Double
    let isDaylight: Bool
}

/// Whether the provider was able to answer the official-alert query.
///
/// `.available` means the query returned a list (possibly empty), not that it
/// is safe to go outside. `.unavailable` means we have no official-alert answer.
enum OfficialAlertAvailability: String, Codable, Equatable, Sendable {
    case available
    case unavailable
}

/// A government or other official warning translated into provider-neutral data.
///
/// `metadataDate` is the provider's request metadata date. It describes when the
/// data was requested, not when the warning began, so it must not be
/// used as `SafetyAlert.effectiveAt` or as an onset time.
struct OfficialWeatherAlert: Equatable, Codable, Hashable, Identifiable, Sendable {
    var id: String { Self.stableID(source: source, detailsURL: detailsURL) }
    let summary: String
    let source: String
    let detailsURL: URL
    let severity: SafetySeverity
    /// When this warning data expires; not proof that the hazard has ended.
    let expirationDate: Date?
    let metadataDate: Date?

    init(
        summary: String,
        source: String,
        detailsURL: URL,
        severity: SafetySeverity,
        expirationDate: Date? = nil,
        metadataDate: Date? = nil
    ) {
        self.summary = summary
        self.source = source
        self.detailsURL = detailsURL
        self.severity = severity
        self.expirationDate = expirationDate
        self.metadataDate = metadataDate
    }

    /// A compact, stable ID across launches/devices, including with long URLs.
    /// Length-prefixing separates the original source from the URL unambiguously;
    /// SHA-256 avoids Swift's per-process randomized `hashValue`.
    static func stableID(source: String, detailsURL: URL) -> String {
        let material = Data("\(source.utf8.count):\(source)\(detailsURL.absoluteString)".utf8)
        let hex = SHA256.hash(data: material).map { String(format: "%02x", $0) }.joined()
        return "official.\(hex)"
    }
}

/// Provider-supplied attribution assets and legal link. Apple Weather requires
/// the combined mark and legal link when displaying its data.
///
/// The whole value on `SessionForecast` is optional because an attribution
/// request failure must not discard an otherwise usable weather response.
struct WeatherAttributionMetadata: Equatable, Codable, Hashable, Sendable {
    let serviceName: String
    let combinedMarkLightURL: URL
    let combinedMarkDarkURL: URL
    let legalPageURL: URL
}

/// Which implementation produced a forecast.
///
/// Carried through to the UI on purpose: the dashboard shows an attribution
/// line (required by WeatherKit's terms, and simply honest for Open-Meteo), so
/// the user can always tell which source is live rather than trusting that
/// sample data is real data.
enum WeatherSource: String, CaseIterable, Codable, Sendable {
    /// Apple WeatherKit, the production v1 source. Capability and account
    /// configuration are deployment concerns, not model state.
    case weatherKit
    /// Open-Meteo: free, no API key, non-commercial terms. Development/testing
    /// source while WeatherKit is unavailable.
    case openMeteo
    /// Deterministic sample data. DEBUG only — never selected automatically.
    case mock

    /// Short label for the debug menu.
    var displayName: String {
        switch self {
        case .weatherKit: return "WeatherKit"
        case .openMeteo: return "Open-Meteo"
        case .mock:      return "Sample data"
        }
    }

    /// Plain source label; Apple Weather's mark/link requirements are carried
    /// separately in `SessionForecast.attribution`.
    var attribution: String {
        switch self {
        case .weatherKit: return "  Apple Weather"
        case .openMeteo:  return "Weather data by Open-Meteo.com"
        case .mock:       return "Sample data (debug)"
        }
    }
}

/// The forecast for one session window, plus the source that produced it.
struct SessionForecast: Equatable, Sendable {
    let current: WeatherSnapshot
    /// Hourly entries starting at the current hour, trimmed to the requested
    /// session duration.
    let hourly: [HourlyWeather]
    let source: WeatherSource

    /// Official warnings returned by the provider for this location.
    let officialAlerts: [OfficialWeatherAlert]
    /// Whether the provider could answer the official-alert query. This status
    /// is intentionally independent from `officialAlerts`: unavailable does
    /// not mean that no warning exists.
    let officialAlertAvailability: OfficialAlertAvailability
    /// Apple Weather attribution, when WeatherKit returned it successfully.
    let attribution: WeatherAttributionMetadata?

    init(
        current: WeatherSnapshot,
        hourly: [HourlyWeather],
        source: WeatherSource,
        officialAlerts: [OfficialWeatherAlert] = [],
        officialAlertAvailability: OfficialAlertAvailability = .unavailable,
        attribution: WeatherAttributionMetadata? = nil
    ) {
        self.current = current
        self.hourly = hourly
        self.source = source
        self.officialAlerts = officialAlerts
        self.officialAlertAvailability = officialAlertAvailability
        self.attribution = attribution
    }

    /// The forecast window as a single sequence for rule evaluation: the
    /// current snapshot first, then every future hour. Safety rules must
    /// consider the current moment too — a thunderstorm *right now* is not a
    /// future problem.
    var everyMoment: [Moment] {
        var moments: [Moment] = [
            Moment(condition: current.condition,
                   apparentTemperatureC: current.apparentTemperatureC,
                   windSpeedMPS: current.windSpeedMPS,
                   precipitationProbability: current.precipitationProbability)
        ]
        moments.append(contentsOf: hourly.map {
            Moment(condition: $0.condition,
                   apparentTemperatureC: $0.apparentTemperatureC,
                   windSpeedMPS: $0.windSpeedMPS,
                   precipitationProbability: $0.precipitationProbability)
        })
        return moments
    }

    /// The subset of a forecast read by the local threshold-based safety rules.
    struct Moment: Equatable, Sendable {
        let condition: WeatherCondition
        let apparentTemperatureC: Double
        let windSpeedMPS: Double
        let precipitationProbability: Double
    }
}
