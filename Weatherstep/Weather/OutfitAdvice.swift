import Foundation

/// One line of plain-conditions clothing advice for the dashboard.
///
/// Explicitly *not* per-garment personalization: ROADMAP.md §4 rejects that
/// because a 3 °C-rated shell and a 12 °C-rated one can't be told apart without
/// an unrealistic data-entry burden. This speaks only about generic layers and
/// only from conditions the app actually knows.
enum OutfitAdvice {
    /// Advice for a single moment's conditions.
    static func advice(for snapshot: WeatherSnapshot) -> String {
        // Active weather first: what's falling decides the answer far more than
        // the thermometer does.
        switch snapshot.condition {
        case .thunderstorm:
            return "Storms about — if you go, take a waterproof shell and keep an exit route in mind."
        case .heavyRain:
            return "Heavy rain — a proper waterproof layer, not just water-resistant."
        case .rain:
            return "Rain is likely — a waterproof layer will keep this comfortable."
        case .drizzle:
            return "Damp rather than wet — a light water-resistant layer is enough."
        case .snow:
            return "Snow — insulated layers, gloves and grippy shoes."
        case .fog:
            return "Damp and foggy — a light layer, and something bright so you're seen."
        case .clear, .mostlyClear, .partlyCloudy, .overcast:
            return temperatureAdvice(for: snapshot)
        }
    }

    private static func temperatureAdvice(for snapshot: WeatherSnapshot) -> String {
        // "Feels like" is the right basis: it already folds in wind chill and
        // humidity, which is what the athlete actually experiences.
        let apparent = snapshot.apparentTemperatureC
        let windNote = snapshot.windSpeedMPS >= SafetyEvaluator.warningWindMPS
            ? " It will feel windy — a wind-resistant outer layer helps."
            : ""

        let base: String
        switch apparent {
        case 28...:
            base = "Warm out — light, breathable layers."
        case 18..<28:
            base = "Mild — a single light layer is plenty."
        case 10..<18:
            base = "Cool — a light mid-layer will keep you comfortable."
        case 0..<10:
            base = "Cold — an insulated layer plus gloves."
        default:
            base = "Freezing — insulated layers, gloves and a hat."
        }
        return base + windNote
    }
}
