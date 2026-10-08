import Foundation
import Testing
@testable import Weatherstep

// One test per safety rule, plus the negative case. These are the rules that
// decide whether the app tells someone not to go outside, so they get pinned
// down explicitly rather than left to the UI.
struct SafetyEvaluatorTests {
    private let evaluator = SafetyEvaluator()

    // MARK: - Individual rules

    @Test func thunderstormProducesSevereLightningAlert() {
        let alerts = evaluator.alerts(for: Self.forecast(conditions: [.clear, .thunderstorm]))

        let lightning = alerts.first { $0.id == "lightning" }
        #expect(lightning?.severity == .severe)
    }

    @Test func severeSustainedWindProducesSevereAlert() {
        let alerts = evaluator.alerts(for: Self.forecast(windMPS: [4, SafetyEvaluator.severeWindMPS]))

        let wind = alerts.first { $0.id == "wind" }
        #expect(wind?.severity == .severe)
        #expect(wind?.message.contains("km/h") == true)
    }

    @Test func moderateWindProducesWarningNotSevere() {
        let alerts = evaluator.alerts(for: Self.forecast(windMPS: [SafetyEvaluator.warningWindMPS]))

        let wind = alerts.first { $0.id == "wind" }
        #expect(wind?.severity == .warning)
    }

    @Test func calmWindProducesNoWindAlert() {
        let alerts = evaluator.alerts(for: Self.forecast(windMPS: [SafetyEvaluator.warningWindMPS - 1]))

        #expect(alerts.contains { $0.id == "wind" } == false)
    }

    @Test func extremeHeatProducesSevereAlert() {
        let alerts = evaluator.alerts(for: Self.forecast(apparentC: [SafetyEvaluator.severeHeatC]))

        #expect(alerts.first { $0.id == "heat" }?.severity == .severe)
    }

    @Test func hotConditionsProduceWarning() {
        let alerts = evaluator.alerts(for: Self.forecast(apparentC: [SafetyEvaluator.warningHeatC]))

        #expect(alerts.first { $0.id == "heat" }?.severity == .warning)
    }

    @Test func extremeColdProducesSevereAlert() {
        let alerts = evaluator.alerts(for: Self.forecast(apparentC: [SafetyEvaluator.severeColdC]))

        #expect(alerts.first { $0.id == "cold" }?.severity == .severe)
    }

    // The flood rule is about duration, not a single wet hour: that distinction
    // is the entire reason the app looks at a window instead of a moment.
    @Test func sustainedRainProducesStandingWaterAlert() {
        let alerts = evaluator.alerts(for: Self.forecast(precipitation: [0.9, 0.95]))

        #expect(alerts.first { $0.id == "flood" }?.severity == .warning)
    }

    @Test func aSingleWetHourDoesNotTripTheFloodRule() {
        let alerts = evaluator.alerts(for: Self.forecast(precipitation: [0.9, 0.1]))

        #expect(alerts.contains { $0.id == "flood" } == false)
    }

    @Test func heavyRainTripsTheFloodRuleImmediately() {
        let alerts = evaluator.alerts(for: Self.forecast(conditions: [.heavyRain], precipitation: [0.2]))

        #expect(alerts.first { $0.id == "flood" }?.severity == .warning)
    }

    @Test func fogProducesAdvisory() {
        let alerts = evaluator.alerts(for: Self.forecast(conditions: [.fog]))

        #expect(alerts.first { $0.id == "fog" }?.severity == .advisory)
    }

    @Test func benignWeatherProducesNoAlerts() {
        let alerts = evaluator.alerts(for: Self.forecast(
            conditions: [.partlyCloudy, .clear],
            apparentC: [18, 16],
            windMPS: [3, 4],
            precipitation: [0, 0]
        ))

        #expect(alerts.isEmpty)
    }

    // MARK: - Ordering

    // The Live Activity and the dashboard banner both present the first alert, so
    // "most urgent first" has to be guaranteed, not incidental.
    @Test func alertsAreSortedMostUrgentFirst() {
        let alerts = evaluator.alerts(for: Self.forecast(
            conditions: [.fog, .thunderstorm],
            windMPS: [1, 1],
            precipitation: [0.9, 0.9]
        ))

        #expect(alerts.count >= 3)
        #expect(alerts.first?.severity == .severe)
        #expect(alerts.last?.severity == .advisory)
        // Strictly non-increasing, so nothing severe can hide behind an advisory.
        #expect(zip(alerts, alerts.dropFirst()).allSatisfy { $0.severity >= $1.severity })
    }

    // Identical inputs must produce an identical array: a reshuffle between
    // refreshes would make the Live Activity re-render for no reason.
    @Test func alertOrderIsStableForEqualSeverities() {
        let forecast = Self.forecast(windMPS: [SafetyEvaluator.severeWindMPS], precipitation: [0.95])

        #expect(evaluator.alerts(for: forecast).map(\.id) == evaluator.alerts(for: forecast).map(\.id))
    }

    // MARK: - Fixture helper

    /// Builds a forecast whose `current` moment and hourly entries share one
    /// value per supplied array index, so each rule can be isolated by passing a
    /// single-element array.
    private static func forecast(
        conditions: [WeatherCondition] = [.clear],
        apparentC: [Double] = [18],
        windMPS: [Double] = [3],
        precipitation: [Double] = [0]
    ) -> SessionForecast {
        // Every array is padded to the longest one so callers can pass only the
        // dimension they care about.
        let count = max(conditions.count, apparentC.count, windMPS.count, precipitation.count)
        func value<T>(_ array: [T], _ fallback: T, at index: Int) -> T {
            guard !array.isEmpty else { return fallback }
            return array[index % array.count]
        }

        let start = Date(timeIntervalSince1970: 1_759_755_600)
        let moments = (0..<count).map { index in
            (
                condition: value(conditions, .clear, at: index),
                apparent: value(apparentC, 18, at: index),
                wind: value(windMPS, 3, at: index),
                precipitation: value(precipitation, 0, at: index)
            )
        }

        let first = moments[0]
        let current = WeatherSnapshot(
            date: start,
            condition: first.condition,
            temperatureC: first.apparent,
            apparentTemperatureC: first.apparent,
            windSpeedMPS: first.wind,
            precipitationProbability: first.precipitation,
            isDaylight: true
        )
        let hourly = moments.enumerated().map { index, moment in
            HourlyWeather(
                date: start.addingTimeInterval(TimeInterval(index) * 3600),
                condition: moment.condition,
                temperatureC: moment.apparent,
                apparentTemperatureC: moment.apparent,
                windSpeedMPS: moment.wind,
                precipitationProbability: moment.precipitation,
                isDaylight: true
            )
        }
        return SessionForecast(current: current, hourly: hourly, source: .mock)
    }
}
