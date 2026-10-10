import Foundation
import Testing
@testable import Weatherstep

// Covers the two pieces of provider-specific knowledge that are easy to get
// wrong and impossible to eyeball: the WMO code table and the epoch/parallel-array
// decoding. Both are exercised through pure functions, so no network is involved.
struct OpenMeteoProviderTests {

    // MARK: - WMO code mapping

    @Test func wmoCodesMapToExpectedConditions() {
        #expect(OpenMeteoProvider.condition(forWMOCode: 0) == .clear)
        #expect(OpenMeteoProvider.condition(forWMOCode: 1) == .mostlyClear)
        #expect(OpenMeteoProvider.condition(forWMOCode: 2) == .partlyCloudy)
        #expect(OpenMeteoProvider.condition(forWMOCode: 3) == .overcast)
        #expect(OpenMeteoProvider.condition(forWMOCode: 45) == .fog)
        #expect(OpenMeteoProvider.condition(forWMOCode: 48) == .fog)
        #expect(OpenMeteoProvider.condition(forWMOCode: 55) == .drizzle)
        #expect(OpenMeteoProvider.condition(forWMOCode: 66) == .rain)
        #expect(OpenMeteoProvider.condition(forWMOCode: 65) == .heavyRain)
        #expect(OpenMeteoProvider.condition(forWMOCode: 75) == .snow)
        #expect(OpenMeteoProvider.condition(forWMOCode: 86) == .snow)
        #expect(OpenMeteoProvider.condition(forWMOCode: 81) == .rain)
        #expect(OpenMeteoProvider.condition(forWMOCode: 82) == .heavyRain)
        #expect(OpenMeteoProvider.condition(forWMOCode: 95) == .thunderstorm)
        #expect(OpenMeteoProvider.condition(forWMOCode: 99) == .thunderstorm)
    }

    // An unmapped code must never be presented as clear sky: that would hide
    // weather behind a "nothing to see" state.
    @Test func unknownWMOCodeDegradesToOvercast() {
        #expect(OpenMeteoProvider.condition(forWMOCode: 9999) == .overcast)
    }

    // MARK: - Payload decoding

    @Test func decodesPayloadIntoForecast() throws {
        let now = Date(timeIntervalSince1970: 1_759_755_600)
        let forecast = try OpenMeteoProvider.makeForecast(
            from: Self.fixture,
            window: 4 * 3600,
            now: now
        )

        #expect(forecast.source == .openMeteo)
        #expect(forecast.current.condition == .overcast)
        #expect(forecast.current.temperatureC == 14.3)
        #expect(forecast.current.apparentTemperatureC == 13.1)
        #expect(forecast.current.windSpeedMPS == 3.2)
        #expect(forecast.current.isDaylight)

        #expect(forecast.hourly.count == 3)
        #expect(forecast.hourly[2].condition == .thunderstorm)
        #expect(forecast.hourly[2].windSpeedMPS == 12.5)
        #expect(forecast.hourly[2].isDaylight == false)
    }

    // Open-Meteo reports precipitation probability as a percentage; the app's
    // model uses 0...1, and a missed conversion would silently make every
    // forecast look bone dry.
    @Test func convertsPercentageProbabilityToFraction() throws {
        let now = Date(timeIntervalSince1970: 1_759_755_600)
        let forecast = try OpenMeteoProvider.makeForecast(from: Self.fixture, window: 4 * 3600, now: now)

        #expect(abs(forecast.hourly[0].precipitationProbability - 0.10) < 0.0001)
        #expect(abs(forecast.hourly[2].precipitationProbability - 0.85) < 0.0001)
    }

    // `current` carries no precipitation chance, so it must inherit the current
    // hour's value so comfort forecasting can distinguish existing rain risk
    // from an upcoming change.
    @Test func currentInheritsPrecipitationChanceFromCurrentHour() throws {
        let now = Date(timeIntervalSince1970: 1_759_755_600)
        let forecast = try OpenMeteoProvider.makeForecast(from: Self.fixture, window: 4 * 3600, now: now)

        #expect(abs(forecast.current.precipitationProbability - 0.10) < 0.0001)
    }

    @Test func trimsHoursBeyondTheRequestedWindow() throws {
        let now = Date(timeIntervalSince1970: 1_759_755_600)
        let forecast = try OpenMeteoProvider.makeForecast(from: Self.fixture, window: 3600, now: now)

        // Include the current hour and the endpoint exactly one hour ahead;
        // exclude the thunderstorm two hours away.
        #expect(forecast.hourly.map(\.date) == [now, now.addingTimeInterval(3600)])
    }

    // Nulls inside the parallel arrays must drop only the affected hour.
    @Test func skipsHoursWithNullValues() throws {
        let now = Date(timeIntervalSince1970: 1_759_755_600)
        let forecast = try OpenMeteoProvider.makeForecast(from: Self.nullFixture, window: 4 * 3600, now: now)

        #expect(forecast.hourly.count == 2)
        #expect(forecast.hourly.map(\.date) == [
            Date(timeIntervalSince1970: 1_759_755_600),
            Date(timeIntervalSince1970: 1_759_762_800)
        ])
    }

    @Test func rejectsPayloadWithoutUsableCurrentConditions() {
        let now = Date(timeIntervalSince1970: 1_759_755_600)
        let empty = Data(#"{"hourly":{"time":[]}}"#.utf8)

        #expect(throws: WeatherProviderError.self) {
            _ = try OpenMeteoProvider.makeForecast(from: empty, window: 4 * 3600, now: now)
        }
    }

    @Test func rejectsMalformedPayload() {
        let now = Date(timeIntervalSince1970: 1_759_755_600)

        #expect(throws: WeatherProviderError.self) {
            _ = try OpenMeteoProvider.makeForecast(from: Data("not json".utf8), window: 4 * 3600, now: now)
        }
    }

    // MARK: - Fixtures

    /// Realistic `timeformat=unixtime` payload: three hours starting at
    /// 1_759_755_600, escalating from overcast to thunderstorms.
    private static let fixture = Data(#"""
    {
      "latitude": 52.52,
      "longitude": 13.42,
      "utc_offset_seconds": 7200,
      "timezone": "Europe/Berlin",
      "current": {
        "time": 1759755600,
        "interval": 900,
        "temperature_2m": 14.3,
        "apparent_temperature": 13.1,
        "weather_code": 3,
        "is_day": 1,
        "wind_speed_10m": 3.2
      },
      "hourly": {
        "time": [1759755600, 1759759200, 1759762800],
        "temperature_2m": [14.3, 15.0, 15.5],
        "apparent_temperature": [13.1, 13.8, 14.2],
        "weather_code": [3, 2, 95],
        "is_day": [1, 1, 0],
        "wind_speed_10m": [3.2, 4.0, 12.5],
        "precipitation_probability": [10, 25, 85]
      }
    }
    """#.utf8)

    /// Same shape with a null temperature and weather code in the middle hour.
    private static let nullFixture = Data(#"""
    {
      "current": {
        "time": 1759755600,
        "temperature_2m": 14.3,
        "apparent_temperature": 13.1,
        "weather_code": 3,
        "is_day": 1,
        "wind_speed_10m": 3.2
      },
      "hourly": {
        "time": [1759755600, 1759759200, 1759762800],
        "temperature_2m": [14.3, null, 15.5],
        "apparent_temperature": [13.1, null, 14.2],
        "weather_code": [3, null, 95],
        "is_day": [1, 1, 0],
        "wind_speed_10m": [3.2, 4.0, 12.5],
        "precipitation_probability": [10, 25, 85]
      }
    }
    """#.utf8)
}
