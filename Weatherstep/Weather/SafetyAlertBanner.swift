import SwiftUI

/// In-app presentation of one safety alert.
///
/// Shared by the dashboard header and the workout screen so an alert reads
/// identically wherever it appears, and so the severity tint has exactly one
/// definition (see `SafetySeverity.color`).
///
/// Text stays `.primary`/`.secondary` on a lightly tinted background rather than
/// being colored itself: severity color as a *tint* reads clearly in both light
/// and dark mode, while yellow or orange body text would not.
struct SafetyAlertBanner: View {
    let alert: SafetyAlert

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: alert.systemImage)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(alert.severity.color)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(alert.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(alert.message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    // Alerts carry real sentences; let them wrap rather than
                    // truncate.
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(alert.severity.color.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(alert.severity.color.opacity(0.25), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(alert.severity.label): \(alert.title). \(alert.message)")
    }
}

#Preview("Severe") {
    SafetyAlertBanner(alert: SafetyAlert(
        id: "lightning",
        title: "Lightning risk",
        message: "Thunderstorms in your session window. Lightning is the hazard here — postpone if you can, or stay close to shelter.",
        severity: .severe,
        systemImage: "cloud.bolt.rain.fill"
    ))
    .padding()
}
