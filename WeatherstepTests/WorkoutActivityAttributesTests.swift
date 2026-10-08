import Foundation
import Testing
@testable import Weatherstep

// The Live Activity's content state is encoded by the app and decoded by the
// widget extension in a *separate process*. These tests pin down the two things
// that can silently break that handoff: the Codable round trip, and the
// equality semantics the update throttle depends on.
struct WorkoutActivityAttributesTests {

    @Test func contentStateSurvivesACodableRoundTrip() throws {
        let state = WorkoutActivityAttributes.ContentState(
            sessionStart: Date(timeIntervalSince1970: 1_759_755_600),
            distanceMeters: 3240.5,
            conditionSymbol: "cloud.bolt.rain.fill",
            temperatureC: 21.5,
            alert: Self.lightningAlert,
            updatedAt: Date(timeIntervalSince1970: 1_759_755_900)
        )

        let decoded = try Self.roundTrip(state)

        #expect(decoded == state)
        #expect(decoded.alert == Self.lightningAlert)
        #expect(decoded.alert?.severity == .severe)
    }

    @Test func contentStateRoundTripsWithNoWeatherOrAlert() throws {
        let state = WorkoutActivityAttributes.ContentState(
            sessionStart: Date(timeIntervalSince1970: 1_759_755_600),
            distanceMeters: 0,
            conditionSymbol: nil,
            temperatureC: nil,
            alert: nil,
            updatedAt: Date(timeIntervalSince1970: 1_759_755_600)
        )

        #expect(try Self.roundTrip(state) == state)
    }

    // Attributes are shared across the process boundary too, so they get the
    // same treatment.
    @Test func attributesSurviveACodableRoundTrip() throws {
        let decoded = try Self.roundTrip(WorkoutActivityAttributes.openWorkout)

        #expect(decoded.sessionKindLabel == "Open Workout")
    }

    // The controller throttles updates by comparing fields, precisely because a
    // whole-value comparison would never match: `updatedAt` changes on every
    // call. This test documents the trap so a future "simplification" to
    // `lastPushed != candidate` doesn't silently push on every tick.
    @Test func statesDifferingOnlyInTimestampAreNotEqual() {
        let base = WorkoutActivityAttributes.ContentState(
            sessionStart: Date(timeIntervalSince1970: 1_759_755_600),
            distanceMeters: 100,
            conditionSymbol: "sun.max.fill",
            temperatureC: 18,
            alert: nil,
            updatedAt: Date(timeIntervalSince1970: 1_759_755_600)
        )
        let later = WorkoutActivityAttributes.ContentState(
            sessionStart: base.sessionStart,
            distanceMeters: base.distanceMeters,
            conditionSymbol: base.conditionSymbol,
            temperatureC: base.temperatureC,
            alert: base.alert,
            updatedAt: Date(timeIntervalSince1970: 1_759_755_960)
        )

        #expect(base != later)
        // The fields the controller *does* compare are identical, which is why
        // the throttle can work at all.
        #expect(base.alert == later.alert)
        #expect(base.distanceMeters == later.distanceMeters)
        #expect(base.conditionSymbol == later.conditionSymbol)
    }

    @Test func severityOrdersFromAdvisoryToSevere() {
        #expect(SafetySeverity.advisory < SafetySeverity.warning)
        #expect(SafetySeverity.warning < SafetySeverity.severe)

        let sorted = [SafetySeverity.severe, .advisory, .warning].sorted()
        #expect(sorted == [.advisory, .warning, .severe])
    }

    // The widget and the app must agree on severity, or the banner and the
    // Dynamic Island tint would disagree about the same alert.
    @Test func severityLabelsMatchTheSharedVocabulary() {
        #expect(SafetySeverity.severe.label == "Severe")
        #expect(SafetySeverity.warning.label == "Warning")
        #expect(SafetySeverity.advisory.label == "Advisory")
    }

    // MARK: - Helpers

    private static let lightningAlert = SafetyAlert(
        id: "lightning",
        title: "Lightning risk",
        message: "Thunderstorms in your session window.",
        severity: .severe,
        systemImage: "cloud.bolt.rain.fill"
    )

    private static func roundTrip<T: Codable>(_ value: T) throws -> T {
        let data = try JSONEncoder().encode(value)
        return try JSONDecoder().decode(T.self, from: data)
    }
}
