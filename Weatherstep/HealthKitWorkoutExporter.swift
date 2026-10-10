import Foundation
import HealthKit
import Combine

enum WeatherstepWorkoutActivity: String, Sendable {
    case running
    var healthKitActivityType: HKWorkoutActivityType { .running }
}

/// Intentionally no steps or estimated calories: neither is written to Health.
struct ExportableWorkout: Equatable, Identifiable, Sendable {
    let id: UUID
    let activity: WeatherstepWorkoutActivity
    let startDate: Date
    let endDate: Date
    let duration: TimeInterval
    let distanceMeters: Double
}

@MainActor
protocol WorkoutHealthStore: AnyObject {
    var isHealthDataAvailable: Bool { get }
    func requestAuthorization(includeRoute: Bool) async throws -> Bool
    func existingWorkout(sessionID: UUID) async throws -> UUID?
    func saveWorkout(_ workout: ExportableWorkout) async throws -> UUID
    func saveRoute(_ points: [WorkoutRoutePoint], workoutID: UUID, sessionID: UUID) async throws
}

enum WorkoutExportError: LocalizedError {
    case permissionDenied, routePermissionDenied, missingWorkout
    var errorDescription: String? {
        switch self {
        case .permissionDenied: return "Allow Weatherstep to save workouts in Health settings."
        case .routePermissionDenied: return "Allow workout route access in Health settings to attach the route."
        case .missingWorkout: return "The saved workout could not be found in Apple Health."
        }
    }
}

@MainActor
final class HealthKitWorkoutStore: WorkoutHealthStore {
    private let healthStore = HKHealthStore()
    private let routeType = HKSeriesType.workoutRoute()
    private let distanceType = HKQuantityType(.distanceWalkingRunning)
    private static let sessionKey = "WeatherstepSessionID"

    var isHealthDataAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization(includeRoute: Bool) async throws -> Bool {
        var share: Set<HKSampleType> = [HKObjectType.workoutType(), distanceType]
        var read: Set<HKObjectType> = [HKObjectType.workoutType()]
        if includeRoute { share.insert(routeType); read.insert(routeType) }
        try await healthStore.requestAuthorization(toShare: share, read: read)
        // Request completion is not permission: explicitly check write access.
        return healthStore.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    func existingWorkout(sessionID: UUID) async throws -> UUID? {
        let matches = try await samples(type: HKObjectType.workoutType(),
            predicate: HKQuery.predicateForObjects(withMetadataKey: Self.sessionKey, allowedValues: [sessionID.uuidString]))
        return matches.first?.uuid
    }

    func saveWorkout(_ workout: ExportableWorkout) async throws -> UUID {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = workout.activity.healthKitActivityType
        configuration.locationType = .outdoor
        let builder = HKWorkoutBuilder(healthStore: healthStore, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: workout.startDate)
            try await builder.addMetadata([
                HKMetadataKeyWorkoutBrandName: "Weatherstep",
                HKMetadataKeyIndoorWorkout: false,
                HKMetadataKeySyncIdentifier: "weatherstep.\(workout.id.uuidString)",
                HKMetadataKeySyncVersion: 1,
                Self.sessionKey: workout.id.uuidString
            ])
            if workout.distanceMeters > 0,
               healthStore.authorizationStatus(for: distanceType) == .sharingAuthorized {
                try await builder.addSamples([HKQuantitySample(type: distanceType,
                    quantity: HKQuantity(unit: .meter(), doubleValue: workout.distanceMeters),
                    start: workout.startDate, end: workout.endDate)])
            }
            try await builder.endCollection(at: workout.endDate)
            guard let saved = try await builder.finishWorkout() else { throw WorkoutExportError.missingWorkout }
            return saved.uuid
        } catch {
            builder.discardWorkout()
            throw error
        }
    }

