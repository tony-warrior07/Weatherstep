import SwiftUI

// Bottom tab bar that switches between the dashboard/main screen and the workout/map screen.
// Each tab hosts its existing screen unchanged so both screens stay easy to review in isolation.
struct RootView: View {
    // Shared workout session manager for the Workout tab; owned here so the session survives tab switches.
    @StateObject private var workoutManager = WorkoutSessionManager()

    var body: some View {
        TabView {
            // Dashboard/main screen — reuses the existing ContentView, passing the shared workout manager so it can display live distance and time.
            Tab("Dashboard", systemImage: "gauge.medium") {
                ContentView(workoutManager: workoutManager)
            }

            // Workout/map screen — reuses the existing WorkoutSessionView unchanged.
            Tab("Workout", systemImage: "figure.run") {
                WorkoutSessionView(manager: workoutManager)
            }
        }
    }
}

#Preview {
    RootView()
}
