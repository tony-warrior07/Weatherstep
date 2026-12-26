import SwiftUI
import CoreLocation

// Dashboard: weather header, hero step count, live session metrics, map snapshot,
// calorie chart. Apple design philosophy — clarity (one hero number), deference
// (content over chrome, semantic styles), depth (single accent, continuous-corner cards).
struct ContentView: View {
    // RootView owns the shared HealthKit manager so the workout coordinator can
    // reconcile live CMPedometer steps against the same HealthKit store.
    @ObservedObject var healthKitManager: HealthKitManager
    // @ObservedObject (not a plain let) so the dashboard re-renders on every
    // published elapsedTime/totalDistance update and the live time actually
    // ticks while a workout runs on the Workout tab. Non-optional: RootView
    // always owns and supplies the shared manager.
    @ObservedObject var workoutManager: WorkoutSessionManager

    // Weather drives the palette and the header card. Owned by RootView so both
    // tabs read one forecast instead of fetching separately.
    @ObservedObject var weatherStore: WeatherStore

    /// Dashboard actions are owned by the tab container so a quick start can
    /// select the Workout tab without making this view know about navigation.
    var onQuickStart: () -> Void = {}
    var onOpenSettings: () -> Void = {}

    #if DEBUG
    // Debug-only manual step value for exercising the UI without HealthKit data.
    @State private var debugStepOverride = 0.0
    // Presents the debug step override sheet from the hamburger menu.
    @State private var showsDebugStepSheet = false
    // Debug overrides for the workout session's elapsed time, distance, and steps.
    @State private var debugElapsedTime = 0.0
    @State private var debugDistance = 0.0
    @State private var debugSessionSteps = 0.0
    // Presents the debug workout override sheet from the hamburger menu.
    @State private var showsDebugWorkoutSheet = false
    // Which condition the "Sample data" weather source should simulate.
    @State private var debugMockCondition = WeatherPreferences.storedMockCondition()
    #endif

    var body: some View {
        NavigationStack {
            // The ScrollView is load-bearing: a bare stack taller than the screen
            // has no scrolling, clips its last section, and overflows its bounds
            // so the first card slides up under the navigation bar and its
            // hamburger menu.
            ScrollView {
                LazyVStack(spacing: 14) {
                    WeatherHeaderCard(store: weatherStore)
                    if !healthKitManager.healthAccessEnabled {
                        healthAccessPrompt
                    }
                    heroStepCount
                    dailyActivityMetrics
                    if workoutManager.isTracking || workoutManager.lastCompletedSession != nil {
                        sessionMetricsRow
                    }
                    if !workoutManager.isTracking {
                        quickStartButton
                    }
                    WeatherTimelineView(store: weatherStore)
                    MapSnapshotCard(coordinate: workoutManager.lastLocation?.coordinate)
                        .frame(height: 180)
                        .themedCard(padding: 0)
                    ActivityCaloriesChartView(
                        buckets: healthKitManager.hourlyCalories,
                        statusMessage: healthKitManager.healthAccessEnabled
                            ? healthKitManager.dailyActivityMessage
                            : "Connect Apple Health in Settings to see activity calories"
                    )
                }
                .padding(.horizontal)
                // Breathing room under the navigation bar, whose inline title and
                // floating hamburger sit above the scroll content.
                .padding(.top, 8)
                // Keeps the last card clear of the tab bar's own inset.
                .padding(.bottom, 12)
            }
            // Applied *inside* the stack: a background on the NavigationStack
            // itself is painted behind the navigation container, which hid it
            // (the workout tab attaches the same modifier to plain content,
            // which is why the theme showed up there and not here).
            .appBackground()
            .navigationTitle("Dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                #if DEBUG
                ToolbarItem(placement: .topBarTrailing) {
                    debugMenu
                }
                #endif
            }
        }
        .task {
            healthKitManager.refreshIfEnabled()
        }
    }

    // MARK: - Dashboard sections