    func saveRoute(_ points: [WorkoutRoutePoint], workoutID: UUID, sessionID: UUID) async throws {
        guard !points.isEmpty else { return }
        guard healthStore.authorizationStatus(for: routeType) == .sharingAuthorized else {
            throw WorkoutExportError.routePermissionDenied
        }
        guard let workout = try await samples(type: HKObjectType.workoutType(),
            predicate: HKQuery.predicateForObject(with: workoutID)).first as? HKWorkout else {
            throw WorkoutExportError.missingWorkout
        }
        // Covers interruption after finishRoute but before the export journal was written.
        let existing = try await samples(type: routeType, predicate: NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: workout),
            HKQuery.predicateForObjects(withMetadataKey: Self.sessionKey, allowedValues: [sessionID.uuidString])
        ]))
        guard existing.isEmpty else { return }
        let builder = HKWorkoutRouteBuilder(healthStore: healthStore, device: .local())
        // Bound each insertion for long outdoor sessions.
        for offset in stride(from: 0, to: points.count, by: 500) {
            let batch = points[offset..<min(offset + 500, points.count)].map(\.location)
            try await builder.insertRouteData(batch)
        }
        _ = try await builder.finishRoute(with: workout, metadata: [Self.sessionKey: sessionID.uuidString])
    }

    private func samples(type: HKSampleType, predicate: NSPredicate) async throws -> [HKSample] {
        try await withCheckedThrowingContinuation { continuation in
            healthStore.execute(HKSampleQuery(sampleType: type, predicate: predicate,
                limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: samples ?? []) }
            })
        }
    }
}

@MainActor
final class HealthKitWorkoutExporter: ObservableObject {
    enum Status: Equatable {
        case saving, saved, savedWithRoute, failed(String), routeFailed(String)
        var message: String {
            switch self {
            case .saving: return "Saving to Apple Health…"
            case .saved: return "Workout saved to Apple Health."
            case .savedWithRoute: return "Workout and route saved to Apple Health."
            case .failed(let reason): return "Workout not saved: \(reason)"
            case .routeFailed(let reason): return "Workout saved; route not attached: \(reason)"
            }
        }
        var canRetry: Bool {
            switch self { case .failed, .routeFailed: return true; default: return false }
        }
    }
    @Published private(set) var statuses: [UUID: Status] = [:]
    private let store: WorkoutHealthStore
    private let defaults: UserDefaults
    private var inFlight = Set<UUID>()
    private var workoutIDs: [String: String]
    private var routeIDs: Set<String>

    init(store: WorkoutHealthStore? = nil, defaults: UserDefaults = .standard) {
        self.store = store ?? HealthKitWorkoutStore()
        self.defaults = defaults
        workoutIDs = defaults.dictionary(forKey: "healthKit.workoutIDs") as? [String: String] ?? [:]
        routeIDs = Set(defaults.stringArray(forKey: "healthKit.routeIDs") ?? [])
    }

    func export(summary: WorkoutSessionSummary) async {
        guard inFlight.insert(summary.id).inserted else { return }
        defer { inFlight.remove(summary.id) }
        let key = summary.id.uuidString
        if workoutIDs[key].flatMap(UUID.init(uuidString:)) != nil,
           summary.route.isEmpty || routeIDs.contains(key) {
            statuses[summary.id] = routeIDs.contains(key) ? .savedWithRoute : .saved
            return
        }
        statuses[summary.id] = .saving
        guard store.isHealthDataAvailable else {
            statuses[summary.id] = .failed("Apple Health is unavailable on this device.")
            return
        }
        guard summary.duration > 0, summary.distanceMeters.isFinite else {
            statuses[summary.id] = .failed("The workout has no valid duration or distance.")
            return
        }
        do {
            guard try await store.requestAuthorization(includeRoute: !summary.route.isEmpty) else {
                throw WorkoutExportError.permissionDenied
            }
            let workoutID: UUID
            if let stored = workoutIDs[key].flatMap(UUID.init(uuidString:)) {
                workoutID = stored
            } else if let existing = try await store.existingWorkout(sessionID: summary.id) {
                workoutID = existing
            } else {
                workoutID = try await store.saveWorkout(ExportableWorkout(
                    id: summary.id, activity: .running, startDate: summary.startDate,
                    endDate: summary.endDate, duration: summary.duration,
                    distanceMeters: max(0, summary.distanceMeters)))
            }
            // Save the workout identity before attempting the optional route.
            // Retrying a failed route must never create another workout.
            workoutIDs[key] = workoutID.uuidString
            defaults.set(workoutIDs, forKey: "healthKit.workoutIDs")
            if !summary.route.isEmpty, !routeIDs.contains(key) {
                do {
                    try await store.saveRoute(summary.route, workoutID: workoutID, sessionID: summary.id)
                    routeIDs.insert(key)
                    defaults.set(Array(routeIDs), forKey: "healthKit.routeIDs")
                } catch {
                    statuses[summary.id] = .routeFailed(error.localizedDescription)
                    return
                }
            }
            statuses[summary.id] = routeIDs.contains(key) ? .savedWithRoute : .saved
        } catch {
            statuses[summary.id] = workoutIDs[key] != nil && !summary.route.isEmpty
                ? .routeFailed(error.localizedDescription) : .failed(error.localizedDescription)
        }
    }
}
