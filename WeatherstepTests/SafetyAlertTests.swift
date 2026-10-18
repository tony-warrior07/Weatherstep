import Foundation
import Testing
@testable import Weatherstep

struct SafetyAlertTests {
    @Test func oldLiveActivityJSONDecodesWithoutOfficialFields() throws {
        let oldJSON = Data(#"""
        {
          "id": "wind",
          "title": "Strong wind",
          "message": "Take care on exposed paths.",
          "severity": "warning",
          "systemImage": "wind",
          "category": "safety",
          "effectiveAt": null
        }
        """#.utf8)

        let alert = try JSONDecoder().decode(SafetyAlert.self, from: oldJSON)

        #expect(alert.id == "wind")
        #expect(alert.category == .safety)
        #expect(alert.effectiveAt == nil)
        #expect(alert.source == nil)
        #expect(alert.detailsURL == nil)
    }

    @Test func officialFieldsRoundTripAndParticipateInNotificationIdentity() throws {
        let detailsURL = URL(string: "https://alerts.example.test/official/7")!
        let alert = SafetyAlert(
            id: "official.warning",
            title: "Official warning",
            message: "Review the linked details.",
            severity: .warning,
            systemImage: "exclamationmark.triangle.fill",
            source: "National Weather Service",
            detailsURL: detailsURL
        )

        let encoded = try JSONEncoder().encode(alert)
        let decoded = try JSONDecoder().decode(SafetyAlert.self, from: encoded)
        let forecastDerived = SafetyAlert(
            id: alert.id,
            title: alert.title,
            message: alert.message,
            severity: alert.severity,
            systemImage: alert.systemImage
        )

        #expect(decoded == alert)
        #expect(decoded.source == "National Weather Service")
        #expect(decoded.detailsURL == detailsURL)
        #expect(alert.notificationVersion != forecastDerived.notificationVersion)
    }
}
