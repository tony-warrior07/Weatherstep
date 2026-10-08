import Foundation
import Testing
@testable import Weatherstep

struct WeatherSourcePreferenceTests {

    @Test func defaultsToAutomaticWhenNothingIsStored() {
        #expect(WeatherSourcePreference.stored(in: makeDefaults()) == .automatic)
    }

    @Test func roundTripsThroughUserDefaults() {
        let defaults = makeDefaults()

        WeatherSourcePreference.openMeteo.store(in: defaults)

        #expect(WeatherSourcePreference.stored(in: defaults) == .openMeteo)
    }

    // A value written by a future or older build must not leave the app stuck
    // with no weather source at all.
    @Test func unrecognizedStoredValueFallsBackToAutomatic() {
        let defaults = makeDefaults()
        defaults.set("somethingElse", forKey: WeatherSourcePreference.defaultsKey)

        #expect(WeatherSourcePreference.stored(in: defaults) == .automatic)
    }

    @Test func onlyAutomaticAllowsFallback() {
        #expect(WeatherSourcePreference.automatic.allowsFallback)
        #expect(WeatherSourcePreference.weatherKit.allowsFallback == false)
        #expect(WeatherSourcePreference.openMeteo.allowsFallback == false)
        #expect(WeatherSourcePreference.mock.allowsFallback == false)
    }

    @Test func automaticTriesWeatherKitFirstThenOpenMeteo() {
        #expect(WeatherSourcePreference.automatic.candidateSources(weatherKitUsable: true) == [.weatherKit, .openMeteo])
    }

    @Test func automaticSkipsWeatherKitOnceItIsKnownUnusable() {
        #expect(WeatherSourcePreference.automatic.candidateSources(weatherKitUsable: false) == [.openMeteo])
    }

    @Test func explicitPreferencesUseASingleSource() {
        #expect(WeatherSourcePreference.weatherKit.candidateSources(weatherKitUsable: true) == [.weatherKit])
        #expect(WeatherSourcePreference.openMeteo.candidateSources(weatherKitUsable: true) == [.openMeteo])
    }

    // Release builds must never serve sample data, even if a preference left
    // over from a debug session says otherwise. `allowsMock` is true under the
    // Debug test configuration, so the guard is asserted through the same flag
    // the production code uses rather than by faking a Release build.
    @Test func mockIsOnlyOfferedWhenAllowed() {
        let candidates = WeatherSourcePreference.mock.candidateSources(weatherKitUsable: true)

        if WeatherSourcePreference.allowsMock {
            #expect(candidates == [.mock])
        } else {
            #expect(candidates.isEmpty)
        }
    }

    private func makeDefaults() -> UserDefaults {
        let suiteName = "WeatherstepTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }
}
