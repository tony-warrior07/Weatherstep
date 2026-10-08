import SwiftUI

// Bottom tab bar that switches between the dashboard/main screen and the workout/map screen.
// Each tab hosts its existing screen unchanged so both screens stay easy to review in isolation.
struct RootView: View {
    // Shared workout session manager for the Workout tab; owned here so the session survives tab switches.
    @StateObject private var workoutManager = WorkoutSessionManager()

    // Weather lives at the root because the palette is applied to the whole
    // TabView: both tabs must re-theme together, and both screens read the same
    // forecast rather than each fetching their own.
    @StateObject private var weatherStore = WeatherStore()

    // Holds the Live Activity reference for the app's lifetime. @State (not a
    // plain let) because a View struct is recreated on every render, which would
    // discard the activity handle.
    @State private var liveActivity = LiveActivityController()

    var body: some View {
        TabView {
            // Dashboard/main screen — reuses the existing ContentView, passing the shared workout manager so it can display live distance and time.
            Tab("Dashboard", systemImage: "gauge.medium") {
                ContentView(workoutManager: workoutManager, weatherStore: weatherStore)
            }

            // Workout/map screen — reuses the existing WorkoutSessionView unchanged.
            Tab("Workout", systemImage: "figure.run") {
                WorkoutSessionView(manager: workoutManager, weatherStore: weatherStore)
            }
        }
        .environment(\.weatherPalette, Theme.palette(for: weatherStore.forecast))
        // Refresh on appear (throttled internally, so re-appearing tabs are free).
        .task {
            await weatherStore.refresh()
        }
        // Switching weather source must take effect immediately, otherwise the
        // debug menu would appear to do nothing until the throttle expired.
        .onChange(of: weatherStore.sourcePreference) { _, _ in
            Task { await weatherStore.refresh(force: true) }
        }
        // Clear out any Live Activity left behind by a crash or force-quit.
        // Skipped while a session is actually running, so it can never race the
        // session below and end the activity it just started.
        .task {
            guard !workoutManager.isTracking else { return }
            await liveActivity.reconcileOnLaunch()
        }
        // One session loop drives both the Live Activity and mid-session weather
        // refreshes. Restarting on `isTracking` means SwiftUI cancels the loop
        // when the session ends, so there is no manual teardown.
        .task(id: workoutManager.isTracking) {
            guard workoutManager.isTracking else { return }

            liveActivity.start(
                sessionStart: workoutManager.sessionStart ?? Date(),
                distanceMeters: workoutManager.totalDistance,
                forecast: weatherStore.forecast,
                alert: weatherStore.mostUrgentAlert
            )

            // Large initial value forces a weather refresh on the first pass.
            var secondsSinceWeatherRefresh: TimeInterval = 3600
            while !Task.isCancelled {
                // Mid-session alerts are the whole point of the safety layer, so
                // the forecast stays fresh rather than frozen at session start.
                if secondsSinceWeatherRefresh >= 300 {
                    await weatherStore.refresh(force: true)
                    secondsSinceWeatherRefresh = 0
                }

                // Cheap and local: distance updates are throttled inside the
                // controller, so this can run often.
                await liveActivity.update(
                    distanceMeters: workoutManager.totalDistance,
                    forecast: weatherStore.forecast,
                    alert: weatherStore.mostUrgentAlert
                )

                do {
                    try await Task.sleep(for: .seconds(30))
                } catch {
                    break // cancelled
                }
                secondsSinceWeatherRefresh += 30
            }
        }
        .onChange(of: workoutManager.isTracking) { _, isTracking in
            guard !isTracking else { return }
            Task { await liveActivity.end() }
        }
    }
}

#Preview {
    RootView()
}
