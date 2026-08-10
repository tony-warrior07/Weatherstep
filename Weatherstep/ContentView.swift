import SwiftUI

struct ContentView: View {
    @StateObject private var healthKitManager = HealthKitManager()

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "figure.walk")
                .imageScale(.large)
                .foregroundStyle(Color.blue)
            Text("\(Int(healthKitManager.todaySteps)) steps today")
                .font(.title)
        }
        .onAppear {
            healthKitManager.requestAuthorization()
        }
    }
}

#Preview {
    ContentView()
}
