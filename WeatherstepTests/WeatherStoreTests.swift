import Foundation
import Testing
@testable import Weatherstep

// The store is where the "which source answered, and did we fall back?" logic
// lives. That logic decides whether a user could ever be shown fake weather, so
// it is tested directly against injected providers rather than through the UI.
@MainActor
struct WeatherStoreTests {

    // MARK: - Source selection

    @Test func automaticPrefersWeatherKitWhenItWorks() async {
        let behavior = Behavior()
        behavior.results[.weatherKit] = .success(Self.forecast(.weatherKit))
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let store = Self.makeStore(behavior: behavior, preference: .automatic)

        await store.refresh()

        #expect(store.activeSource == .weatherKit)
        // The fallback must not even be attempted when the first source works.
        #expect(behavior.requested == [.weatherKit])
    }

    @Test func automaticFallsBackToOpenMeteoWhenWeatherKitIsUnavailable() async {
        let behavior = Behavior()
        behavior.results[.weatherKit] = .failure(WeatherProviderError.unavailable(reason: "no entitlement"))
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let store = Self.makeStore(behavior: behavior, preference: .automatic)

        await store.refresh()

        #expect(store.activeSource == .openMeteo)
        #expect(store.status == .loaded)
        #expect(behavior.requested == [.weatherKit, .openMeteo])
    }

    // An explicit choice must surface its own failure instead of being quietly
    // answered by a different service — otherwise the debug menu would lie.
    @Test func explicitSourceDoesNotFallBack() async {
        let behavior = Behavior()
        behavior.results[.weatherKit] = .failure(WeatherProviderError.unavailable(reason: "no entitlement"))
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let store = Self.makeStore(behavior: behavior, preference: .weatherKit)

        await store.refresh()

        #expect(store.activeSource == nil)
        #expect(store.forecast == nil)
        #expect(store.status.isUnavailable)
        #expect(behavior.requested == [.weatherKit])
    }

    @Test func mockIsUsedOnlyWhenExplicitlyChosen() async {
        let behavior = Behavior()
        behavior.results[.mock] = .success(Self.forecast(.mock))
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let store = Self.makeStore(behavior: behavior, preference: .mock)

        await store.refresh()

        #expect(store.activeSource == .mock)
        #expect(behavior.requested == [.mock])
    }

    // Once WeatherKit is known to be unavailable, later refreshes must not keep
    // paying for a doomed request every time.
    @Test func weatherKitIsNotRetriedAfterAnUnavailableResult() async {
        let behavior = Behavior()
        behavior.results[.weatherKit] = .failure(WeatherProviderError.unavailable(reason: "no entitlement"))
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let store = Self.makeStore(behavior: behavior, preference: .automatic)

        await store.refresh()
        await store.refresh(force: true)

        #expect(behavior.requested == [.weatherKit, .openMeteo, .openMeteo])
    }

    // A transient network failure is not proof the provider is unusable, so it
    // must not disable WeatherKit for the rest of the launch.
    @Test func transientFailureStillRetriesWeatherKitNextTime() async {
        let behavior = Behavior()
        behavior.results[.weatherKit] = .failure(WeatherProviderError.requestFailed(underlying: URLError(.timedOut)))
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let store = Self.makeStore(behavior: behavior, preference: .automatic)

        await store.refresh()
        await store.refresh(force: true)

        #expect(behavior.requested == [.weatherKit, .openMeteo, .weatherKit, .openMeteo])
    }

    // MARK: - State handling

