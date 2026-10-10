import Foundation
import Testing
@testable import Weatherstep

struct ComfortEvaluatorTests {
    private let now = Date(timeIntervalSince1970: 1_759_755_600)

    @Test(arguments: [WeatherCondition.rain, .snow])
    func precipitationAheadIsComfortWithStableIdentity(condition: WeatherCondition) throws {
        let forecast = forecast(next: condition)
        let alerts = ComfortEvaluator().alerts(for: forecast, now: now)
        let alert = try #require(alerts.first)
        #expect(alerts.count == 1)
        #expect(alert.isComfort)
        #expect(alert.id == "comfort.precipitation")
        #expect(alert.effectiveAt == now.addingTimeInterval(3600))
        #expect(alert.title == (condition == .snow ? "Snow ahead" : "Rain ahead"))
        #expect(SafetyEvaluator().alerts(for: forecast).isEmpty)
        #expect(ComfortEvaluator().alerts(for: forecast, now: now.addingTimeInterval(60)).first?.notificationVersion == alert.notificationVersion)
    }

    @Test func existingRainDoesNotCreateAnOnsetAlert() {
        #expect(ComfortEvaluator().alerts(for: forecast(current: .rain, next: .rain), now: now).isEmpty)
    }

    @Test(arguments: [-5.0, 5.0])
    func fiveDegreeChangeCreatesCoolingOrWarming(change: Double) {
        let alerts = ComfortEvaluator().alerts(for: forecast(temperatureChange: change), now: now)
        #expect(alerts.map(\.id) == [change < 0 ? "comfort.cooling" : "comfort.warming"])
        #expect(alerts.allSatisfy { $0.isComfort })
    }

    @Test func smallChangesAndHoursOutsideTheNextHourAreIgnored() {
        #expect(ComfortEvaluator().alerts(for: forecast(temperatureChange: 4.9, wind: 7.9), now: now).isEmpty)
        #expect(ComfortEvaluator().alerts(for: forecast(next: .rain, offset: 3601), now: now).isEmpty)
        #expect(ComfortEvaluator().alerts(for: forecast(next: .rain, offset: 0), now: now).isEmpty)
    }

    @Test func breezyWindIsComfortButStrongWindIsSafety() {
        #expect(ComfortEvaluator().alerts(for: forecast(wind: 8), now: now).map(\.id) == ["comfort.wind"])
        let strong = forecast(wind: SafetyEvaluator.warningWindMPS)
        #expect(ComfortEvaluator().alerts(for: strong, now: now).isEmpty)
        #expect(SafetyEvaluator().alerts(for: strong).map(\.id) == ["wind"])
    }

    @Test(arguments: [WeatherCondition.heavyRain, .thunderstorm])
    func hazardousPrecipitationIsNotAComfortRainAlert(condition: WeatherCondition) {
        let forecast = forecast(next: condition)
        #expect(ComfortEvaluator().alerts(for: forecast, now: now).isEmpty)
        #expect(!SafetyEvaluator().alerts(for: forecast).isEmpty)
    }

    private func forecast(current: WeatherCondition = .clear, next: WeatherCondition = .clear,
                          temperatureChange: Double = 0, wind: Double = 3, offset: TimeInterval = 3600) -> SessionForecast {
        SessionForecast(current: WeatherSnapshot(date: now, condition: current, temperatureC: 18,
            apparentTemperatureC: 18, windSpeedMPS: 3, precipitationProbability: 0, isDaylight: true),
            hourly: [HourlyWeather(date: now.addingTimeInterval(offset), condition: next, temperatureC: 18 + temperatureChange,
                apparentTemperatureC: 18 + temperatureChange, windSpeedMPS: wind,
                precipitationProbability: next.isPrecipitating ? 0.8 : 0, isDaylight: true)], source: .mock)
    }
}
