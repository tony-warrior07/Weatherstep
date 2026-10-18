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

    // Probability is not rainfall amount or evidence of flooding.
    @Test func sustainedHighRainProbabilityDoesNotProduceASafetyAlert() {
        let alerts = evaluator.alerts(for: Self.forecast(precipitation: [0.9, 0.95]))

        #expect(alerts.isEmpty)
    }

    @Test func aSingleWetHourDoesNotTripTheHeavyRainRule() {
        let alerts = evaluator.alerts(for: Self.forecast(precipitation: [0.9, 0.1]))

        #expect(alerts.contains { $0.id == "heavyRain" } == false)
    }

    @Test func heavyRainTripsTheHeavyRainRuleImmediately() {
        let alerts = evaluator.alerts(for: Self.forecast(conditions: [.heavyRain], precipitation: [0.2]))

        #expect(alerts.first { $0.id == "heavyRain" }?.severity == .warning)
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
            conditions: [.fog, .thunderstorm, .heavyRain],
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

    @Test func officialWarningKeepsItsSourceAndLinkAndWinsEqualSeverityTies() {
        let detailsURL = URL(string: "https://alerts.example.test/official/heavy-rain")!
        let warning = OfficialWeatherAlert(
            summary: "Amtliche Starkregenwarnung",
            source: "Deutscher Wetterdienst",
            detailsURL: detailsURL,
            severity: .warning,
            expirationDate: Self.start.addingTimeInterval(3600),
            metadataDate: Self.start.addingTimeInterval(600)
        )
        let alerts = evaluator.alerts(for: Self.forecastWithOfficial(
            [warning],
            availability: .available,
            conditions: [.heavyRain]
        ), now: Self.start)

        #expect(alerts.first?.id == warning.id)
        #expect(alerts.first?.severity == .warning)
        #expect(alerts.first?.title == "Amtliche Starkregenwarnung")
        #expect(alerts.first?.source == "Deutscher Wetterdienst")
        #expect(alerts.first?.detailsURL == detailsURL)
        #expect(alerts.first?.effectiveAt == nil)
        #expect(alerts.contains { $0.id == "heavyRain" })
    }

    @Test func officialWarningsExpireAtTheBoundary() {
        let now = Self.start
        let expired = OfficialWeatherAlert(
            summary: "Expired",
            source: "Source",
            detailsURL: URL(string: "https://alerts.example.test/expired")!,
            severity: .warning,
            expirationDate: now,
            metadataDate: now.addingTimeInterval(3600)
        )
        let active = OfficialWeatherAlert(
            summary: "Active",
            source: "Source",
            detailsURL: URL(string: "https://alerts.example.test/active")!,
            severity: .warning,
            expirationDate: now.addingTimeInterval(1),
            metadataDate: now.addingTimeInterval(3600)
        )

        let alerts = evaluator.alerts(for: Self.forecastWithOfficial(
            [expired, active],
            availability: .available
        ), now: now)

        #expect(alerts.contains { $0.id == expired.id } == false)
        #expect(alerts.contains { $0.id == active.id })
    }

    @Test func metadataDateDoesNotBecomeAnAlertOnset() {
        let warning = OfficialWeatherAlert(
            summary: "Warning issued later in the response metadata",
            source: "Source",
            detailsURL: URL(string: "https://alerts.example.test/metadata-date")!,
            severity: .advisory,
            expirationDate: Self.start.addingTimeInterval(3600),
            metadataDate: Self.start.addingTimeInterval(7200)
        )

        let alert = evaluator.alerts(for: Self.forecastWithOfficial(
            [warning],
            availability: .available
        ), now: Self.start).first { $0.id == warning.id }

        #expect(alert != nil)
        #expect(alert?.effectiveAt == nil)
    }

    @Test func duplicateOfficialWarningsCollapseDeterministically() {
        let detailsURL = URL(string: "https://alerts.example.test/duplicate")!
        let advisory = OfficialWeatherAlert(
            summary: "Duplicate advisory",
            source: "Source",
            detailsURL: detailsURL,
            severity: .advisory,
            expirationDate: Self.start.addingTimeInterval(3600)
        )
        let severe = OfficialWeatherAlert(
            summary: "Duplicate severe",
            source: "Source",
            detailsURL: detailsURL,
            severity: .severe,
            expirationDate: Self.start.addingTimeInterval(3600)
        )

        let alerts = evaluator.alerts(for: Self.forecastWithOfficial(
            [advisory, severe, advisory],
            availability: .available
        ), now: Self.start)
        let matching = alerts.filter { $0.id == advisory.id }

        #expect(matching.count == 1)
        #expect(matching.first?.severity == .severe)
        #expect(matching.first?.title == "Duplicate severe")
    }

    @Test func unavailableOfficialAlertsDoNotSuppressDistinctLocalHazards() {
        let warning = OfficialWeatherAlert(
            summary: "Official warning with unavailable status",
            source: "Source",
            detailsURL: URL(string: "https://alerts.example.test/unavailable")!,
            severity: .warning,
            expirationDate: Self.start.addingTimeInterval(3600)
        )
        let alerts = evaluator.alerts(for: Self.forecastWithOfficial(
            [warning],
            availability: .unavailable,
            conditions: [.heavyRain]
        ), now: Self.start)

        #expect(alerts.contains { $0.id == warning.id })
        #expect(alerts.contains { $0.id == "heavyRain" })
    }

    @Test func nonEnglishOfficialSummaryDoesNotSuppressADistinctLocalHazard() {
        let warning = OfficialWeatherAlert(
            summary: "Alerte de brouillard",
            source: "Météo-France",
            detailsURL: URL(string: "https://alerts.example.test/fog")!,
            severity: .advisory,
            expirationDate: Self.start.addingTimeInterval(3600)
        )

        let alerts = evaluator.alerts(for: Self.forecastWithOfficial(
            [warning],
            availability: .available,
            conditions: [.fog]
        ), now: Self.start)

        #expect(alerts.contains { $0.id == warning.id })
        #expect(alerts.contains { $0.id == "fog" })
    }

    // MARK: - Fixture helper

    private static let start = Date(timeIntervalSince1970: 1_759_755_600)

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

        let start = Self.start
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

    private static func forecastWithOfficial(
        _ officialAlerts: [OfficialWeatherAlert],
        availability: OfficialAlertAvailability,
        conditions: [WeatherCondition] = [.clear]
    ) -> SessionForecast {
        let base = forecast(conditions: conditions)
        return SessionForecast(
            current: base.current,
            hourly: base.hourly,
            source: base.source,
            officialAlerts: officialAlerts,
            officialAlertAvailability: availability
        )
    }
}
