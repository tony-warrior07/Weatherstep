import Foundation
import CoreLocation
import Testing
@testable import Weatherstep

struct HealthKitWorkoutExporterTests {
    @Test func exportsACompletedWorkoutOnlyOnce() async {
        let store = MockWorkoutHealthStore()
        let defaults = UserDefaults(suiteName: "HealthKitWorkoutExporterTests.once")!
        defaults.removePersistentDomain(forName: "HealthKitWorkoutExporterTests.once")
        let exporter = HealthKitWorkoutExporter(store: store, defaults: defaults)
        let summary = Self.summary

        await exporter.export(summary: summary)
        await exporter.export(summary: summary)

        #expect(store.authorizationRequestCount == 1)
        #expect(store.savedWorkouts == [
            ExportableWorkout(
                id: summary.id,
                activity: .running,
                startDate: summary.startDate,
                endDate: summary.endDate,
                duration: summary.duration,
                distanceMeters: summary.distanceMeters
            )
        ])
        #expect(store.routeAttempts.isEmpty)
        #expect(exporter.statuses[summary.id] == .saved)
    }

    @Test func permissionDenialLeavesTheLocalSessionAlone() async {
        let store = MockWorkoutHealthStore(authorizationGranted: false)
        let defaults = UserDefaults(suiteName: "HealthKitWorkoutExporterTests.denied")!
        defaults.removePersistentDomain(forName: "HealthKitWorkoutExporterTests.denied")
        let exporter = HealthKitWorkoutExporter(store: store, defaults: defaults)

        await exporter.export(summary: Self.summary)

        #expect(store.authorizationRequestCount == 1)
        #expect(store.savedWorkouts.isEmpty)
        #expect(exporter.statuses[Self.summary.id] == .failed(WorkoutExportError.permissionDenied.localizedDescription))
        #expect(Self.summary.displayedSteps == 1500)
    }

    @Test func routeFailureRetriesOnlyRouteEvenAfterExporterRestart() async {
        let store = MockWorkoutHealthStore()
        let defaults = UserDefaults(suiteName: "HealthKitWorkoutExporterTests.\(UUID())")!
        let exporter = HealthKitWorkoutExporter(store: store, defaults: defaults)
        var summary = Self.summary
        summary.route = [WorkoutRoutePoint(CLLocation(coordinate: CLLocationCoordinate2D(latitude: 52, longitude: 13),
            altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: summary.startDate))]
        store.routeError = WorkoutExportError.routePermissionDenied
        await exporter.export(summary: summary)
        #expect(exporter.statuses[summary.id] == .routeFailed(WorkoutExportError.routePermissionDenied.localizedDescription))
        #expect(store.events == ["workout", "route"])

        store.routeError = nil
        let restarted = HealthKitWorkoutExporter(store: store, defaults: defaults)
        await restarted.export(summary: summary)
        await restarted.export(summary: summary)
        #expect(store.savedWorkouts.count == 1)
        #expect(store.routeAttempts == [summary.route, summary.route])
        #expect(store.routeWorkoutIDs == [summary.id, summary.id])
        #expect(restarted.statuses[summary.id] == .savedWithRoute)
        #expect(store.authorizationIncludesRoute == [true, true])
    }

    @Test func recoversAnExistingWorkoutWhenLocalJournalIsMissing() async {
        let store = MockWorkoutHealthStore()
        store.existingID = UUID()
        let defaults = UserDefaults(suiteName: "HealthKitWorkoutExporterTests.\(UUID())")!
        let exporter = HealthKitWorkoutExporter(store: store, defaults: defaults)
        await exporter.export(summary: Self.summary)
        #expect(store.lookupSessionIDs == [Self.summary.id])
        #expect(store.savedWorkouts.isEmpty)
        #expect(exporter.statuses[Self.summary.id] == .saved)
        #expect((defaults.dictionary(forKey: "healthKit.workoutIDs") as? [String: String])?[Self.summary.id.uuidString] == store.existingID?.uuidString)
    }

    @Test func workoutFailureRemainsRetryableAndDoesNotAttemptRoute() async {
        let store = MockWorkoutHealthStore()
        store.workoutError = WorkoutExportError.permissionDenied
        let exporter = HealthKitWorkoutExporter(store: store,
            defaults: UserDefaults(suiteName: "HealthKitWorkoutExporterTests.\(UUID())")!)
        await exporter.export(summary: Self.summary)
        #expect(exporter.statuses[Self.summary.id] == .failed(WorkoutExportError.permissionDenied.localizedDescription))
        #expect(exporter.statuses[Self.summary.id]?.canRetry == true)
        #expect(store.routeAttempts.isEmpty)
        store.workoutError = nil
        await exporter.export(summary: Self.summary)
        #expect(store.savedWorkouts.count == 1)
        #expect(exporter.statuses[Self.summary.id] == .saved)
    }

    @Test func overlappingExportAttemptsSaveOneWorkout() async throws {
        let store = MockWorkoutHealthStore()
        store.delaysSave = true
        let exporter = HealthKitWorkoutExporter(store: store,
            defaults: UserDefaults(suiteName: "HealthKitWorkoutExporterTests.\(UUID())")!)
        let first = Task { await exporter.export(summary: Self.summary) }
        await settleCallbacks()
        await exporter.export(summary: Self.summary)
        #expect(store.events == ["workout"])
        let continuation = try #require(store.saveContinuation)
        continuation.resume()
        await first.value
        #expect(store.savedWorkouts.count == 1)
        #expect(exporter.statuses[Self.summary.id] == .saved)
    }

    @Test func authorizationFailureDuringRouteRetryStillReportsTheWorkoutAsSaved() async {
        let store = MockWorkoutHealthStore(authorizationGranted: false)
        let defaults = UserDefaults(suiteName: "HealthKitWorkoutExporterTests.\(UUID())")!
        var summary = Self.summary
        summary.route = [WorkoutRoutePoint(CLLocation(latitude: 52, longitude: 13))]
        defaults.set([summary.id.uuidString: UUID().uuidString], forKey: "healthKit.workoutIDs")
        let exporter = HealthKitWorkoutExporter(store: store, defaults: defaults)
        await exporter.export(summary: summary)
        #expect(exporter.statuses[summary.id] == .routeFailed(WorkoutExportError.permissionDenied.localizedDescription))
        #expect(store.savedWorkouts.isEmpty)
    }

    private static let summary = WorkoutSessionSummary(
        id: UUID(uuidString: "A7B89C4D-9A6E-4E28-9D31-9CFC2C2DF8C4")!,
        startDate: Date(timeIntervalSince1970: 1_759_755_600),
        endDate: Date(timeIntervalSince1970: 1_759_756_020),
        duration: 420,
        distanceMeters: 3240,
        liveSteps: 1500,
        healthKitSteps: 1500
    )
}

