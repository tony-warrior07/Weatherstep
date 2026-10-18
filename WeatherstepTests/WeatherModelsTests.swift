import Foundation
import Testing
@testable import Weatherstep

struct WeatherModelsTests {
    @Test func existingSessionForecastConstructionDefaultsOfficialMetadataSafely() {
        let current = WeatherSnapshot(
            date: Date(timeIntervalSince1970: 1_759_755_600),
            condition: .clear,
            temperatureC: 18,
            apparentTemperatureC: 18,
            windSpeedMPS: 3,
            precipitationProbability: 0,
            isDaylight: true
        )
        let forecast = SessionForecast(current: current, hourly: [], source: .mock)

        #expect(forecast.officialAlerts.isEmpty)
        #expect(forecast.officialAlertAvailability == .unavailable)
        #expect(forecast.attribution == nil)
    }

    @Test func availableEmptyOfficialResponseIsDistinctFromUnavailable() {
        let current = WeatherSnapshot(
            date: Date(timeIntervalSince1970: 1_759_755_600),
            condition: .clear,
            temperatureC: 18,
            apparentTemperatureC: 18,
            windSpeedMPS: 3,
            precipitationProbability: 0,
            isDaylight: true
        )
        let forecast = SessionForecast(
            current: current,
            hourly: [],
            source: .weatherKit,
            officialAlerts: [],
            officialAlertAvailability: .available
        )

        #expect(forecast.officialAlerts.isEmpty)
        #expect(forecast.officialAlertAvailability == .available)
        #expect(forecast.officialAlertAvailability != .unavailable)
    }
}
