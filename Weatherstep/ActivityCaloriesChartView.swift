import SwiftUI
import Charts

/// Represents an hourly calorie bucket for the Swift Charts calorie visualization.
struct HourlyCalorieBucket: Identifiable, Equatable {
    /// Uses the start hour as a stable identity.
    var id: Int { startHour }
    /// Stores the local one-hour bucket's 24-hour start value (0..<24).
    let startHour: Int
    /// Stores the real active calories burned during this hour.
    let caloriesBurned: Double
}

struct ActivityCaloriesChartView: View {
    /// The chart is intentionally input-only. The parent supplies HealthKit's
    /// local-day buckets and optional status text.
    private let buckets: [HourlyCalorieBucket]
    private let statusMessage: String?

    init(buckets: [HourlyCalorieBucket] = [], statusMessage: String? = nil) {
        self.buckets = buckets
        self.statusMessage = statusMessage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Activity calories")
                    .font(.title2.bold())
                    .foregroundStyle(.primary)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if validBuckets.isEmpty {
                    Text("No active energy data available")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Most active period: \(mostActivePeriod)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if !validBuckets.isEmpty {
                Chart {
                    ForEach(validBuckets) { bucket in
                        BarMark(
                            // Center the bar in the middle of the one-hour bin.
                            x: .value("Time", Double(bucket.startHour) + 0.5),
                            y: .value("Calories", bucket.caloriesBurned),
                            width: .fixed(8)
                        )
                        .foregroundStyle(Theme.accent)
                        .cornerRadius(4)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: [0, 6, 12, 18, 24]) { value in
                        AxisGridLine()
                            .foregroundStyle(.secondary.opacity(1.0))

                        AxisTick(stroke: StrokeStyle(lineWidth: 1))
                            .foregroundStyle(.secondary.opacity(0.3))

                        if let hour = value.as(Int.self) {
                            AxisValueLabel {
                                if hour == 24 {
                                    Text("(h)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("\(hour)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                .chartYAxis(.hidden)
                .chartXScale(domain: 0...24)
                .chartYScale(domain: 0...yAxisLimit)
                .frame(height: 104)
            }
        }
        .themedChartCard()
    }

    /// Filters malformed input so a bad HealthKit value cannot become a bar.
    private var validBuckets: [HourlyCalorieBucket] {
        buckets
            .filter {
                (0..<24).contains($0.startHour) &&
                $0.caloriesBurned.isFinite &&
                $0.caloriesBurned >= 0
            }
    }

    /// Computes the Y-axis limit with padding so the tallest bar does not touch the top boundary.
    private var yAxisLimit: Double {
        let maxCalories = validBuckets.map(\.caloriesBurned).max() ?? 100
        return max(100.0, maxCalories * 1.15)
    }

    /// Computes the one-hour time frame with the highest calorie burn.
    private var mostActivePeriod: String {
        guard let maxBucket = validBuckets.max(by: { $0.caloriesBurned < $1.caloriesBurned }),
              maxBucket.caloriesBurned > 0 else {
            return "None"
        }
        let startHour = maxBucket.startHour
        let endHour = startHour + 1
        return String(format: "%02d:00 - %02d:00", startHour, endHour)
    }
}

#Preview {
    ActivityCaloriesChartView()
        .preferredColorScheme(.dark)
}
