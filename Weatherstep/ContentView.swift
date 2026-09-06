import SwiftUI

struct ContentView: View {
    @StateObject private var healthKitManager = HealthKitManager()
    #if DEBUG
    // Stores the debug-only manual step value so developers can exercise the UI without changing real HealthKit data.
    @State private var debugStepOverride = 0.0
    // Keeps the manual override hidden until needed, avoiding debug controls in the normal development UI.
    @State private var showsDebugStepOverride = false
    #endif

    @Environment(\.colorScheme) private var colorScheme

    // App-wide background: fixed light theme gray (#D7D9D7), fixed dark theme gray (#4C5454).
    private var appBackgroundColor: Color {
        if colorScheme == .dark {
            return Color(red: 54 / 255, green: 54 / 255, blue: 55 / 255) // #4C5454
        } else {
            return Color(red: 215 / 255, green: 217 / 255, blue: 215 / 255) // #D7D9D7
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.walk")
                .imageScale(.large)
                // Uses the adaptive primary foreground color so the icon follows light and dark mode automatically.
                .foregroundStyle(.primary)
            Text("\(Int(healthKitManager.todaySteps)) steps today")
                .font(.title)
                // Adds breathing room before the calories chart without changing the debug controls' internal spacing.
                .padding(.bottom, 12)

            // Calories-burned bar chart with an adaptive background that sits a shade off the app background.
            ActivityCaloriesChartView()

            #if DEBUG
            // Adds a debug-only override surface that is compiled out of release builds entirely.
            Button(showsDebugStepOverride ? "Hide debug step override" : "Show debug step override") {
                showsDebugStepOverride.toggle()
            }
            .font(.caption)

            if showsDebugStepOverride {
                // Provides a manual step-count input for simulator/device checks that cannot rely on live walking data.
                TextField("Debug steps", value: $debugStepOverride, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
                    .frame(maxWidth: 180)
                Button("Apply debug steps") {
                    healthKitManager.overrideTodayStepsForDebug(debugStepOverride)
                }
                .font(.caption)
            }
            #endif
        }
        // Expands the content to fill the window and paints the app-wide background across the whole screen.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(appBackgroundColor)
        .ignoresSafeArea()
        .onAppear {
            healthKitManager.requestAuthorization()
        }
    }
}

#Preview {
    ContentView()
}
