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
                .foregroundStyle(alert.tint)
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

                if let source = alert.source, !source.isEmpty {
                    Label("Official warning · \(source)", systemImage: "building.columns.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if alert.detailsURL != nil {
                    Text("Official warning")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Forecast-derived guidance")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                if let detailsURL = alert.detailsURL {
                    Link(destination: detailsURL) {
                        Label("View official details", systemImage: "arrow.up.right.square")
                            .font(.caption.weight(.medium))
                    }
                    .accessibilityHint("Opens the official warning details")
                }
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .background(alert.tint.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(alert.tint.opacity(0.25), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(alert.categoryLabel): \(alert.title). \(alert.message)")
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
