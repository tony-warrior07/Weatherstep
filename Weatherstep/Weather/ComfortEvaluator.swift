import Foundation

/// Hourly forecasts support approximate times, not minute-accurate onset or
/// "rain by mile 4". Open workouts look one hour ahead; thresholds live here.
struct ComfortEvaluator {
    static let precipitationChance = 0.6
    static let temperatureChangeC = 5.0
    static let windMPS = 8.0

    func alerts(for forecast: SessionForecast, now: Date) -> [SafetyAlert] {
        let current = forecast.current
        let hours = forecast.hourly.filter {
            $0.date > now && $0.date <= now.addingTimeInterval(3600)
        }.sorted { $0.date < $1.date }
        guard let next = hours.first else { return [] }
        var result: [SafetyAlert] = []
        func add(_ id: String, _ title: String, _ message: String, _ symbol: String) {
            result.append(SafetyAlert(id: "comfort.\(id)", title: title,
                                      message: message, severity: .advisory,
                                      systemImage: symbol, category: .comfort,
                                      effectiveAt: next.date))
        }
        if !current.condition.isPrecipitating,
           current.precipitationProbability < Self.precipitationChance,
           next.condition != .thunderstorm, next.condition != .heavyRain,
           next.condition.isPrecipitating || next.precipitationProbability >= Self.precipitationChance {
            add("precipitation", next.condition == .snow ? "Snow ahead" : "Rain ahead",
                "Precipitation is forecast around \(next.date.formatted(date: .omitted, time: .shortened)). Consider a weatherproof layer.",
                next.condition == .snow ? "cloud.snow.fill" : "cloud.rain.fill")
        }
        let change = next.apparentTemperatureC - current.apparentTemperatureC
        if abs(change) >= Self.temperatureChangeC {
            add(change < 0 ? "cooling" : "warming", change < 0 ? "Getting cooler" : "Getting warmer",
                String(format: "Feels like %.0f °C in the next hour. %@", next.apparentTemperatureC,
                       change < 0 ? "An extra layer may help." : "Consider lighter layers and water."),
                change < 0 ? "thermometer.snowflake" : "thermometer.sun.fill")
        }
        if current.windSpeedMPS < Self.windMPS, next.windSpeedMPS >= Self.windMPS,
           next.windSpeedMPS < SafetyEvaluator.warningWindMPS {
            add("wind", "Wind picking up", "Breezier conditions in the next hour. A wind-resistant layer may help.", "wind")
        }
        return result
    }
}
