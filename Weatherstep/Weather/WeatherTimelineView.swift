import SwiftUI

/// One row in the opt-in planning forecast. The dashboard owns the four-hour
/// horizon; an active workout deliberately uses its shorter next-hour view.
struct WeatherTimelineItem: Identifiable, Equatable {
    let date: Date
    let condition: WeatherCondition
    let temperatureC: Double
    let precipitationProbability: Double
    let isDaylight: Bool
    let isCurrent: Bool

    var id: Date { date }

    var label: String {
        if isCurrent { return "Now" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

enum WeatherTimelineBuilder {
    /// Builds the current row plus the next four hourly buckets. Providers may
    /// include the current bucket in `hourly`, so dates are de-duplicated here
    /// instead of relying on one provider's array shape.
    static func items(from forecast: SessionForecast, futureHourLimit: Int = 4) -> [WeatherTimelineItem] {
        let current = WeatherTimelineItem(
            date: forecast.current.date,
            condition: forecast.current.condition,
            temperatureC: forecast.current.temperatureC,
            precipitationProbability: forecast.current.precipitationProbability,
            isDaylight: forecast.current.isDaylight,
            isCurrent: true
        )

        let end = forecast.current.date.addingTimeInterval(TimeInterval(futureHourLimit) * 3600)
        var seen = Set([current.date])
        let future = forecast.hourly
            .filter { $0.date > forecast.current.date && $0.date <= end }
            .sorted { $0.date < $1.date }
            .compactMap { hour -> WeatherTimelineItem? in
                guard seen.insert(hour.date).inserted else { return nil }
                return WeatherTimelineItem(
                    date: hour.date,
                    condition: hour.condition,
                    temperatureC: hour.temperatureC,
                    precipitationProbability: hour.precipitationProbability,
                    isDaylight: hour.isDaylight,
                    isCurrent: false
                )
            }

        return [current] + Array(future.prefix(futureHourLimit))
    }
}

/// The comfort forecast is opt-in. Safety alerts remain visible in the weather
/// header even when this card is hidden or when a forecast is unavailable.
struct WeatherTimelineView: View {
    @ObservedObject var store: WeatherStore
    @Environment(\.weatherPalette) private var palette

    var body: some View {
        if store.comfortUpdatesEnabled {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Label("Comfort forecast", systemImage: "calendar.badge.clock")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Spacer(minLength: 0)
                    Text("Next 4 hours")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let forecast = store.forecast {
                    let items = WeatherTimelineBuilder.items(from: forecast)
                    if items.isEmpty {
                        Text("No hourly forecast is available right now.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                timelineRow(item)
                                if index < items.count - 1 {
                                    Divider().padding(.leading, 84)
                                }
                            }
                        }
                    }

                    if store.mostUrgentAlert != nil {
                        Label(
                            "Safety alerts take priority; comfort notifications are paused while a safety condition is active.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    Text(store.status == .loading
                         ? "Checking the forecast for your location…"
                         : "Comfort forecasting is unavailable until a forecast is loaded.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let loadedAt = store.forecastLoadedAt {
                    Text("Updated \(loadedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .themedCard()
        }
    }

    private func timelineRow(_ item: WeatherTimelineItem) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.label)
                    .font(.subheadline.weight(item.isCurrent ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .frame(width: 72, alignment: .leading)
            }

            Image(systemName: item.condition.symbolName(isDaylight: item.isDaylight))
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(palette.accent)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.condition.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                if item.precipitationProbability >= 0.15 {
                    Text("\(Int((item.precipitationProbability * 100).rounded()))% precipitation")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            Text(String(format: "%.0f°", item.temperatureC))
                .font(Theme.hero(20, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.label), \(item.condition.displayName), \(String(format: "%.0f degrees", item.temperatureC))")
    }
}

#Preview("Enabled") {
    let store = WeatherStore(sourcePreference: .mock)
    store.comfortUpdatesEnabled = true
    store.seedForecast(MockWeatherProvider.sample(condition: .partlyCloudy))
    return WeatherTimelineView(store: store)
        .padding()
        .environment(\.weatherPalette, Theme.palette(for: .partlyCloudy, isDaylight: true))
}
