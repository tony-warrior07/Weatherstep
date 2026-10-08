import Foundation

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

/// Which implementation produced a forecast.
///
/// Carried through to the UI on purpose: the dashboard shows an attribution
/// line (required by WeatherKit's terms, and simply honest for Open-Meteo), so
/// the user can always tell which source is live rather than trusting that
/// sample data is real data.
enum WeatherSource: String, CaseIterable, Codable, Sendable {
    /// Apple WeatherKit. The intended v1 release source; requires the paid
    /// Apple Developer Program membership plus the WeatherKit capability.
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

    /// Attribution text shown under the weather header.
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

    /// The subset of a forecast that the safety rules read, so the evaluator
    /// never has to know about dates, sources, or lighting.
    struct Moment: Equatable, Sendable {
        let condition: WeatherCondition
        let apparentTemperatureC: Double
        let windSpeedMPS: Double
        let precipitationProbability: Double
    }
}
