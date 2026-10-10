import Foundation
import UserNotifications
import Testing
@testable import Weatherstep

struct SafetyNotificationCoordinatorTests {
    @Test func unchangedAlertsAreDeliveredOnlyOncePerSession() async {
        let center = MockLocalNotificationCenter()
        let coordinator = SafetyNotificationCoordinator(center: center)
        let alert = SafetyAlert(
            id: "lightning",
            title: "Lightning risk",
            message: "Move toward shelter.",
            severity: .severe,
            systemImage: "cloud.bolt.rain.fill"
        )

        let sessionID = UUID()
        coordinator.beginSession(id: sessionID)
        coordinator.notifyIfNeeded(alerts: [alert], sessionID: sessionID)
        coordinator.notifyIfNeeded(alerts: [alert], sessionID: sessionID)
        await settleCallbacks()

        coordinator.notifyIfNeeded(alerts: [alert], sessionID: sessionID)
        await settleCallbacks()

        #expect(center.requests.count == 1)
        #expect(center.requests.first?.content.title == "Lightning risk")
    }

    @Test func aChangedAlertVersionCanBeDeliveredAgain() async {
        let center = MockLocalNotificationCenter()
        let coordinator = SafetyNotificationCoordinator(center: center)
        let first = SafetyAlert(
            id: "wind",
            title: "Strong wind",
            message: "Winds are uncomfortable.",
            severity: .warning,
            systemImage: "wind"
        )
        let escalated = SafetyAlert(
            id: "wind",
            title: "Severe wind",
            message: "Avoid exposed sections.",
            severity: .severe,
            systemImage: "wind"
        )

        let sessionID = UUID()
        coordinator.beginSession(id: sessionID)
        coordinator.notifyIfNeeded(alerts: [first], sessionID: sessionID)
        await settleCallbacks()
        coordinator.notifyIfNeeded(alerts: [escalated], sessionID: sessionID)
        await settleCallbacks()

        #expect(center.requests.count == 2)
        #expect(center.requests.last?.content.title == "Severe wind")
        #expect(center.requests.last?.content.interruptionLevel == .timeSensitive)
    }

    @Test(arguments: ["title", "message", "severity", "occurrence"])
    func eachMeaningfulVersionChangeIsDeliveredAgain(field: String) async {
        let center = MockLocalNotificationCenter()
        let coordinator = SafetyNotificationCoordinator(center: center)
        let id = UUID()
        let first = Self.safety
        let changed = SafetyAlert(id: first.id, title: field == "title" ? "New title" : first.title,
            message: field == "message" ? "New guidance" : first.message,
            severity: field == "severity" ? .severe : first.severity, systemImage: first.systemImage,
            effectiveAt: field == "occurrence" ? Date(timeIntervalSince1970: 1000) : nil)
        coordinator.beginSession(id: id)
        coordinator.notifyIfNeeded(alerts: [first], sessionID: id)
        await settleCallbacks()
        coordinator.notifyIfNeeded(alerts: [changed], sessionID: id)
        await settleCallbacks()
        #expect(center.requests.count == 2)
        #expect(Set(center.requests.map(\.identifier)).count == 2)
    }

    @Test func disappearingAlertCancelsOnlyItsRequestAndCanReappear() async throws {
        let center = MockLocalNotificationCenter()
        let coordinator = SafetyNotificationCoordinator(center: center)
        let id = UUID()
        let other = SafetyAlert(id: "fog", title: "Fog", message: "Be visible", severity: .advisory, systemImage: "cloud.fog")
        coordinator.beginSession(id: id)
        coordinator.notifyIfNeeded(alerts: [Self.safety, other], sessionID: id)
        await settleCallbacks()
        let windRequest = try #require(center.requests.first { $0.content.title == Self.safety.title })
        coordinator.notifyIfNeeded(alerts: [other], sessionID: id)
        #expect(center.removedIdentifiers == [windRequest.identifier])
        coordinator.notifyIfNeeded(alerts: [Self.safety, other], sessionID: id)
        await settleCallbacks()
        #expect(center.requests.count == 3)
    }

    @Test func comfortRequiresOptInAndSafetySuppressesPendingComfort() async throws {
        let center = MockLocalNotificationCenter()
        let coordinator = SafetyNotificationCoordinator(center: center)
        let id = UUID()
        coordinator.beginSession(id: id)
        coordinator.notifyIfNeeded(alerts: [Self.comfort], sessionID: id)
        await settleCallbacks()
        #expect(center.requests.isEmpty)
        coordinator.notifyIfNeeded(alerts: [Self.comfort], sessionID: id, comfortEnabled: true)
        await settleCallbacks()
        let comfort = try #require(center.requests.first)
        #expect(comfort.content.interruptionLevel == .passive)
        #expect(comfort.content.sound == nil)
        coordinator.notifyIfNeeded(alerts: [Self.comfort, Self.safety], sessionID: id, comfortEnabled: true)
        await settleCallbacks()
        #expect(center.requests.count == 2)
        #expect(center.removedIdentifiers.contains(comfort.identifier))
        #expect(center.requests.last?.content.interruptionLevel == .active)
        #expect(center.requests.last?.content.sound != nil)
        coordinator.notifyIfNeeded(alerts: [Self.comfort], sessionID: id, comfortEnabled: true)
        await settleCallbacks()
        #expect(center.requests.count == 3)
    }

