import Foundation
import CoreLocation
import WeatherKit

/// WeatherProvider backed by Apple WeatherKit.
///
/// **This is the intended v1 release source**, and it cannot produce data yet:
/// WeatherKit requires the paid Apple Developer Program membership plus the
/// WeatherKit capability enabled on the App ID (`com.apple.developer.weatherkit`).
/// Neither is in place (TASKS.md Phase 0), so `WeatherService` fails here at
/// runtime even though this file compiles and its entitlement is absent.
///
/// Deliberately no entitlement has been added to Weatherstep.entitlements yet:
/// adding one that the provisioning profile doesn't carry breaks signing, and
/// the capability can only be enabled once the membership exists. When it does,
/// the only change needed is adding that entitlement — the rest of the app
/// already routes through this type.
///
/// This is also the single file that would change if WeatherKit's terms,
/// pricing, or availability moved (ROADMAP.md §4).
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

        let current: CurrentWeather
        let hourly: Forecast<HourWeather>
        do {
            (current, hourly) = try await service.weather(for: location, including: .current, .hourly)
        } catch {
            // Without the entitlement this is the path every call takes, so the
            // message names the real cause instead of a generic failure.
            throw WeatherProviderError.unavailable(
                reason: "WeatherKit request failed (missing Apple Developer Program membership / WeatherKit capability?): \(error.localizedDescription)"
            )
        }

        let hours = makeHourly(hourly, window: window, now: now())
        let snapshot = WeatherSnapshot(
            date: current.date,
            condition: Self.condition(from: current.condition),
            temperatureC: current.temperature.converted(to: .celsius).value,
            apparentTemperatureC: current.apparentTemperature.converted(to: .celsius).value,
            windSpeedMPS: current.wind.speed.converted(to: .metersPerSecond).value,
            // CurrentWeather has no precipitation chance; carry the matching
            // hour's value so the flood rule still sees a real number.
            precipitationProbability: hours.first?.precipitationProbability ?? 0,
            isDaylight: current.isDaylight
        )

        return SessionForecast(current: snapshot, hourly: hours, source: .weatherKit)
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
