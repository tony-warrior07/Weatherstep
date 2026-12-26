import SwiftUI
import UIKit
import CoreLocation

struct RootView: View {
    @StateObject private var coordinator = WorkoutCoordinator()

    var body: some View {
        WeatherstepTabs(coordinator: coordinator, weatherStore: coordinator.weather)
    }
}

private struct WeatherstepTabs: View {
    let coordinator: WorkoutCoordinator
    @ObservedObject var weatherStore: WeatherStore
    @State private var selectedTab = 0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Dashboard", systemImage: "gauge.medium", value: 0) {
                ContentView(healthKitManager: coordinator.health, workoutManager: coordinator.workout,
                            weatherStore: weatherStore,
                            onQuickStart: {
                                selectedTab = 1
                                coordinator.workout.startSession()
                            },
                            onOpenSettings: { selectedTab = 2 })
            }
            Tab("Workout", systemImage: "figure.run", value: 1) {
                WorkoutSessionView(manager: coordinator.workout, weatherStore: weatherStore)
                    .safeAreaInset(edge: .bottom) {
                        WorkoutServiceStatus(manager: coordinator.workout, exporter: coordinator.exporter,
                                             notifications: coordinator.notifications, activity: coordinator.activity)
                    }
            }
            Tab("Settings", systemImage: "gearshape", value: 2) {
                SettingsView(healthKitManager: coordinator.health, weatherStore: weatherStore,
                             workoutManager: coordinator.workout, notifications: coordinator.notifications)
            }
        }
        .environment(\.weatherPalette, Theme.palette(for: weatherStore.forecast))
        .task { await weatherStore.refresh() }
        .onChange(of: weatherStore.sourcePreference) { _, _ in
            Task { await weatherStore.refresh(force: true) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { coordinator.foregrounded() }
        }
        .onOpenURL { url in
            if url.scheme == "weatherstep", url.host == "workout" { selectedTab = 1 }
        }
        .onReceive(NotificationCenter.default.publisher(for: .openWeatherstepWorkout)) { _ in
            selectedTab = 1
        }
    }
}

private struct WorkoutServiceStatus: View {
    @ObservedObject var manager: WorkoutSessionManager
    @ObservedObject var exporter: HealthKitWorkoutExporter
    @ObservedObject var notifications: SafetyNotificationCoordinator
    @ObservedObject var activity: LiveActivityController
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 4) {
            if manager.isTracking {
                if notifications.permissionDenied {
                    Button("Notifications disabled — open Settings") { openSettings() }
                }
                if let message = activity.statusMessage {
                    Button(message) { openSettings() }
                }
            } else if let summary = manager.lastCompletedSession,
                      let status = exporter.statuses[summary.id] {
                Text(status.message)
                if status.canRetry {
                    Button("Retry Apple Health export") {
                        Task { await exporter.export(summary: summary) }
                    }
                }
            }
        }
        .font(.caption)
        .multilineTextAlignment(.center)
        .padding(.horizontal)
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}

#Preview { RootView() }