    @Test func oldAuthorizationAndOldSessionEndCannotAffectNewSession() async {
        let center = MockLocalNotificationCenter()
        center.delaysAuthorization = true
        let coordinator = SafetyNotificationCoordinator(center: center)
        let old = UUID(), current = UUID()
        coordinator.beginSession(id: old)
        coordinator.beginSession(id: current)
        coordinator.notifyIfNeeded(alerts: [Self.safety], sessionID: current)
        center.authorizations[0](true, nil)
        await settleCallbacks()
        #expect(center.requests.isEmpty)
        center.authorizations[1](true, nil)
        await settleCallbacks()
        coordinator.endSession(id: old)
        coordinator.notifyIfNeeded(alerts: [], sessionID: old)
        #expect(center.requests.count == 1)
        #expect(center.requests.first?.content.threadIdentifier == current.uuidString)
        #expect(center.removedIdentifiers.isEmpty)
    }

    @Test func lateAddCompletionCannotClearNewSessionRequest() async throws {
        let center = MockLocalNotificationCenter()
        center.delaysAdd = true
        let coordinator = SafetyNotificationCoordinator(center: center)
        let old = UUID(), current = UUID()
        coordinator.beginSession(id: old)
        coordinator.notifyIfNeeded(alerts: [Self.safety], sessionID: old)
        await settleCallbacks()
        let oldRequest = try #require(center.requests.first)
        coordinator.beginSession(id: current)
        coordinator.notifyIfNeeded(alerts: [Self.safety], sessionID: current)
        await settleCallbacks()
        let newRequest = try #require(center.requests.last)
        center.addCompletions[0](nil)
        center.addCompletions[1](nil)
        await settleCallbacks()
        coordinator.notifyIfNeeded(alerts: [Self.safety], sessionID: current)
        #expect(center.requests.count == 2)
        #expect(center.removedIdentifiers.contains(oldRequest.identifier))
        #expect(!center.removedIdentifiers.contains(newRequest.identifier))
    }

    @Test func newerAuthorizationRefreshWinsAndFailedRequestsCanRetry() async {
        let center = MockLocalNotificationCenter()
        center.delaysAuthorization = true
        center.delaysAdd = true
        let coordinator = SafetyNotificationCoordinator(center: center)
        let id = UUID()
        coordinator.beginSession(id: id)
        coordinator.refreshAuthorization()
        coordinator.notifyIfNeeded(alerts: [Self.safety], sessionID: id)
        center.authorizations[1](false, nil)
        center.authorizations[0](true, nil)
        await settleCallbacks()
        #expect(coordinator.permissionDenied)
        #expect(center.requests.isEmpty)
        coordinator.refreshAuthorization()
        center.authorizations[2](true, nil)
        await settleCallbacks()
        #expect(!coordinator.permissionDenied)
        #expect(center.requests.count == 1)
        center.addCompletions[0](URLError(.unknown))
        await settleCallbacks()
        coordinator.notifyIfNeeded(alerts: [Self.safety], sessionID: id)
        #expect(center.requests.count == 2)
    }

    @Test func foregroundPresentationAndNotificationTapUseTheWorkoutRoute() async {
        #expect(SafetyNotificationCoordinator.presentationOptions(for: "WEATHERSTEP_SAFETY") == [.banner, .list, .sound])
        #expect(SafetyNotificationCoordinator.presentationOptions(for: "WEATHERSTEP_COMFORT") == [.list])
        let coordinator = SafetyNotificationCoordinator(center: MockLocalNotificationCenter())
        // AsyncStream provides a Sendable observer bridge without shared mutable captures.
        let (events, continuation) = AsyncStream<Void>.makeStream()
        let observer = NotificationCenter.default.addObserver(forName: .openWeatherstepWorkout, object: nil, queue: nil) { _ in
            continuation.yield(())
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        coordinator.handleNotificationAction(UNNotificationDefaultActionIdentifier)
        await settleCallbacks()
        continuation.finish()
        var count = 0
        for await _ in events { count += 1 }
        #expect(count == 1)
    }

    private static let safety = SafetyAlert(id: "wind", title: "Strong wind", message: "Avoid exposed paths.",
                                            severity: .warning, systemImage: "wind")
    private static let comfort = SafetyAlert(id: "comfort.rain", title: "Rain ahead", message: "Bring a layer.",
                                             severity: .advisory, systemImage: "cloud.rain", category: .comfort)
}

private final class MockLocalNotificationCenter: LocalNotificationCenter {
    var delegate: UNUserNotificationCenterDelegate?
    var requests: [UNNotificationRequest] = []
    var removedIdentifiers: [String] = []
    var delaysAuthorization = false
    var delaysAdd = false
    var authorizations: [@Sendable (Bool, Error?) -> Void] = []
    var addCompletions: [@Sendable (Error?) -> Void] = []

    func setNotificationCategories(_ categories: Set<UNNotificationCategory>) {}

    func requestAuthorization(
        options: UNAuthorizationOptions,
        completionHandler: @escaping @Sendable (Bool, Error?) -> Void
    ) {
        authorizations.append(completionHandler)
        if !delaysAuthorization { completionHandler(true, nil) }
    }

    func add(
        _ request: UNNotificationRequest,
        withCompletionHandler completionHandler: (@Sendable (Error?) -> Void)?
    ) {
        requests.append(request)
        if let completionHandler { addCompletions.append(completionHandler) }
        if !delaysAdd { completionHandler?(nil) }
    }

    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        removedIdentifiers.append(contentsOf: identifiers)
    }
}
