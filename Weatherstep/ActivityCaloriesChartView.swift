import SwiftUI
import Charts

/// Represents an hourly calorie bucket for the Swift Charts calorie visualization.
struct HourlyCalorieBucket: Identifiable, Equatable {
    /// Uses the start hour as a stable identity.
    var id: Int { startHour }
    /// Stores the one-hour bucket's 24-hour start value (0..<24).
    let startHour: Int
    /// Stores the calories burned during this hour.
    let caloriesBurned: Double
}

struct ActivityCaloriesChartView: View {
    /// Holds the 24-hour randomized mock calorie data.
    /// We use @State to generate this data once on view initialization,
    /// preventing the bars from shifting randomly when the view redraws.
    @State private var mockData: [HourlyCalorieBucket] = []

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Header: Bold Title and Muted Active Period Subtitle
            VStack(alignment: .leading, spacing: 4) {
                Text("Activity calories")
                    .font(.title2.bold())
                    .foregroundStyle(.primary)

                Text("Most active period: \(mostActivePeriod)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary, Color(.darkGray))
            }

            // Chart Area — sits below the header with generous vertical whitespace.
            Chart {
                ForEach(mockData) { bucket in
                    BarMark(
                        // Center the bar in the middle of the 1-hour bin (e.g., 7.5 for hour 7)
                        // to prevent overlap with tick boundaries and match the reference image style.
                        x: .value("Time", Double(bucket.startHour) + 0.5),
                        y: .value("Calories", bucket.caloriesBurned),
                        width: .fixed(8) // Clean, thin bars matching reference proportions
                    )
                    // Custom vibrant purple color matching reference image
                    .foregroundStyle(Color(red: 209 / 255, green: 131 / 255, blue: 201 / 255))
                    // Corner radius of 4 on a width of 8 creates a perfect capsule (rounded top & bottom)
                    .cornerRadius(4)
                }
            }
            // Baseline and custom X-axis labels at 0, 6, 12, 18, and (h) at the far right
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18, 24]) { value in
                    // AxisGridLine draws the thin baseline across the bottom
                    AxisGridLine()
                        .foregroundStyle(.secondary.opacity(1.0))

                    // Small ticks below the baseline matching the reference
                    AxisTick(stroke: StrokeStyle(lineWidth: 1))
                        .foregroundStyle(.secondary.opacity(0.3))

                    if let hour = value.as(Int.self) {
                        AxisValueLabel {
                            if hour == 24 {
                                Text("(h)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary, Color(.darkGray))
                            } else {
                                Text("\(hour)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary, Color(.darkGray))
                            }
                        }
                    }
                }
            }
            // Hide the Y-axis entirely per reference image
            .chartYAxis(.hidden)
            // Fix the x domain from 0 to 24 so the baseline covers the full 24-hour range
            .chartXScale(domain: 0...24)
            // Add vertical headroom for the bars
            .chartYScale(domain: 0...yAxisLimit)
            .frame(height: 120) // Proportional height for a compact card look
        }
        .padding(28) // Comfortable padding inside the card
        .background {
            if colorScheme == .dark {
                Color(red: 65 / 255, green: 65 / 255, blue: 65 / 255)
            } else {
                Color(red: 205 / 255, green: 207 / 255, blue: 205 / 255)
            }
        }
        // Smoothly rounded corners with a continuous shape style (~30pt radius).
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .frame(maxWidth: 360) // Keep the card from stretching excessively
        .onAppear {
            if mockData.isEmpty {
                mockData = generateMockCalorieData()
            }
        }
    }

    /// Computes the Y-axis limit with padding so the tallest bar doesn't touch the top boundary.
    private var yAxisLimit: Double {
        let maxCalories = mockData.map(\.caloriesBurned).max() ?? 100
        return max(100.0, maxCalories * 1.15)
    }

    /// Computes the 1-hour time frame with the highest calorie burn.
    private var mostActivePeriod: String {
        guard let maxBucket = mockData.max(by: { $0.caloriesBurned < $1.caloriesBurned }),
              maxBucket.caloriesBurned > 0 else {
            return "None"
        }
        let startHour = maxBucket.startHour
        let endHour = startHour + 1
        return String(format: "%02d:00 - %02d:00", startHour, endHour)
    }

    /// Generates realistic calorie distribution with mock walking spikes.
    private func generateMockCalorieData() -> [HourlyCalorieBucket] {
        return (0..<24).map { hour in
            let baseCalories: Double
            let variation: Double

            switch hour {
            case 0..<6: // Sleeping: very low
                baseCalories = 0.0
                variation = Double.random(in: 0...4)
            case 6..<9: // Morning wake/commute: high activity potential
                baseCalories = 30.0
                variation = Double.random(in: 10...50)
            case 9..<12: // Late morning: includes the peak active hour
                baseCalories = 45.0
                variation = Double.random(in: 20...75)
            case 12..<15: // Midday/Lunch: moderate activity
                baseCalories = 25.0
                variation = Double.random(in: 10...40)
            case 15..<18: // Afternoon work: low to moderate activity
                baseCalories = 15.0
                variation = Double.random(in: 5...25)
            case 18..<21: // Evening walk/home: moderate activity
                baseCalories = 20.0
                variation = Double.random(in: 10...35)
            default: // 21..<24 // Wind down: very low
                baseCalories = 0.0
                variation = Double.random(in: 0...6)
            }

            // Randomly set some inactive hours to zero to simulate non-continuous activity
            let isActive: Bool
            if hour >= 6 && hour <= 21 {
                isActive = Double.random(in: 0...1) > 0.15
            } else {
                isActive = Double.random(in: 0...1) > 0.8
            }

            let finalCalories = isActive ? (baseCalories + variation) : 0.0
            return HourlyCalorieBucket(startHour: hour, caloriesBurned: round(finalCalories))
        }
    }
}

#Preview {
    ActivityCaloriesChartView()
        .preferredColorScheme(.dark)
}
