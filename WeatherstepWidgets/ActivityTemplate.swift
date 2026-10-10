import SwiftUI
import ActivityKit
import WidgetKit

struct ActivityMetric: Identifiable, Hashable {
    let id: String
    let label: String
    let value: String
    let systemImage: String?
}

/// Map any activity's state into this model. The template has no workout or
/// weather-provider dependencies. Metric order defines visual priority.
struct LiveActivityPresentation {
    let title: String
    let icon: String
    let timerStart: Date?
    let timerEnd: Date?
    let timerLabel: String
    let metrics: [ActivityMetric]
    let detailText: String?
    let detailSymbol: String?
    let alert: SafetyAlert?
    var isStale = false
    var deepLink: URL? = nil
}

/// Edit defaults here for every activity, or pass a customized value from one
/// widget. Bounded metric counts keep Lock Screen content within its height limit.
struct ActivityStyle {
    var accent: Color = .mint
    var padding: CGFloat = 12
    var spacing: CGFloat = 8
    var timerSize: CGFloat = 28
    var metricSize: CGFloat = 18
    var cornerRadius: CGFloat = 10
    var maximumMetrics = 2
    var showsDetail = true
    var alertsReplaceMetrics = false
}

enum LiveActivityTemplate {
    static func makeLockScreenView(presentation p: LiveActivityPresentation,
                                   style: ActivityStyle = ActivityStyle()) -> some View {
        VStack(alignment: .leading, spacing: style.spacing) {
            HStack(spacing: 5) {
                Image(systemName: p.timerEnd == nil ? p.icon : "checkmark.circle.fill")
                    .foregroundStyle(style.accent)
                Text(p.timerEnd == nil ? p.title : "\(p.title) complete")
                    .lineLimit(1)
                Spacer(minLength: 4)
                if p.isStale {
                    Label("Updates paused", systemImage: "clock.badge.exclamationmark")
                } else if style.showsDetail, let detail = p.detailText {
                    Label(detail, systemImage: p.detailSymbol ?? "cloud")
                }
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)

            HStack(alignment: .firstTextBaseline, spacing: style.spacing) {
                timer(p, size: style.timerSize)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !style.alertsReplaceMetrics || p.alert == nil {
                    ForEach(visibleMetrics(p, style)) { metric in
                        metricView(metric, size: style.metricSize)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
            if let alert = p.alert, p.timerEnd == nil {
                ActivityAlertRow(alert: alert, cornerRadius: style.cornerRadius)
            }
        }
        .padding(style.padding)
        .activityBackgroundTint(Color(.secondarySystemBackground))
        .activitySystemActionForegroundColor(.primary)
        .widgetURL(p.deepLink)
    }

    static func makeDynamicIsland(presentation p: LiveActivityPresentation,
                                  style: ActivityStyle = ActivityStyle()) -> DynamicIsland {
        DynamicIsland {
            DynamicIslandExpandedRegion(.leading) {
                timer(p, size: style.metricSize)
            }
            DynamicIslandExpandedRegion(.trailing) {
                if !style.alertsReplaceMetrics || p.alert == nil,
                   let metric = visibleMetrics(p, style).first {
                    metricView(metric, size: style.metricSize)
                }
            }
            DynamicIslandExpandedRegion(.bottom) {
                VStack(alignment: .leading, spacing: style.spacing) {
                    if !style.alertsReplaceMetrics || p.alert == nil {
                        HStack {
                            ForEach(Array(visibleMetrics(p, style).dropFirst())) { metric in
                                Label("\(metric.value) \(metric.label.lowercased())",
                                      systemImage: metric.systemImage ?? p.icon)
                            }
                            Spacer(minLength: 0)
                            if p.isStale { Text("Updates paused") }
                            else if style.showsDetail, let text = p.detailText {
                                Label(text, systemImage: p.detailSymbol ?? p.icon)
                            }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                    if let alert = p.alert {
                        ActivityAlertRow(alert: alert, cornerRadius: style.cornerRadius)
                    }
                }
            }
        } compactLeading: {
            symbol(p, style)
        } compactTrailing: {
            timerText(p)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 62, alignment: .trailing)
                .foregroundStyle(.white)
        } minimal: {
            symbol(p, style)
        }
        .keylineTint(p.alert?.tint ?? style.accent)
        .widgetURL(p.deepLink)
    }

    private static func visibleMetrics(_ p: LiveActivityPresentation, _ style: ActivityStyle) -> [ActivityMetric] {
        Array(p.metrics.prefix(max(0, min(3, style.maximumMetrics))))
    }

    private static func symbol(_ p: LiveActivityPresentation, _ style: ActivityStyle) -> some View {
        Image(systemName: p.alert?.systemImage ?? (p.isStale ? "clock.badge.exclamationmark" : p.icon))
            .foregroundStyle(p.alert?.tint ?? style.accent)
            .accessibilityLabel(p.alert.map { "\($0.categoryLabel): \($0.title)" } ?? p.title)
    }

    private static func timer(_ p: LiveActivityPresentation, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            timerText(p)
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(p.timerLabel).font(.caption2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private static func timerText(_ p: LiveActivityPresentation) -> some View {
        if let start = p.timerStart {
            if let end = p.timerEnd {
                Text(WorkoutElapsedTime.formatted(from: start, to: end))
            } else {
                Text(timerInterval: start...Date.distantFuture, countsDown: false)
            }
        } else {
            Text("—")
        }
    }

    private static func metricView(_ metric: ActivityMetric, size: CGFloat) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(metric.value)
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
            Text(metric.label).font(.caption2).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

private struct ActivityAlertRow: View {
    let alert: SafetyAlert
    let cornerRadius: CGFloat

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: alert.systemImage).foregroundStyle(alert.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.title).font(.caption.weight(.semibold)).lineLimit(1)
                Text(alert.message).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .background(alert.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: cornerRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(alert.categoryLabel): \(alert.title). \(alert.message)")
    }
}
