import Foundation

/// Deterministic sample weather, with no network and no randomness.
///
/// Used by previews, unit tests, and the DEBUG "Sample data" source. Every
/// profile is hand-picked so that each safety rule in `SafetyEvaluator` has a
/// condition that triggers it — that's what makes the Live Activity's alert
/// banner demonstrable without waiting for a real thunderstorm.
///
/// It is never selected unless asked for explicitly, and never in a Release
/// build (`WeatherSourcePreference.allowsMock`).
final class MockWeatherProvider: WeatherProvider {
    let condition: WeatherCondition
    /// Shifts every temperature, so one debug knob can also exercise the
    /// extreme heat/cold rules (`.clear` at +15 °C becomes a 40 °C heat wave).
    let temperatureOffsetC: Double
    let isDaylight: Bool

    private let now: () -> Date
    private let calendar: Calendar

    init(
        condition: WeatherCondition? = nil,
        temperatureOffsetC: Double = 0,
        isDaylight: Bool = true,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current
    ) {
        // `nil` means "whatever the debug menu last picked", so the picker only
        // has to write one persisted value instead of rebuilding the provider
        // through a second code path. Explicit values (previews, tests) win.
        self.condition = condition ?? WeatherPreferences.storedMockCondition()
        self.temperatureOffsetC = temperatureOffsetC
        self.isDaylight = isDaylight
        self.now = now
        self.calendar = calendar
    }

    func fetchForecast(for coordinate: Coordinate, duration: TimeInterval) async throws -> SessionForecast {
        // Mock data is deliberately location-independent: the same fixture must
        // produce the same forecast anywhere, or tests would depend on where
        // they run.
        Self.build(
            condition: condition,
            temperatureOffsetC: temperatureOffsetC,
            isDaylight: isDaylight,
            hours: max(1, duration.clampedForecastWindow.forecastHours),
            reference: Self.startOfHour(containing: now(), calendar: calendar)
        )
    }

    /// Synchronous sample forecast for SwiftUI previews, which cannot await.
    static func sample(
        condition: WeatherCondition,
        hours: Int = 4,
        isDaylight: Bool = true,
        temperatureOffsetC: Double = 0,
        now: Date = Date()
    ) -> SessionForecast {
        build(
            condition: condition,
            temperatureOffsetC: temperatureOffsetC,
            isDaylight: isDaylight,
            hours: hours,
            reference: startOfHour(containing: now)
        )
    }

    private static func build(
        condition: WeatherCondition,
        temperatureOffsetC: Double,
        isDaylight: Bool,
        hours: Int,
        reference: Date
    ) -> SessionForecast {
        let profile = profile(for: condition)

        let current = WeatherSnapshot(
            date: reference,
            condition: condition,
            temperatureC: profile.temperatureC + temperatureOffsetC,
            apparentTemperatureC: profile.apparentTemperatureC + temperatureOffsetC,
            windSpeedMPS: profile.windSpeedMPS,
            precipitationProbability: profile.precipitationProbability,
            isDaylight: isDaylight
        )

        // One entry per hour of the window, drifting a little so the timeline
        // isn't a flat line and the hourly-forecast code gets exercised.
        let hourly = (0..<hours).map { offset -> HourlyWeather in
            let drift = Double(offset) * 0.4
            return HourlyWeather(
                date: reference.addingTimeInterval(TimeInterval(offset) * 3600),
                condition: condition,
                temperatureC: profile.temperatureC + temperatureOffsetC + drift,
                apparentTemperatureC: profile.apparentTemperatureC + temperatureOffsetC + drift,
                windSpeedMPS: profile.windSpeedMPS,
                precipitationProbability: profile.precipitationProbability,
                isDaylight: isDaylight
            )
        }

        return SessionForecast(current: current, hourly: hourly, source: .mock)
    }

    /// The hour containing `date`, so mock timestamps look like the real
    /// providers' hourly buckets instead of an arbitrary instant.
    static func startOfHour(containing date: Date, calendar: Calendar = .current) -> Date {
        let components = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        return calendar.date(from: components) ?? date
    }

    /// Sample values per condition. Wind speeds for `.thunderstorm` are set high
    /// enough to also trip the severe-wind rule, mirroring real storm cells.
    static func profile(for condition: WeatherCondition) -> Profile {
        switch condition {
        case .clear:        return Profile(temperatureC: 25, apparentTemperatureC: 26, windSpeedMPS: 2.0, precipitationProbability: 0.0)
        case .mostlyClear:  return Profile(temperatureC: 23, apparentTemperatureC: 23, windSpeedMPS: 2.5, precipitationProbability: 0.05)
        case .partlyCloudy: return Profile(temperatureC: 20, apparentTemperatureC: 20, windSpeedMPS: 3.5, precipitationProbability: 0.10)
        case .overcast:     return Profile(temperatureC: 17, apparentTemperatureC: 16, windSpeedMPS: 4.5, precipitationProbability: 0.25)
        case .fog:          return Profile(temperatureC: 9, apparentTemperatureC: 8, windSpeedMPS: 1.0, precipitationProbability: 0.20)
        case .drizzle:      return Profile(temperatureC: 12, apparentTemperatureC: 10, windSpeedMPS: 5.0, precipitationProbability: 0.60)
        case .rain:         return Profile(temperatureC: 11, apparentTemperatureC: 9, windSpeedMPS: 6.5, precipitationProbability: 0.80)
        case .heavyRain:    return Profile(temperatureC: 10, apparentTemperatureC: 8, windSpeedMPS: 9.0, precipitationProbability: 0.95)
        case .snow:         return Profile(temperatureC: -3, apparentTemperatureC: -7, windSpeedMPS: 5.0, precipitationProbability: 0.70)
        case .thunderstorm: return Profile(temperatureC: 21, apparentTemperatureC: 23, windSpeedMPS: 18.0, precipitationProbability: 0.85)
        }
    }

    struct Profile: Equatable {
        let temperatureC: Double
        let apparentTemperatureC: Double
        let windSpeedMPS: Double
        let precipitationProbability: Double
    }
}
