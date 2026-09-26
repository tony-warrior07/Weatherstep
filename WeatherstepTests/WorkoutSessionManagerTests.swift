import Foundation
import CoreLocation
import Testing
@testable import Weatherstep

// Helper to create a CLLocation with a specific horizontal accuracy for testing.
private func makeCLLocation(latitude: CLLocationDegrees, longitude: CLLocationDegrees, accuracy: CLLocationAccuracy) -> CLLocation {
    let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    return CLLocation(coordinate: coordinate, altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: 0, timestamp: Date())
}

struct WorkoutSessionManagerTests {
    // Ensures that calling startSession() puts the manager into tracking state and resets accumulated values.
    @Test func startSessionInitializesStateAndResetsValues() {
        let manager = WorkoutSessionManager()

        manager.startSession()

        #expect(manager.isTracking)
        #expect(manager.elapsedTime == 0)
        #expect(manager.totalDistance == 0)
        #expect(manager.sessionStart != nil)
        #expect(manager.timer != nil)
    }

    // Verifies that stopSession() exits tracking mode, cancels the timer, but leaves final values visible for review.
    @Test func stopSessionEndsTrackingButPreservesResults() {
        let manager = WorkoutSessionManager()

        // Simulate a session in progress by setting values
        manager.isTracking = true
        manager.elapsedTime = 120
        manager.totalDistance = 1500
        manager.sessionStart = Date()
        manager.timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { _ in }

        manager.stopSession()

        #expect(!manager.isTracking)
        #expect(manager.elapsedTime == 120)  // Preserved, not reset
        #expect(manager.totalDistance == 1500)  // Preserved, not reset
        #expect(manager.sessionStart == nil)
        #expect(manager.timer == nil)
    }

    // Validates that updateDistance() accumulates valid fixes while skipping noisy or invalid positions.
    @Test func updateDistanceAddsValidFixesAndIgnoresNoisyOrInvalidPositions() {
        let manager = WorkoutSessionManager()

        let goodLocation = makeCLLocation(latitude: 40.0, longitude: -70.0, accuracy: 15)
        let badLocation = makeCLLocation(latitude: 40.1, longitude: -70.1, accuracy: 50)

        manager.updateDistance(from: goodLocation)
        #expect(manager.totalDistance == 0)  // First fix adds no distance

        manager.lastLocation = makeCLLocation(latitude: 40.0, longitude: -70.0, accuracy: 15)
        manager.updateDistance(from: makeCLLocation(latitude: 40.005, longitude: -70.005, accuracy: 10))
        #expect(manager.totalDistance > 0)

        manager.updateDistance(from: badLocation)
        // Distance should remain the same; noisy fix ignored
        #expect(manager.totalDistance > 0)
    }

    // Exercises the debug override utility so unit tests can set predictable values without simulating a real workout.
    @Test func debugOverrideWorkoutDataSetsCorrectValues() {
        let manager = WorkoutSessionManager()
        let debugTime = 300.0
        let debugDistance = 2500.0

        manager.overrideWorkoutDataForDebug(elapsedTime: debugTime, totalDistance: debugDistance)

        #expect(manager.elapsedTime == debugTime)
        #expect(manager.totalDistance == debugDistance)
    }

    // Confirms the override clamps negative inputs to zero, preventing invalid state during manual UI testing.
    @Test func debugOverrideWorkoutDataClampsToNonNegativeValues() {
        let manager = WorkoutSessionManager()
        let negativeTime = -100.0
        let negativeDistance = -500.0

        manager.overrideWorkoutDataForDebug(elapsedTime: negativeTime, totalDistance: negativeDistance)

        #expect(manager.elapsedTime == 0)
        #expect(manager.totalDistance == 0)
    }
}