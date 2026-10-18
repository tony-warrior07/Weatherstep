import Foundation

/// Turns a session's forecast into always-on safety alerts.
///
/// Safety alerts are deliberately *not* user-togglable (ROADMAP.md §4) — only
/// the comfort-forecasting timeline is opt-in. These are the conditions where
/// not knowing is the dangerous option.
///
/// Every rule reads a forecast window rather than a single moment, because the
/// whole product bet is duration-awareness: a thunderstorm two hours out still
/// matters to a session that runs that long.
///
/// The thresholds below are first-pass, deliberately conservative values chosen
/// to be defensible rather than tuned. They are the kind of thing that should be
/// revisited with the Phase 2 user interviews (ROADMAP.md §6) — hence the named
/// constants rather than magic numbers inline.
struct SafetyEvaluator {

    // MARK: Thresholds

    /// ~61 km/h sustained (Beaufort 8, near gale): loose objects move, branches
    /// break, and exposed routes get genuinely hazardous.
    static let severeWindMPS: Double = 17
    /// ~40 km/h sustained (Beaufort 6, strong breeze): uncomfortable and worth
    /// knowing about before setting out, not on its own dangerous.
    static let warningWindMPS: Double = 11
    /// Heat exhaustion risk becomes a real concern for sustained exertion here.
    static let severeHeatC: Double = 35
    static let warningHeatC: Double = 30
    /// Cold-stress / hypothermia risk for a sweaty, exposed athlete.
    static let severeColdC: Double = -10

    // MARK: Evaluation

