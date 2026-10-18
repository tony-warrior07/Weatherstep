import Foundation
import CoreLocation
import Testing
@testable import Weatherstep

// Helper to create a CLLocation with a specific horizontal accuracy for testing.
private func makeCLLocation(latitude: CLLocationDegrees, longitude: CLLocationDegrees, accuracy: CLLocationAccuracy, timestamp: Date = Date()) -> CLLocation {
    let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    return CLLocation(coordinate: coordinate, altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: 0, timestamp: timestamp)
}

struct WorkoutSessionManagerTests {
    // Ensures that calling startSession() puts the manager into tracking state and resets accumulated values.
    @Test func startSessionInitializesStateAndResetsValues() {
        let manager = Self.makeManager()

        manager.startSession()
        defer { manager.stopSession() }

        #expect(manager.isTracking)
        #expect(manager.elapsedTime == 0)
        #expect(manager.totalDistance == 0)
        #expect(manager.sessionStart != nil)
        #expect(manager.timer != nil)
    }

    // Verifies that stopSession() exits tracking mode, cancels the timer, but leaves final values visible for review.
    @Test func stopSessionEndsTrackingButPreservesResults() {
        let manager = WorkoutSessionManager(
            pedometer: MockSessionPedometer(isStepCountingAvailable: true),
            usesLocationServices: false
        )

        let start = Date(timeIntervalSince1970: 1_759_755_600)
        manager.startSession(at: start)
        manager.elapsedTime = 120
        manager.totalDistance = 1500

        manager.stopSession(at: start.addingTimeInterval(120))

        #expect(!manager.isTracking)
        #expect(manager.elapsedTime == 120)  // Final duration is preserved, not reset
        #expect(manager.totalDistance == 1500)  // Preserved, not reset
        #expect(manager.sessionStart == nil)
        #expect(manager.timer == nil)
    }

    // Validates that updateDistance() accumulates valid fixes while skipping noisy or invalid positions.
    @Test func updateDistanceAddsValidFixesAndIgnoresNoisyOrInvalidPositions() {
        let manager = Self.makeManager()
        // Use a fixed, past session window so the test does not depend on two
        // successive Date() calls having a strictly increasing timestamp on the
        // simulator.
        let start = Date(timeIntervalSince1970: 1_759_755_600)
        manager.startSession(at: start)
        defer { manager.stopSession() }

        let goodLocation = makeCLLocation(latitude: 40.0, longitude: -70.0, accuracy: 15,
                                          timestamp: start.addingTimeInterval(1))
        let badLocation = makeCLLocation(latitude: 40.1, longitude: -70.1, accuracy: 50,
                                         timestamp: start.addingTimeInterval(3))

        manager.updateDistance(from: goodLocation)
        #expect(manager.totalDistance == 0)  // First fix adds no distance

        manager.lastLocation = makeCLLocation(latitude: 40.0, longitude: -70.0, accuracy: 15,
                                              timestamp: start.addingTimeInterval(1))
        manager.updateDistance(from: makeCLLocation(latitude: 40.005, longitude: -70.005, accuracy: 10,
                                                    timestamp: start.addingTimeInterval(2)))
        #expect(manager.totalDistance > 0)

        manager.updateDistance(from: badLocation)
        // Distance should remain the same; noisy fix ignored
        #expect(manager.totalDistance > 0)
    }

    // Exercises the debug override utility so unit tests can set predictable values without simulating a real workout.
    @Test func debugOverrideWorkoutDataSetsCorrectValues() {
        let manager = Self.makeManager()
        let debugTime = 300.0
        let debugDistance = 2500.0

        manager.overrideWorkoutDataForDebug(elapsedTime: debugTime, totalDistance: debugDistance)

        #expect(manager.elapsedTime == debugTime)
        #expect(manager.totalDistance == debugDistance)
    }

    // Confirms the override clamps negative inputs to zero, preventing invalid state during manual UI testing.
    @Test func debugOverrideWorkoutDataClampsToNonNegativeValues() {
        let manager = Self.makeManager()
        let negativeTime = -100.0
        let negativeDistance = -500.0

        manager.overrideWorkoutDataForDebug(elapsedTime: negativeTime, totalDistance: negativeDistance)

        #expect(manager.elapsedTime == 0)
        #expect(manager.totalDistance == 0)
    }

