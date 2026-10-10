import Foundation

nonisolated enum WeatherAlertCategory: String, Codable, Sendable {
    case safety, comfort
}

// This file lives in WeatherstepActivity/, which is compiled into BOTH the app
// target and the WeatherstepWidgets extension target. That is deliberate: a
// Live Activity's content state is decoded by the widget process, so the alert
// type must be one type with one encoding — not two structurally similar copies
// that can silently drift apart.
//
// Keep this file dependency-free (Foundation only) so the widget extension pays
// no cost for the app's SwiftUI/UIKit theming code.

/// How urgent a weather condition is for an active session.
///
/// Ordered deliberately: `advisory` < `warning` < `severe`, so callers can sort
/// or compare with `<`/`>` instead of ranking magic numbers.
///
/// `nonisolated` on every type in this file is required, not cosmetic: the app
/// is built with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, but ActivityKit
/// encodes these values and decodes them in a *different process*, so they must
/// not be main-actor isolated.
nonisolated enum SafetySeverity: String, Codable, CaseIterable, Comparable, Sendable {
    /// Worth knowing about, not worth changing plans over.
    case advisory
    /// Conditions that will make a session unpleasant or risky for some users.
    case warning
    /// Conditions that are genuinely dangerous to be outside in.
    case severe

    /// Ascending urgency, so `sorted()` puts the most serious alert first when
    /// the array is reversed. Declared explicitly rather than relying on the
    /// enum's implicit ordering so reordering the cases can't change behavior.
    private var rank: Int {
        switch self {
        case .advisory: return 0
        case .warning: return 1
        case .severe: return 2
        }
    }

    static func < (lhs: SafetySeverity, rhs: SafetySeverity) -> Bool {
        lhs.rank < rhs.rank
    }

    /// Short human-readable label, used in banners and the Live Activity.
    var label: String {
        switch self {
        case .advisory: return "Advisory"
        case .warning: return "Warning"
        case .severe: return "Severe"
        }
    }
}

/// A single always-on safety condition detected in a session's weather window.
///
/// Safety alerts are intentionally not user-togglable (ROADMAP.md §4): only the
/// comfort-forecasting timeline is opt-in. Produced by `SafetyEvaluator` in the
/// app target and carried into the Live Activity inside
/// `WorkoutActivityAttributes.ContentState`.
nonisolated struct SafetyAlert: Identifiable, Codable, Hashable, Sendable {
    /// Stable identity for a *kind* of alert (not per-forecast), so the same
    /// condition re-detected on a later refresh compares equal and the Live
    /// Activity does not re-render identical banners.
    let id: String
    /// Short headline, e.g. "Thunderstorms in your window".
    let title: String
    /// One sentence of plain-language guidance. Deliberately not a substitute
    /// for official warnings — see the disclaimer in PRIVACY.md §7.
    let message: String
    /// Urgency, which also drives the color used for the banner.
    let severity: SafetySeverity
    /// SF Symbol name for the banner.
    let systemImage: String
    /// Optional for decoding activities created by an older app version.
    let category: WeatherAlertCategory?
    let effectiveAt: Date?

    var isComfort: Bool { category == .comfort }
    var categoryLabel: String { isComfort ? "Comfort" : severity.label }

    /// Changed guidance, severity, or forecast occurrence is a new event.
    var notificationVersion: String {
        "\(category?.rawValue ?? "safety").\(id).\(severity.rawValue).\(title).\(message).\(effectiveAt?.timeIntervalSince1970 ?? 0)"
    }

    init(id: String, title: String, message: String, severity: SafetySeverity, systemImage: String,
         category: WeatherAlertCategory = .safety, effectiveAt: Date? = nil) {
        self.id = id
        self.title = title
        self.message = message
        self.severity = severity
        self.systemImage = systemImage
        self.category = category
        self.effectiveAt = effectiveAt
    }
}