    // Hero metric: today's step count in large rounded type. The single
    // dominant element the rest of the screen supports.
    private var heroStepCount: some View {
        VStack(spacing: 4) {
            Text(healthKitManager.healthAccessEnabled ? "\(Int(healthKitManager.todaySteps))" : "—")
                .font(Theme.hero(56))
                .contentTransition(.numericText())
                .foregroundStyle(.primary)
            Text("steps today")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    /// Supporting daily totals sit below the step hero. A missing HealthKit
    /// value is shown as an em dash rather than as an invented zero.
    private var dailyActivityMetrics: some View {
        HStack(spacing: 24) {
            metric(
                value: healthKitManager.todayDistanceMeters.map {
                    String(format: "%.1f km", $0 / 1000)
                } ?? "—",
                label: "Distance today"
            )
            metric(
                value: healthKitManager.todayActiveCalories.map {
                    String(format: "%.0f kcal", $0)
                } ?? "—",
                label: "Active calories"
            )
        }
        .frame(maxWidth: .infinity)
    }

    // Live distance and elapsed time from the shared workout manager, styled as
    // supporting metrics under the hero number.
    private var sessionMetricsRow: some View {
        HStack(spacing: 24) {
            metric(value: String(format: "%.1f", workoutManager.totalDistance / 1000) + " km",
                   label: "Distance")
            metric(value: formatElapsed(workoutManager.elapsedTime),
                   label: "Time")
            metric(value: workoutManager.displayedSessionSteps.map { String($0) } ?? "—",
                   label: "Session steps")
        }
        .frame(maxWidth: .infinity)
    }

    private func metric(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Theme.hero(24, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.primary)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var healthAccessPrompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Connect Apple Health", systemImage: "heart.text.square")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Text("Allow Weatherstep to show your daily steps, distance, and active calories on this device.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Settings") {
                onOpenSettings()
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themedCard()
    }

    private var quickStartButton: some View {
        Button {
            onQuickStart()
        } label: {
            Label("Start Workout", systemImage: "figure.run")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
        .accessibilityHint("Opens the workout screen and starts an open running workout")
    }

    // Formats seconds as hh:mm:ss when an hour or more has elapsed, otherwise
    // mm:ss with zero-padded fields; shared style with the workout screen.
    private func formatElapsed(_ time: TimeInterval) -> String {
        let totalSeconds = Int(time)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return "\(hours):\(String(format: "%02d", minutes)):\(String(format: "%02d", seconds))"
        } else {
            return "\(minutes):\(String(format: "%02d", seconds))"
        }
    }
}

// MARK: - Debug menu (debug builds only)

#if DEBUG
extension ContentView {
    // Compact hamburger menu in the top-right corner; menu items open small
    // sheets because Menu items cannot contain text fields.
    //
    // The whole debug surface is wrapped in `#if DEBUG`: it reads state that only
    // exists in debug builds, so leaving it unconditional breaks the Release
    // build (which is exactly the build TestFlight ships).
    var debugMenu: some View {
        Menu {
            Button {
                showsDebugStepSheet = true
            } label: {
                Label("Debug steps…", systemImage: "shoe.2.fill")
            }
            Button {
                showsDebugWorkoutSheet = true
            } label: {
                Label("Debug workout…", systemImage: "timer")
            }
            Section("Weather") {
                Picker("Source", selection: $weatherStore.sourcePreference) {
                    ForEach(WeatherSourcePreference.allCases, id: \.self) { preference in
                        Text(preference.displayName).tag(preference)
                    }
                }
                Picker("Sample condition", selection: mockConditionBinding) {
                    ForEach(WeatherCondition.allCases, id: \.self) { condition in
                        Text(condition.displayName).tag(condition)
                    }
                }
                Text(weatherSourceSummary)
            }
        } label: {
            Image(systemName: "line.3.horizontal")
        }
        .sheet(isPresented: $showsDebugStepSheet) {
            debugStepSheet
        }
        .sheet(isPresented: $showsDebugWorkoutSheet) {
            debugWorkoutSheet
        }
    }

    // Writes the sample condition and immediately refetches, so switching to
    // "Thunderstorms" shows the themed palette and the safety alert at once.
    private var mockConditionBinding: Binding<WeatherCondition> {
        Binding(
            get: { debugMockCondition },
            set: { newValue in
                debugMockCondition = newValue
                WeatherPreferences.storeMockCondition(newValue)
                Task { await weatherStore.refresh(force: true) }
            }
        )
    }

    // Plain-language state line: which source actually answered, or why none
    // could. This is the only place the WeatherKit fallback is visible.
    private var weatherSourceSummary: String {
        if let source = weatherStore.activeSource {
            return "Active source: \(source.displayName)"
        }
        if case .unavailable(let reason) = weatherStore.status {
            return "Unavailable — \(reason)"
        }
        return "No forecast yet"
    }

    // Sheet with the manual step-count input: a visible label above the field
    // plus a short explanatory caption; Apply writes and dismisses.
    private var debugStepSheet: some View {
        VStack(spacing: 16) {
            Text("Debug step override")
                .font(.headline)
            Text("Enter a manual step count to override today's HealthKit total.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                Text("Steps")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField("Debug steps", value: $debugStepOverride, format: .number)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.numberPad)
            }
            Button("Apply debug steps") {
                healthKitManager.overrideTodayStepsForDebug(debugStepOverride)
                showsDebugStepSheet = false
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
        }
        .presentationDetents([.medium])
        .padding()
    }

    // Sheet with the time/distance overrides: labeled fields side by side;
    // Apply writes both through the shared manager and dismisses.
    private var debugWorkoutSheet: some View {
        VStack(spacing: 16) {
            Text("Debug workout override")
                .font(.headline)
            Text("Manually set the live session's elapsed time, distance, and steps.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Time (s)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Time (s)", value: $debugElapsedTime, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Distance (m)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Distance (m)", value: $debugDistance, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Steps")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Steps", value: $debugSessionSteps, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                }
            }
            Button("Apply debug workout") {
                workoutManager.overrideWorkoutDataForDebug(elapsedTime: debugElapsedTime, totalDistance: debugDistance)
                workoutManager.overrideSessionStepsForDebug(Int(debugSessionSteps.rounded()))
                showsDebugWorkoutSheet = false
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
        }
        .presentationDetents([.medium])
        .padding()
    }
}
#endif

#Preview {
    RootView()
}
