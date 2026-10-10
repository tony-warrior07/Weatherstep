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
            sessionEnd: nil,
            distanceMeters: 3240.5,
            steps: 4186,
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
            sessionEnd: nil,
            distanceMeters: 0,
            steps: nil,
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
            sessionEnd: nil,
            distanceMeters: 100,
            steps: 100,
            conditionSymbol: "sun.max.fill",
            temperatureC: 18,
            alert: nil,
            updatedAt: Date(timeIntervalSince1970: 1_759_755_600)
        )
        let later = WorkoutActivityAttributes.ContentState(
            sessionStart: base.sessionStart,
            sessionEnd: base.sessionEnd,
            distanceMeters: base.distanceMeters,
            steps: base.steps,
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
        #expect(base.steps == later.steps)
    }

    @Test func completedStateCarriesAnEndDateForAStableTimer() throws {
        let endDate = Date(timeIntervalSince1970: 1_759_756_200)
        let state = WorkoutActivityAttributes.ContentState(
            sessionStart: Date(timeIntervalSince1970: 1_759_755_600),
            sessionEnd: endDate,
            distanceMeters: 1000,
            steps: 1400,
            conditionSymbol: nil,
            temperatureC: nil,
            alert: nil,
            updatedAt: endDate
        )

        #expect(state.sessionEnd == endDate)
        #expect(try Self.roundTrip(state) == state)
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

    @Test func comfortOccurrenceAndSessionIdentitySurviveEncoding() throws {
        let alert = SafetyAlert(id: "comfort.rain", title: "Rain ahead", message: "Bring a layer.",
            severity: .advisory, systemImage: "cloud.rain", category: .comfort, effectiveAt: Date(timeIntervalSince1970: 5000))
        let state = Self.state(alert: alert)
        #expect(try Self.roundTrip(state) == state)
        let attributes = WorkoutActivityAttributes(sessionKindLabel: "Open Workout", sessionIdentifier: UUID())
        #expect(try Self.roundTrip(attributes).sessionIdentifier == attributes.sessionIdentifier)
    }

    @Test func updatePolicyThrottlesMetricsButImmediatelyPushesAlertsAndCompletion() {
        let previous = Self.state()
        #expect(WorkoutActivityUpdatePolicy.shouldPush(previous, after: nil))
        #expect(!WorkoutActivityUpdatePolicy.shouldPush(Self.state(age: 14, distance: 100), after: previous))
        #expect(!WorkoutActivityUpdatePolicy.shouldPush(Self.state(age: 15, distance: 9), after: previous))
        #expect(WorkoutActivityUpdatePolicy.shouldPush(Self.state(age: 15, distance: 10), after: previous))
        #expect(WorkoutActivityUpdatePolicy.shouldPush(Self.state(age: 15, steps: 1), after: previous))
        #expect(WorkoutActivityUpdatePolicy.shouldPush(Self.state(age: 60), after: previous))
        #expect(WorkoutActivityUpdatePolicy.shouldPush(Self.state(age: 1, alert: Self.lightningAlert), after: previous))
        #expect(WorkoutActivityUpdatePolicy.shouldPush(Self.state(age: 1, ended: true), after: previous))
    }

    @Test func weatherExpiresDespiteFreshSensorHeartbeats() {
        let state = Self.state(age: 800)
        #expect(!state.weatherIsStale(at: state.sessionStart.addingTimeInterval(899)))
        #expect(state.weatherIsStale(at: state.sessionStart.addingTimeInterval(900)))
        #expect(state.staleDate == state.sessionStart.addingTimeInterval(900))
    }

    @Test func completedTimerDependsOnlyOnTheRecordedEndDate() {
        let start = Date(timeIntervalSince1970: 1000)
        #expect(WorkoutElapsedTime.formatted(from: start, to: start.addingTimeInterval(61)) == "1:01")
        #expect(WorkoutElapsedTime.formatted(from: start, to: start.addingTimeInterval(3661)) == "1:01:01")
        #expect(WorkoutElapsedTime.formatted(from: start, to: start.addingTimeInterval(-1)) == "0:00")
    }

    private static func state(age: TimeInterval = 0, distance: Double = 0, steps: Int? = 0,
                              alert: SafetyAlert? = nil, ended: Bool = false) -> WorkoutActivityAttributes.ContentState {
        let start = Date(timeIntervalSince1970: 1000)
        return WorkoutActivityAttributes.ContentState(sessionStart: start, sessionEnd: ended ? start.addingTimeInterval(age) : nil,
            distanceMeters: distance, steps: steps, conditionSymbol: "sun.max", temperatureC: 18,
            alert: alert, updatedAt: start.addingTimeInterval(age), weatherUpdatedAt: start)
    }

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