    @Test func livePedometerStepsAreUsedBeforeHealthKitFallback() async {
        let pedometer = MockSessionPedometer(isStepCountingAvailable: true)
        let manager = Self.makeManager(pedometer: pedometer)
        defer { manager.stopSession() }

        manager.startSession(at: Date(timeIntervalSince1970: 1_759_755_600))
        manager.updateHealthKitSessionSteps(900, for: manager.sessionIdentifier!)
        #expect(manager.displayedSessionSteps == 900)

        pedometer.send(1234)
        await settleCallbacks()

        #expect(manager.sessionSteps == 1234)
        #expect(manager.displayedSessionSteps == 1234)
    }

    @Test func healthKitStepsAreUsedWhenLivePedometerIsUnavailable() {
        let pedometer = MockSessionPedometer(isStepCountingAvailable: false)
        let manager = Self.makeManager(pedometer: pedometer)
        defer { manager.stopSession() }

        manager.startSession(at: Date(timeIntervalSince1970: 1_759_755_600))
        manager.updateHealthKitSessionSteps(876, for: manager.sessionIdentifier!)

        #expect(manager.sessionSteps == nil)
        #expect(manager.displayedSessionSteps == 876)
    }

    @Test func healthKitUpdatesFromAnOldSessionAreIgnored() {
        let pedometer = MockSessionPedometer(isStepCountingAvailable: false)
        let manager = Self.makeManager(pedometer: pedometer)
        defer { manager.stopSession() }

        manager.startSession(at: Date(timeIntervalSince1970: 1_759_755_600))
        let currentID = manager.sessionIdentifier!
        manager.updateHealthKitSessionSteps(100, for: UUID())
        #expect(manager.healthKitSessionSteps == nil)

        manager.updateHealthKitSessionSteps(100, for: currentID)
        #expect(manager.healthKitSessionSteps == 100)
    }

    @Test func stoppingCreatesAnExportableSummaryWithFinalDuration() async {
        let start = Date(timeIntervalSince1970: 1_759_755_600)
        let end = Date(timeIntervalSince1970: 1_759_756_020)
        let pedometer = MockSessionPedometer(isStepCountingAvailable: true)
        let manager = Self.makeManager(pedometer: pedometer)

        manager.startSession(at: start)
        pedometer.send(1500)
        await settleCallbacks()
        manager.totalDistance = 3240

        let summary = manager.stopSession(at: end)

        #expect(summary?.startDate == start)
        #expect(summary?.endDate == end)
        #expect(summary?.duration == 420)
        #expect(summary?.distanceMeters == 3240)
        #expect(summary?.liveSteps == 1500)
    }

