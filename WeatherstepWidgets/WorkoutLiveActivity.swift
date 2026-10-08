import ActivityKit
import WidgetKit
import SwiftUI

// Lock Screen and Dynamic Island presentation for the Open Workout session.
//
// Two deliberate choices worth keeping:
//
// 1. Elapsed time is drawn with `Text(timerInterval:)`, not a pushed value. The
//    clock keeps ticking while the app is suspended or terminated, and the app
//    never spends Live Activity update budget on seconds.
// 2. Alerts take over the presentation when one is active. A safety condition is
//    the only thing here worth interrupting a glance for.
//
// Colors come from `SafetySeverity.color` (semantic system colors), not the
// app's weather palette: a widget extension is a separate process and can't read
// the app's Theme, and semantic colors are the right call in a widget anyway.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ExpandedMetric(
                        value: elapsedText(for: context),
                        label: "Time",
                        alignment: .leading
                    )
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ExpandedMetric(
                        value: distanceText(for: context),
                        label: "Distance",
                        alignment: .trailing
                    )
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let alert = context.state.alert {
                        AlertRow(alert: alert)
                    } else if let symbol = context.state.conditionSymbol {
                        HStack(spacing: 6) {
                            Image(systemName: symbol)
                            Text(conditionsText(for: context))
                            Spacer(minLength: 0)
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: leadingSymbol(for: context))
                    .foregroundStyle(context.state.alert?.severity.color ?? .primary)
            } compactTrailing: {
                Text(timerInterval: timerRange(for: context), countsDown: false)
                    .monospacedDigit()
                    .frame(maxWidth: 54)
            } minimal: {
                Image(systemName: leadingSymbol(for: context))
                    .foregroundStyle(context.state.alert?.severity.color ?? .primary)
            }
            .keylineTint(context.state.alert?.severity.color)
        }
    }

    // MARK: - Shared formatting

    private func leadingSymbol(for context: ActivityViewContext<WorkoutActivityAttributes>) -> String {
        // The alert symbol outranks weather: if something is dangerous, that is
        // what the glanceable sliver should show.
        context.state.alert?.systemImage ?? context.state.conditionSymbol ?? "figure.run"
    }

    private func timerRange(for context: ActivityViewContext<WorkoutActivityAttributes>) -> ClosedRange<Date> {
        context.state.sessionStart...Date.distantFuture
    }

    private func elapsedText(for context: ActivityViewContext<WorkoutActivityAttributes>) -> String {
        // Expanded regions are static text; the ticking version is only used in
        // the compact slot, which is where a glance actually needs it.
        let elapsed = max(0, Date().timeIntervalSince(context.state.sessionStart))
        let total = Int(elapsed)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        return hours > 0
            ? "\(hours):\(String(format: "%02d", minutes))"
            : "\(minutes) min"
    }

    private func distanceText(for context: ActivityViewContext<WorkoutActivityAttributes>) -> String {
        String(format: "%.1f km", context.state.distanceMeters / 1000)
    }

    private func conditionsText(for context: ActivityViewContext<WorkoutActivityAttributes>) -> String {
        guard let temperature = context.state.temperatureC else { return "Open Workout" }
        return String(format: "%.0f°", temperature)
    }
}

// MARK: - Lock Screen

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(context.attributes.sessionKindLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let symbol = context.state.conditionSymbol {
                    Image(systemName: symbol)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(timerInterval: context.state.sessionStart...Date.distantFuture, countsDown: false)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(String(format: "%.1f km", context.state.distanceMeters / 1000))
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            }

            if let alert = context.state.alert {
                AlertRow(alert: alert)
            }
        }
        .padding(16)
        .activityBackgroundTint(nil)
    }
}

// MARK: - Pieces

private struct AlertRow: View {
    let alert: SafetyAlert

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: alert.systemImage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(alert.severity.color)

            VStack(alignment: .leading, spacing: 1) {
                Text(alert.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(alert.message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 0)
        }
        .padding(10)
        .background(
            alert.severity.color.opacity(0.15),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(alert.severity.label): \(alert.title). \(alert.message)")
    }
}

private struct ExpandedMetric: View {
    let value: String
    let label: String
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            Text(value)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Previews

#Preview("Lock Screen — alert", as: .content, using: WorkoutActivityAttributes.openWorkout) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState(
        sessionStart: Date().addingTimeInterval(-1500),
        distanceMeters: 3240,
        conditionSymbol: "cloud.bolt.rain.fill",
        temperatureC: 21,
        alert: SafetyAlert(
            id: "lightning",
            title: "Lightning risk",
            message: "Thunderstorms in your session window. Lightning is the hazard here — postpone if you can, or stay close to shelter.",
            severity: .severe,
            systemImage: "cloud.bolt.rain.fill"
        ),
        updatedAt: Date()
    )
}

#Preview("Dynamic Island — calm", as: .dynamicIsland(.expanded), using: WorkoutActivityAttributes.openWorkout) {
    WorkoutLiveActivity()
} contentStates: {
    WorkoutActivityAttributes.ContentState(
        sessionStart: Date().addingTimeInterval(-600),
        distanceMeters: 1820,
        conditionSymbol: "cloud.sun.fill",
        temperatureC: 17,
        alert: nil,
        updatedAt: Date()
    )
}