    /// All alerts for a window, most urgent first.
    ///
    /// Sorted by severity, official-first, and then by id so the output is
    /// stable: without the tiebreak, two equally severe alerts could swap
    /// places between refreshes and make the Live Activity re-render for no
    /// reason.
    /// - Parameter now: Evaluation time for expiration. It is injectable for
    ///   deterministic tests and must not be sourced from alert metadata.
    func alerts(for forecast: SessionForecast, now: Date = Date()) -> [SafetyAlert] {
        let moments = forecast.everyMoment
        var alerts: [SafetyAlert] = []
        let evaluationDate = now

        // Availability is metadata, not a safety conclusion. Keep any warning
        // data supplied with the forecast even if the provider marked the query
        // unavailable, and only remove warnings that have definitely expired.
        let activeOfficialAlerts = forecast.officialAlerts
            .filter { warning in
                guard let expirationDate = warning.expirationDate else { return true }
                return evaluationDate < expirationDate
            }
            .sorted { lhs, rhs in
                if lhs.severity != rhs.severity { return lhs.severity > rhs.severity }
                if lhs.id != rhs.id { return lhs.id < rhs.id }
                if lhs.summary != rhs.summary { return lhs.summary < rhs.summary }
                if lhs.source != rhs.source { return lhs.source < rhs.source }
                let lhsExpiration = lhs.expirationDate?.timeIntervalSince1970 ?? .greatestFiniteMagnitude
                let rhsExpiration = rhs.expirationDate?.timeIntervalSince1970 ?? .greatestFiniteMagnitude
                if lhsExpiration != rhsExpiration { return lhsExpiration < rhsExpiration }
                let lhsMetadata = lhs.metadataDate?.timeIntervalSince1970 ?? .greatestFiniteMagnitude
                let rhsMetadata = rhs.metadataDate?.timeIntervalSince1970 ?? .greatestFiniteMagnitude
                return lhsMetadata < rhsMetadata
            }

        // A provider can repeat the same official warning while refreshing.
        // Stable IDs make deduplication deterministic without interpreting the
        // warning's human-language summary.
        var seenOfficialIDs = Set<String>()
        for official in activeOfficialAlerts where seenOfficialIDs.insert(official.id).inserted {
            let sourceDescription = official.source.isEmpty ? "an official source" : official.source
            alerts.append(SafetyAlert(
                id: official.id,
                title: official.summary.isEmpty ? "Official weather warning" : official.summary,
                message: "Official warning from \(sourceDescription). Review the linked details before your session.",
                severity: official.severity,
                systemImage: "exclamationmark.triangle.fill",
                source: official.source,
                detailsURL: official.detailsURL
            ))
        }

        guard !moments.isEmpty else { return alerts }

        if moments.contains(where: { $0.condition == .thunderstorm }) {
            alerts.append(SafetyAlert(
                id: "lightning",
                title: "Lightning risk",
                message: "Thunderstorms in your session window. Lightning is the hazard here — postpone if you can, or stay close to shelter.",
                severity: .severe,
                systemImage: "cloud.bolt.rain.fill"
            ))
        }

        let peakWind = moments.map(\.windSpeedMPS).max() ?? 0
        if peakWind >= Self.severeWindMPS {
            alerts.append(SafetyAlert(
                id: "wind",
                title: "Severe wind",
                message: String(format: "Winds up to %.0f km/h during your session. Expect exposed sections to be rough.", peakWind * 3.6),
                severity: .severe,
                systemImage: "wind"
            ))
        } else if peakWind >= Self.warningWindMPS {
            alerts.append(SafetyAlert(
                id: "wind",
                title: "Strong wind",
                message: String(format: "Winds up to %.0f km/h during your session — a windproof layer will help.", peakWind * 3.6),
                severity: .warning,
                systemImage: "wind"
            ))
        }

        let peakApparent = moments.map(\.apparentTemperatureC).max() ?? 0
        let lowestApparent = moments.map(\.apparentTemperatureC).min() ?? 0
        if peakApparent >= Self.severeHeatC {
            alerts.append(SafetyAlert(
                id: "heat",
                title: "Extreme heat",
                message: String(format: "Feels like %.0f °C at the warmest point. Carry water and consider an earlier or shorter session.", peakApparent),
                severity: .severe,
                systemImage: "thermometer.sun.fill"
            ))
        } else if peakApparent >= Self.warningHeatC {
            alerts.append(SafetyAlert(
                id: "heat",
                title: "Hot conditions",
                message: String(format: "Feels like %.0f °C at the warmest point. Plan for water and shade.", peakApparent),
                severity: .warning,
                systemImage: "thermometer.sun.fill"
            ))
        }
        if lowestApparent <= Self.severeColdC {
            alerts.append(SafetyAlert(
                id: "cold",
                title: "Extreme cold",
                message: String(format: "Feels like %.0f °C at the coldest point. Cold may increase frostbite risk on exposed skin.", lowestApparent),
                severity: .severe,
                systemImage: "thermometer.snowflake"
            ))
        }

        // Probability says nothing about rainfall amount or local flooding.
        // Only an explicit heavy-rain condition justifies this surface warning;
        // this is not a flood or flash-flood claim.
        if moments.contains(where: { $0.condition == .heavyRain }) {
            alerts.append(SafetyAlert(
                id: "heavyRain",
                title: "Heavy rain",
                message: "Heavy rain is forecast. Watch for standing water, slippery paths and poor visibility.",
                severity: .warning,
                systemImage: "drop.fill"
            ))
        }

        if moments.contains(where: { $0.condition == .fog }) {
            alerts.append(SafetyAlert(
                id: "fog",
                title: "Reduced visibility",
                message: "Fog in your window. Wear something bright and take low-visibility sections slowly.",
                severity: .advisory,
                systemImage: "cloud.fog.fill"
            ))
        }

        return alerts.sorted { lhs, rhs in
            if lhs.severity != rhs.severity { return lhs.severity > rhs.severity }
            let lhsIsOfficial = lhs.source != nil || lhs.detailsURL != nil
            let rhsIsOfficial = rhs.source != nil || rhs.detailsURL != nil
            if lhsIsOfficial != rhsIsOfficial { return lhsIsOfficial }
            return lhs.id < rhs.id
        }
    }

}