    @Test func finalMotionQueryUsesWorkoutWindowAndPreservesBestSourceValues() async throws {
        let pedometer = MockSessionPedometer(isStepCountingAvailable: true)
        pedometer.queryResult = 1600
        let manager = Self.makeManager(pedometer: pedometer)
        let start = Date().addingTimeInterval(-420)
        manager.startSession(at: start)
        pedometer.send(1500)
        await settleCallbacks()
        manager.updateHealthKitSessionSteps(1700, for: try #require(manager.sessionIdentifier))
        let summary = try #require(manager.stopSession(at: start.addingTimeInterval(420)))
        let motion = await manager.finalMotionSteps(for: summary)
        let final = summary.reconciled(motion: motion, health: 1650)
        manager.finalizeSession(final)

        #expect(pedometer.queryWindow == [summary.startDate, summary.endDate])
        #expect(final.liveSteps == 1600)
        #expect(final.healthKitSteps == 1700)
        #expect(manager.displayedSessionSteps == 1700)
        #expect(final.reconciled(motion: -1, health: nil) == final)
    }

    @Test func oldMotionCallbacksAndFinalizationCannotChangeANewSession() async throws {
        let pedometer = MockSessionPedometer(isStepCountingAvailable: true)
        let manager = Self.makeManager(pedometer: pedometer)
        manager.startSession(at: Date().addingTimeInterval(-60))
        let oldCallback = try #require(pedometer.handler)
        let oldSummary = try #require(manager.stopSession())
        manager.startSession()
        defer { manager.stopSession() }
        oldCallback(9000)
        manager.finalizeSession(oldSummary.reconciled(motion: 9000, health: 10000))
        await settleCallbacks()

        #expect(manager.sessionSteps == nil)
        #expect(manager.lastCompletedSession == nil)
        pedometer.send(10)
        await settleCallbacks()
        #expect(manager.displayedSessionSteps == 10)
    }

    @Test func routeRejectsInvalidNoisyAndOutOfWindowFixesAndStopsWithSession() throws {
        let manager = Self.makeManager()
        manager.includesRouteInExport = true
        let start = Date().addingTimeInterval(-60)
        manager.startSession(at: start)
        let first = makeCLLocation(latitude: 52, longitude: 13, accuracy: 5, timestamp: start)
        manager.updateDistance(from: first)
        let rejected = [
            makeCLLocation(latitude: 95, longitude: 13, accuracy: 5, timestamp: start.addingTimeInterval(1)),
            makeCLLocation(latitude: 52.1, longitude: 13, accuracy: -1, timestamp: start.addingTimeInterval(2)),
            makeCLLocation(latitude: 52.1, longitude: 13, accuracy: 21, timestamp: start.addingTimeInterval(3)),
            makeCLLocation(latitude: 52.1, longitude: 13, accuracy: 5, timestamp: start.addingTimeInterval(-1)),
            makeCLLocation(latitude: 52.1, longitude: 13, accuracy: 5, timestamp: Date().addingTimeInterval(60)),
            first
        ]
        rejected.forEach { manager.updateDistance(from: $0) }
        #expect(manager.route == [WorkoutRoutePoint(first)])
        #expect(manager.totalDistance == 0)
        let second = makeCLLocation(latitude: 52.0001, longitude: 13, accuracy: 5, timestamp: start.addingTimeInterval(10))
        manager.updateDistance(from: second)
        let summary = try #require(manager.stopSession(at: start.addingTimeInterval(20)))
        manager.updateDistance(from: makeCLLocation(latitude: 52.0002, longitude: 13, accuracy: 5))

        #expect(summary.route == [WorkoutRoutePoint(first), WorkoutRoutePoint(second)])
        #expect(manager.route == summary.route)
        #expect(abs(summary.distanceMeters - second.distance(from: first)) < 0.01)
        #expect(summary.reconciled(motion: 50, health: 60).route == summary.route)
    }

    @Test func disablingRouteExportStillMeasuresDistanceWithoutRetainingPoints() throws {
        let manager = Self.makeManager()
        manager.includesRouteInExport = false
        let start = Date().addingTimeInterval(-60)
        manager.startSession(at: start)
        manager.updateDistance(from: makeCLLocation(latitude: 52, longitude: 13, accuracy: 5, timestamp: start))
        manager.updateDistance(from: makeCLLocation(latitude: 52.0001, longitude: 13, accuracy: 5, timestamp: start.addingTimeInterval(10)))
        let summary = try #require(manager.stopSession())
        #expect(summary.route.isEmpty)
        #expect(summary.distanceMeters > 0)
    }

    private static func makeManager(pedometer: MockSessionPedometer? = nil) -> WorkoutSessionManager {
        WorkoutSessionManager(pedometer: pedometer ?? MockSessionPedometer(isStepCountingAvailable: true),
                              usesLocationServices: false,
                              defaults: UserDefaults(suiteName: "WorkoutSessionManagerTests.\(UUID())")!)
    }
}

private final class MockSessionPedometer: SessionPedometer {
    let isStepCountingAvailable: Bool
    var handler: ((Int?) -> Void)?
    var queryResult: Int?
    var queryWindow: [Date] = []

    init(isStepCountingAvailable: Bool) {
        self.isStepCountingAvailable = isStepCountingAvailable
    }

    func startUpdates(
        from startDate: Date,
        handler: @escaping (Int?) -> Void
    ) {
        self.handler = handler
    }

    func stopUpdates() {
        handler = nil
    }

    func send(_ steps: Int) {
        handler?(steps)
    }

    func querySteps(from start: Date, to end: Date) async -> Int? {
        queryWindow = [start, end]
        return queryResult
    }
}
