import Foundation
import CoreLocation
import WeatherKit

/// WeatherProvider backed by Apple WeatherKit.
///
/// This is the only production provider. Entitlement and membership state is a
/// deployment concern; a failed request is reported as a request failure rather
/// than guessed to be a particular account/configuration problem.
final class WeatherKitProvider: WeatherProvider {
    private let service: WeatherService
    private let now: () -> Date

    init(service: WeatherService = .shared, now: @escaping () -> Date = Date.init) {
        self.service = service
        self.now = now
    }

    func fetchForecast(for coordinate: Coordinate, duration: TimeInterval) async throws -> SessionForecast {
        let window = duration.clampedForecastWindow
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let requestedAt = now()

        // Independent metadata endpoint: failure must not discard the weather.
        async let attribution = fetchAttribution()

        let current: CurrentWeather
        let hourly: Forecast<HourWeather>
        do {
            (current, hourly) = try await service.weather(for: location, including: .current, .hourly)
        } catch {
            throw WeatherProviderError.requestFailed(underlying: error)
        }

        // Official alerts are optional by region and can fail independently of
        // the weather conditions. A nil result or failed alert query remains an
        // explicit unavailable status rather than an empty, safe answer.
        let rawAlerts: [WeatherKit.WeatherAlert]?
        do {
            rawAlerts = try await service.weather(for: location, including: .alerts)
        } catch {
            rawAlerts = nil
        }

        let hours = makeHourly(hourly, window: window, now: requestedAt)
        let snapshot = WeatherSnapshot(
            date: current.date,
            condition: Self.condition(from: current.condition),
            temperatureC: current.temperature.converted(to: .celsius).value,
            apparentTemperatureC: current.apparentTemperature.converted(to: .celsius).value,
            windSpeedMPS: current.wind.speed.converted(to: .metersPerSecond).value,
            // CurrentWeather has no precipitation chance; carry the matching
            // hour's value for precipitation guidance.
            precipitationProbability: hours.first?.precipitationProbability ?? 0,
            isDaylight: current.isDaylight
        )

        let officialAlerts = Self.makeOfficialAlerts(from: rawAlerts)

        return SessionForecast(
            current: snapshot,
            hourly: hours,
            source: .weatherKit,
            officialAlerts: officialAlerts,
            officialAlertAvailability: rawAlerts == nil ? .unavailable : .available,
            attribution: await attribution
        )
    }

    private func fetchAttribution() async -> WeatherAttributionMetadata? {
        do {
            let value = try await service.attribution
            return WeatherAttributionMetadata(
                serviceName: value.serviceName,
                combinedMarkLightURL: value.combinedMarkLightURL,
                combinedMarkDarkURL: value.combinedMarkDarkURL,
                legalPageURL: value.legalPageURL
            )
        } catch {
            return nil
        }
    }

    private func makeHourly(_ forecast: Forecast<HourWeather>, window: TimeInterval, now: Date) -> [HourlyWeather] {
        let end = now.addingTimeInterval(window)
        return forecast
            .filter { $0.date >= now.addingTimeInterval(-3600) && $0.date <= end }
            .map { hour in
                HourlyWeather(
                    date: hour.date,
                    condition: Self.condition(from: hour.condition),
                    temperatureC: hour.temperature.converted(to: .celsius).value,
                    apparentTemperatureC: hour.apparentTemperature.converted(to: .celsius).value,
                    windSpeedMPS: hour.wind.speed.converted(to: .metersPerSecond).value,
                    precipitationProbability: hour.precipitationChance,
                    isDaylight: hour.isDaylight
                )
            }
    }

    // MARK: - Official alert mapping (pure primitives)

    /// Maps the SDK alert value into the provider-neutral warning model.
    static func makeOfficialAlert(from alert: WeatherKit.WeatherAlert) -> OfficialWeatherAlert {
        makeOfficialAlert(
            summary: alert.summary,
            source: alert.source,
            detailsURL: alert.detailsURL,
            severityRawValue: alert.severity.rawValue,
            expirationDate: alert.metadata.expirationDate,
            metadataDate: alert.metadata.date
        )
    }

    /// Maps an optional SDK result while preserving the distinction between a
    /// known empty response and an unavailable response in the caller.
    static func makeOfficialAlerts(from alerts: [WeatherKit.WeatherAlert]?) -> [OfficialWeatherAlert] {
        alerts?.map { makeOfficialAlert(from: $0) } ?? []
    }

    /// Testable without constructing a WeatherKit value, whose initializer is
    /// not public in every SDK build.
    static func makeOfficialAlert(
        summary: String,
        source: String,
        detailsURL: URL,
        severityRawValue: String,
        expirationDate: Date?,
        metadataDate: Date?
    ) -> OfficialWeatherAlert {
        OfficialWeatherAlert(
            summary: summary,
            source: source,
            detailsURL: detailsURL,
            severity: safetySeverity(forGovernmentSeverity: severityRawValue),
            expirationDate: expirationDate,
            metadataDate: metadataDate
        )
    }

    /// Government severity is not a promise that the app can safely interpret
    /// every future value. Known values map conservatively; unknown values keep
    /// the original warning visible at advisory severity instead of guessing a
    /// more urgent hazard.
    static func safetySeverity(forGovernmentSeverity rawValue: String) -> SafetySeverity {
        switch rawValue.lowercased() {
        case "minor":
            return .advisory
        case "moderate":
            return .warning
        case "severe", "extreme":
            return .severe
        default:
            return .advisory
        }
    }

    /// Maps WeatherKit's 34-case condition enum onto our smaller vocabulary.
    ///
    /// WeatherKit's `symbolName` is intentionally not used: the app draws its own
    /// symbols so the UI doesn't change shape when the provider changes.
    static func condition(from condition: WeatherKit.WeatherCondition) -> WeatherCondition {
        switch condition {
        case .clear:
            return .clear
        case .mostlyClear:
            return .mostlyClear
        case .partlyCloudy, .haze, .smoky:
            return .partlyCloudy
        case .cloudy, .mostlyCloudy:
            return .overcast
        case .foggy:
            return .fog
        case .drizzle, .freezingDrizzle:
            return .drizzle
        case .rain, .sunShowers, .freezingRain, .wintryMix:
            return .rain
        case .heavyRain:
            return .heavyRain
        case .snow, .heavySnow, .flurries, .sunFlurries, .blowingSnow, .blizzard, .sleet:
            return .snow
        case .thunderstorms, .isolatedThunderstorms, .scatteredThunderstorms,
             .strongStorms, .hail, .tropicalStorm, .hurricane:
            return .thunderstorm
        case .windy, .breezy, .blowingDust, .hot, .frigid:
            // Not precipitation states: report them as overcast so theming and
            // symbols stay calm, and let the temperature/wind safety rules
            // speak for the actual hazard.
            return .overcast
        @unknown default:
            return .overcast
        }
    }
}