    @Test func alertsAreDerivedFromTheFetchedForecast() async {
        let behavior = Behavior()
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo, condition: .thunderstorm))
        let store = Self.makeStore(behavior: behavior, preference: .openMeteo)

        await store.refresh()

        #expect(store.mostUrgentAlert?.id == "lightning")
    }

    // Stale weather beats no weather: a failed refresh must not blank the header.
    @Test func failedRefreshKeepsTheLastGoodForecast() async {
        let behavior = Behavior()
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo, condition: .thunderstorm))
        let store = Self.makeStore(behavior: behavior, preference: .openMeteo)
        await store.refresh()
        let alertsBefore = store.alerts

        behavior.results[.openMeteo] = .failure(WeatherProviderError.requestFailed(underlying: URLError(.notConnectedToInternet)))
        await store.refresh(force: true)

        #expect(store.forecast != nil)
        #expect(store.alerts == alertsBefore)
        #expect(store.status.isUnavailable)
        #expect(store.activeSource == .openMeteo)
    }

    @Test func missingLocationAccessLeavesTheAppWithoutWeather() async {
        let behavior = Behavior()
        let store = Self.makeStore(
            behavior: behavior,
            preference: .automatic,
            coordinateProvider: FailingCoordinateProvider(error: CoordinateProviderError.denied)
        )

        await store.refresh()

        #expect(store.forecast == nil)
        #expect(store.alerts.isEmpty)
        #expect(store.status.isUnavailable)
        #expect(behavior.requested.isEmpty)
    }

    // MARK: - Throttling

    @Test func comfortIsOptInAndSafetyAlwaysWinsActivityPriority() {
        let defaults = TestDefaults.make()
        let now = Date(timeIntervalSince1970: 1_759_755_600)
        let store = WeatherStore(now: { now }, defaults: defaults)
        let calm = Self.forecast(.mock)
        let next = HourlyWeather(date: now.addingTimeInterval(3600), condition: .rain,
            temperatureC: 18, apparentTemperatureC: 18, windSpeedMPS: 3, precipitationProbability: 0.8, isDaylight: true)
        store.seedForecast(SessionForecast(current: calm.current, hourly: [next], source: .mock))
        #expect(!store.comfortUpdatesEnabled)
        #expect(store.activityAlert == nil)
        #expect(store.comfortAlerts.count == 1)
        store.comfortUpdatesEnabled = true
        #expect(store.activityAlert?.isComfort == true)
        #expect(WeatherStore(defaults: defaults).comfortUpdatesEnabled)

        let fog = Self.forecast(.mock, condition: .fog)
        store.seedForecast(SessionForecast(current: fog.current, hourly: [next], source: .mock))
        #expect(store.activityAlert?.id == "fog")
        #expect(store.sessionAlerts.count == 2)
        store.comfortUpdatesEnabled = false
        #expect(store.sessionAlerts.map(\.id) == ["fog"])
        #expect(store.forecastLoadedAt == now)
    }

    @Test func refreshIsThrottledWithinTheMinimumInterval() async {
        let behavior = Behavior()
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let clock = FixedClock()
        let store = Self.makeStore(behavior: behavior, preference: .openMeteo, clock: clock)

        await store.refresh()
        clock.advance(by: 60)
        await store.refresh()

        #expect(behavior.requested == [.openMeteo])
    }

    @Test func forcedRefreshBypassesTheThrottle() async {
        let behavior = Behavior()
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let clock = FixedClock()
        let store = Self.makeStore(behavior: behavior, preference: .openMeteo, clock: clock)

        await store.refresh()
        await store.refresh(force: true)

        #expect(behavior.requested == [.openMeteo, .openMeteo])
    }

    @Test func refreshRunsAgainOnceTheIntervalHasElapsed() async {
        let behavior = Behavior()
        behavior.results[.openMeteo] = .success(Self.forecast(.openMeteo))
        let clock = FixedClock()
        let store = Self.makeStore(behavior: behavior, preference: .openMeteo, clock: clock)

        await store.refresh()
        clock.advance(by: 601)
        await store.refresh()

        #expect(behavior.requested == [.openMeteo, .openMeteo])
    }

    // MARK: - Helpers

    private static func makeStore(
        behavior: Behavior,
        preference: WeatherSourcePreference,
        // Optional rather than defaulted: default-argument expressions are
        // evaluated outside the actor, and these doubles are main-actor isolated.
        coordinateProvider: CoordinateProvider? = nil,
        clock: FixedClock? = nil
    ) -> WeatherStore {
        let clock = clock ?? FixedClock()
        return WeatherStore(
            coordinateProvider: coordinateProvider ?? FixedCoordinateProvider(),
            providerFactory: { source in BehaviorProvider(source: source, behavior: behavior) },
            sourcePreference: preference,
            now: { clock.now },
            defaults: TestDefaults.make()
        )
    }

    private static func forecast(_ source: WeatherSource, condition: WeatherCondition = .partlyCloudy) -> SessionForecast {
        let start = Date(timeIntervalSince1970: 1_759_755_600)
        return SessionForecast(
            current: WeatherSnapshot(
                date: start,
                condition: condition,
                temperatureC: 18,
                apparentTemperatureC: 18,
                windSpeedMPS: 3,
                precipitationProbability: 0.1,
                isDaylight: true
            ),
            hourly: [HourlyWeather(
                date: start,
                condition: condition,
                temperatureC: 18,
                apparentTemperatureC: 18,
                windSpeedMPS: 3,
                precipitationProbability: 0.1,
                isDaylight: true
            )],
            source: source
        )
    }
}

// MARK: - Test doubles

/// Shared, mutable fetch behavior plus a record of which sources were asked for.
///
/// Intentionally not actor-isolated, matching `MockHealthStepStore` in
/// HealthKitManagerTests: a plain type conforming to a plain protocol, so the
/// doubles stay usable from any test context.
private final class Behavior {
    enum Outcome {
        case success(SessionForecast)
        case failure(Error)
    }

    var results: [WeatherSource: Outcome] = [:]
    private(set) var requested: [WeatherSource] = []

    func record(_ source: WeatherSource) {
        requested.append(source)
    }
}

private final class BehaviorProvider: WeatherProvider {
    let source: WeatherSource
    let behavior: Behavior

    init(source: WeatherSource, behavior: Behavior) {
        self.source = source
        self.behavior = behavior
    }

    func fetchForecast(for coordinate: Coordinate, duration: TimeInterval) async throws -> SessionForecast {
        behavior.record(source)
        switch behavior.results[source] {
        case .success(let forecast): return forecast
        case .failure(let error):    throw error
        case nil:                    throw WeatherProviderError.unavailable(reason: "no stub configured for \(source.rawValue)")
        }
    }
}

private struct FixedCoordinateProvider: CoordinateProvider {
    var coordinate = Coordinate(latitude: 52.52, longitude: 13.42)

    func currentCoordinate() async throws -> Coordinate { coordinate }
}

private struct FailingCoordinateProvider: CoordinateProvider {
    let error: Error

    func currentCoordinate() async throws -> Coordinate { throw error }
}

private final class FixedClock {
    var now = Date(timeIntervalSince1970: 1_759_755_600)

    func advance(by interval: TimeInterval) {
        now = now.addingTimeInterval(interval)
    }
}

private enum TestDefaults {
    /// An isolated suite per call, so preferences never leak between tests or
    /// into the real app's defaults.
    static func make() -> UserDefaults {
        let suiteName = "WeatherstepTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}
