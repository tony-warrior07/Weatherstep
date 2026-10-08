import Foundation
import Testing
@testable import Weatherstep

struct OutfitAdviceTests {

    @Test func heavyRainAsksForWaterproofNotWaterResistant() {
        let advice = OutfitAdvice.advice(for: Self.snapshot(condition: .heavyRain, apparentC: 12))

        #expect(advice.localizedCaseInsensitiveContains("waterproof"))
    }

    @Test func drizzleSuggestsSomethingLighterThanRain() {
        let advice = OutfitAdvice.advice(for: Self.snapshot(condition: .drizzle, apparentC: 12))

        #expect(advice.localizedCaseInsensitiveContains("light"))
    }

    @Test func thunderstormMentionsShelter() {
        let advice = OutfitAdvice.advice(for: Self.snapshot(condition: .thunderstorm, apparentC: 21))

        #expect(advice.localizedCaseInsensitiveContains("shell"))
    }

    // Falls back to temperature when nothing is falling, so the line is always
    // useful rather than empty on a clear day.
    @Test func warmDryDaySuggestsLightLayers() {
        let advice = OutfitAdvice.advice(for: Self.snapshot(condition: .clear, apparentC: 30))

        #expect(advice.localizedCaseInsensitiveContains("light"))
    }

    @Test func freezingTemperatureSuggestsInsulation() {
        let advice = OutfitAdvice.advice(for: Self.snapshot(condition: .clear, apparentC: -4))

        #expect(advice.localizedCaseInsensitiveContains("insulated"))
    }

    // Wind only changes the advice once it's strong enough to feel, which is the
    // same threshold the safety rules use — one number, one meaning.
    @Test func strongWindAddsAWindproofNote() {
        let windy = OutfitAdvice.advice(for: Self.snapshot(condition: .overcast, apparentC: 15, windMPS: SafetyEvaluator.warningWindMPS))
        let calm = OutfitAdvice.advice(for: Self.snapshot(condition: .overcast, apparentC: 15, windMPS: SafetyEvaluator.warningWindMPS - 1))

        #expect(windy.localizedCaseInsensitiveContains("wind"))
        #expect(calm.localizedCaseInsensitiveContains("wind") == false)
    }

    private static func snapshot(condition: WeatherCondition, apparentC: Double, windMPS: Double = 3) -> WeatherSnapshot {
        WeatherSnapshot(
            date: Date(timeIntervalSince1970: 1_759_755_600),
            condition: condition,
            temperatureC: apparentC,
            apparentTemperatureC: apparentC,
            windSpeedMPS: windMPS,
            precipitationProbability: 0,
            isDaylight: true
        )
    }
}
