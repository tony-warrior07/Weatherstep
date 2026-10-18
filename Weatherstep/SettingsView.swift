import SwiftUI
import UIKit

struct SettingsView: View {
    @ObservedObject var healthKitManager: HealthKitManager
    @ObservedObject var weatherStore: WeatherStore
    @ObservedObject var workoutManager: WorkoutSessionManager
    @ObservedObject var notifications: SafetyNotificationCoordinator

    var body: some View {
        NavigationStack {
            Form {
                healthSection
                forecastSection
                workoutSection
                notificationSection
                legalSection
            }
            .scrollContentBackground(.hidden)
            .appBackground()
            .navigationTitle("Settings")
        }
    }

    private var healthSection: some View {
        Section {
            Toggle("Apple Health activity", isOn: healthAccessBinding)

            Text(healthKitManager.healthAccessEnabled
                 ? "Weatherstep reads steps, walking/running distance, and active calories from Apple Health on this device."
                 : "Turn this on to show daily activity from Apple Health. Workout tracking still works without it.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if !healthKitManager.healthAccessEnabled {
                Button("Open Apple Health settings") {
                    openSystemSettings()
                }
            }
        } header: {
            Text("Health & Fitness")
        } footer: {
            Text("Weatherstep does not upload HealthKit data or write session steps as a separate sample.")
        }
    }

    private var forecastSection: some View {
        Section {
            Toggle("Comfort forecasts & notifications", isOn: $weatherStore.comfortUpdatesEnabled)

            Text("Safety alerts are always evaluated and cannot be disabled. Comfort forecasts are the optional, lower-priority view of changing conditions.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("Weather")
        }
    }

    private var workoutSection: some View {
        Section {
            Toggle("Attach GPS route to Apple Health workout", isOn: $workoutManager.includesRouteInExport)
                .disabled(workoutManager.isTracking)

            Text("Route export is optional. Distance and duration are saved with the completed running workout when Apple Health authorization allows it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } header: {
            Text("Workout")
        }
    }

    @ViewBuilder
    private var notificationSection: some View {
        if notifications.permissionDenied {
            Section {
                Button("Open notification settings") {
                    openSystemSettings()
                }
                Text("Safety detection remains active, but iOS notification permission is currently disabled.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Notifications")
            }
        }
    }

    private var legalSection: some View {
        Section {
            NavigationLink("Privacy Policy") {
                LegalDocumentView(resourceName: "PRIVACY", title: "Privacy Policy")
            }
            NavigationLink("Impressum") {
                LegalDocumentView(resourceName: "IMPRESSUM", title: "Impressum")
            }

            if let url = publicPrivacyPolicyURL {
                Link("Open public Privacy Policy", destination: url)
            } else {
                Text("Public Privacy Policy URL: to be published before submission.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Label("Safety notice", systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                Text("Weatherstep’s weather information and alerts are for general informational purposes and are not a substitute for official warnings from your national meteorological service. Always use your own judgment and consult official sources for conditions that could affect your safety.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        } header: {
            Text("Privacy & Legal")
        } footer: {
            Text("Weatherstep has no accounts, analytics, advertising, or tracking. Preferences stay in local device storage.")
        }
    }

    private var healthAccessBinding: Binding<Bool> {
        Binding(
            get: { healthKitManager.healthAccessEnabled },
            set: { healthKitManager.setHealthAccessEnabled($0) }
        )
    }

    private var publicPrivacyPolicyURL: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "WeatherstepPrivacyPolicyURL") as? String,
              !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

#Preview {
    SettingsView(
        healthKitManager: HealthKitManager(),
        weatherStore: WeatherStore(sourcePreference: .mock),
        workoutManager: WorkoutSessionManager(),
        notifications: SafetyNotificationCoordinator()
    )
}
