import SwiftUI

/// Dashboard weather header: current conditions, honest attribution, plain
/// outfit advice, and any active safety alerts.
///
/// This card is also what makes the weather theming legible. Without it the app
/// would silently change color with no explanation; with it, the tint is
/// obviously "the weather".
struct WeatherHeaderCard: View {
    @ObservedObject var store: WeatherStore
    @Environment(\.weatherPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let forecast = store.forecast {
                conditionsRow(for: forecast)
                detailRow(for: forecast)
                if let advice = store.outfitAdvice {
                    Text(advice)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Every alert, most urgent first: the severity sort in
                // SafetyEvaluator is what guarantees that ordering.
                ForEach(store.alerts) { alert in
                    SafetyAlertBanner(alert: alert)
                }
                if !store.alerts.isEmpty {
                    Text("Weatherstep alerts are informational and do not replace official warnings. Check your national meteorological service before making a safety decision.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                weatherAttribution(for: forecast)
            } else {
                unavailableState
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    @ViewBuilder
    private func weatherAttribution(for forecast: SessionForecast) -> some View {
        if let attribution = forecast.attribution {
            Link(destination: attribution.legalPageURL) {
                AsyncImage(url: colorScheme == .dark
                           ? attribution.combinedMarkDarkURL
                           : attribution.combinedMarkLightURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFit()
                    default:
                        Text(attribution.serviceName)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: 180, minHeight: 16, maxHeight: 22, alignment: .leading)
            }
            .accessibilityLabel("Weather attribution: \(attribution.serviceName)")
            .accessibilityHint("Opens the weather provider's legal information")
        } else {
            Text(forecast.source.attribution)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Sections

    private func conditionsRow(for forecast: SessionForecast) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: forecast.current.condition.symbolName(isDaylight: forecast.current.isDaylight))
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(palette.accent)
                .frame(width: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "%.0f°", forecast.current.temperatureC))
                    .font(Theme.hero(32, weight: .semibold))
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText())
                Text(forecast.current.condition.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Text("now")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    /// Wind and rain chance only appear when they're actually non-trivial, so
    /// the card stays quiet on a still, dry day.
    private func detailRow(for forecast: SessionForecast) -> some View {
        let windKMPH = forecast.current.windSpeedMPS * 3.6
        let rainChance = forecast.current.precipitationProbability
        var parts: [String] = []
        if windKMPH >= 10 {
            parts.append(String(format: "Wind %.0f km/h", windKMPH))
        }
        if rainChance >= 0.15 {
            parts.append("\(Int((rainChance * 100).rounded()))% rain")
        }

        return Group {
            if parts.isEmpty {
                EmptyView()
            } else {
                Text(parts.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Shown before the first load and whenever weather can't be fetched. States
    /// plainly that activity tracking is unaffected, because that's the real
    /// user question when a card goes blank.
    private var unavailableState: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "cloud.slash")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text("Weather unavailable")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(store.status == .loading
                     ? "Checking conditions for your location…"
                     : "Step and session tracking work exactly the same without it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }
}

#Preview("Thunderstorms — alert + palette") {
    let store = WeatherStore(sourcePreference: .mock)
    store.seedForecast(MockWeatherProvider.sample(condition: .thunderstorm))
    return WeatherHeaderCard(store: store)
        .padding()
        .environment(\.weatherPalette, Theme.palette(for: .thunderstorm, isDaylight: true))
}

#Preview("Clear day — warm palette") {
    let store = WeatherStore(sourcePreference: .mock)
    store.seedForecast(MockWeatherProvider.sample(condition: .clear))
    return WeatherHeaderCard(store: store)
        .padding()
        .environment(\.weatherPalette, Theme.palette(for: .clear, isDaylight: true))
}

#Preview("Unavailable") {
    WeatherHeaderCard(store: WeatherStore(sourcePreference: .openMeteo))
        .padding()
        .environment(\.weatherPalette, Theme.Palette.neutral)
}
