import Foundation
import Combine
import UserNotifications

@MainActor
protocol LocalNotificationCenter: AnyObject {
    var delegate: UNUserNotificationCenterDelegate? { get set }
    func setNotificationCategories(_ categories: Set<UNNotificationCategory>)
    func requestAuthorization(options: UNAuthorizationOptions,
                              completionHandler: @escaping @Sendable (Bool, Error?) -> Void)
    func add(_ request: UNNotificationRequest,
             withCompletionHandler completionHandler: (@Sendable (Error?) -> Void)?)
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: LocalNotificationCenter {}

extension Notification.Name {
    static let openWeatherstepWorkout = Notification.Name("openWeatherstepWorkout")
}

/// One session-scoped delivery pipeline for safety and opt-in comfort events.
/// OS authorization is still required even though safety detection is always on.
@MainActor
final class SafetyNotificationCoordinator: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var permissionDenied = false
    private let center: LocalNotificationCenter
    private var sessionIdentifier: UUID?
    private var authorizationGeneration = UUID()
    private var authorized = false
    private var current: [String: SafetyAlert] = [:]
    private var delivered: [String: String] = [:]
    private var inFlight: [String: String] = [:]
    private var pending: [String: String] = [:]

    init(center: LocalNotificationCenter? = nil) {
        self.center = center ?? UNUserNotificationCenter.current()
        super.init()
    }

    func configure() {
        center.delegate = self
        center.setNotificationCategories(Set(["WEATHERSTEP_SAFETY", "WEATHERSTEP_COMFORT"].map {
            UNNotificationCategory(identifier: $0, actions: [], intentIdentifiers: [], options: [])
        }))
    }

    func beginSession(id: UUID) {
        if sessionIdentifier == id { return }
        if let old = sessionIdentifier { endSession(id: old) }
        configure()
        sessionIdentifier = id
        refreshAuthorization()
    }

    /// Also called on foreground return so a Settings change takes effect.
    func refreshAuthorization() {
        guard let id = sessionIdentifier else { return }
        let generation = UUID()
        authorizationGeneration = generation
        authorized = false
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            Task { @MainActor [weak self] in
                guard let self, self.sessionIdentifier == id,
                      self.authorizationGeneration == generation else { return }
                self.authorized = granted
                self.permissionDenied = !granted
                self.schedule()
            }
        }
    }

    func notifyIfNeeded(alerts: [SafetyAlert], sessionID: UUID, comfortEnabled: Bool = false) {
        guard sessionIdentifier == sessionID else { return }
        // Safety wins attention; avoid a stack of comfort notifications during a hazard.
        let hasSafety = alerts.contains { !$0.isComfort }
        let eligible = alerts.filter { !$0.isComfort || (comfortEnabled && !hasSafety) }
        current = Dictionary(eligible.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for id in Array(pending.keys) where current[id] == nil {
            cancelPending(id)
        }
        delivered = delivered.filter { current[$0.key] != nil }
        schedule()
    }

    private func cancelPending(_ id: String) {
        if let request = pending.removeValue(forKey: id) {
            center.removePendingNotificationRequests(withIdentifiers: [request])
        }
        inFlight.removeValue(forKey: id)
    }

    private func schedule() {
        guard authorized, let sessionID = sessionIdentifier else { return }
        for alert in current.values.sorted(by: {
            $0.severity == $1.severity ? $0.id < $1.id : $0.severity > $1.severity
        }) {
            guard delivered[alert.id] != alert.notificationVersion,
                  inFlight[alert.id] != alert.notificationVersion else { continue }
            cancelPending(alert.id)
            let requestID = "\(sessionID).\(alert.id).\(UUID())"
            pending[alert.id] = requestID
            inFlight[alert.id] = alert.notificationVersion
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.message
            content.sound = alert.isComfort ? nil : .default
            content.categoryIdentifier = alert.isComfort ? "WEATHERSTEP_COMFORT" : "WEATHERSTEP_SAFETY"
            content.threadIdentifier = sessionID.uuidString
            content.userInfo = ["weatherstepSessionID": sessionID.uuidString, "weatherstepAlertID": alert.id]
            content.interruptionLevel = alert.isComfort ? .passive : (alert.severity == .severe ? .timeSensitive : .active)
            center.add(UNNotificationRequest(identifier: requestID, content: content,
                       trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))) { [weak self] error in
                let succeeded = error == nil
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    guard self.sessionIdentifier == sessionID,
                          self.pending[alert.id] == requestID else {
                        self.center.removePendingNotificationRequests(withIdentifiers: [requestID])
                        return
                    }
                    self.inFlight.removeValue(forKey: alert.id)
                    if succeeded {
                        self.delivered[alert.id] = alert.notificationVersion
                    } else {
                        // Retry on the next refresh, rather than spinning on daemon failures.
                        self.pending.removeValue(forKey: alert.id)
                    }
                }
            }
        }
    }

    func endSession(id: UUID) {
        guard sessionIdentifier == id else { return }
        center.removePendingNotificationRequests(withIdentifiers: Array(pending.values))
        pending.removeAll()
        current.removeAll()
        delivered.removeAll()
        inFlight.removeAll()
        authorized = false
        authorizationGeneration = UUID()
        sessionIdentifier = nil
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler(Self.presentationOptions(for: notification.request.content.categoryIdentifier))
    }

    nonisolated static func presentationOptions(for category: String) -> UNNotificationPresentationOptions {
        category == "WEATHERSTEP_COMFORT" ? [.list] : [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void) {
        handleNotificationAction(response.actionIdentifier)
        completionHandler()
    }

    nonisolated func handleNotificationAction(_ identifier: String) {
        if identifier == UNNotificationDefaultActionIdentifier {
            Task { @MainActor in NotificationCenter.default.post(name: .openWeatherstepWorkout, object: nil) }
        }
    }
}