@MainActor
private final class MockWorkoutHealthStore: WorkoutHealthStore {
    let isHealthDataAvailable = true
    let authorizationGranted: Bool
    var authorizationRequestCount = 0
    var savedWorkouts: [ExportableWorkout] = []
    var existingID: UUID?
    var lookupSessionIDs: [UUID] = []
    var authorizationIncludesRoute: [Bool] = []
    var routeAttempts: [[WorkoutRoutePoint]] = []
    var routeWorkoutIDs: [UUID] = []
    var events: [String] = []
    var workoutError: Error?
    var routeError: Error?
    var delaysSave = false
    var saveContinuation: CheckedContinuation<Void, Never>?

    init(authorizationGranted: Bool = true) {
        self.authorizationGranted = authorizationGranted
    }

    func requestAuthorization(includeRoute: Bool) async throws -> Bool {
        authorizationRequestCount += 1
        authorizationIncludesRoute.append(includeRoute)
        return authorizationGranted
    }

    func existingWorkout(sessionID: UUID) async throws -> UUID? {
        lookupSessionIDs.append(sessionID)
        return existingID
    }

    func saveWorkout(_ workout: ExportableWorkout) async throws -> UUID {
        events.append("workout")
        if let workoutError { throw workoutError }
        if delaysSave {
            await withCheckedContinuation { saveContinuation = $0 }
        }
        savedWorkouts.append(workout)
        return workout.id
    }

    func saveRoute(_ points: [WorkoutRoutePoint], workoutID: UUID, sessionID: UUID) async throws {
        events.append("route")
        routeAttempts.append(points)
        routeWorkoutIDs.append(workoutID)
        if let routeError { throw routeError }
    }
}
