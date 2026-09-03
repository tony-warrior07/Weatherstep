import Foundation
import Testing
@testable import Weatherstep

struct HealthKitManagerTests {
    // Verifies the manager builds a same-day query range, so step fetching does not accidentally include earlier HealthKit samples.
    @Test func fetchTodayStepsQueriesFromStartOfInjectedDayThroughNow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let fixedNow = DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: 2026,
            month: 9,
            day: 3,
            hour: 15,
            minute: 30
        ).date!
        let expectedStartOfDay = calendar.startOfDay(for: fixedNow)
        let store = MockHealthStepStore(stepCount: 4321)
        let manager = HealthKitManager(
            stepStore: store,
            calendar: calendar,
            now: { fixedNow },
            updateScheduler: { update in update() }
        )

        manager.fetchTodaySteps()

        #expect(store.fetchRequests == [
            StepFetchRequest(startDate: expectedStartOfDay, endDate: fixedNow)
        ])
    }

    // Confirms mocked HealthKit results publish into todaySteps, letting unit tests cover the step-fetching path without real device data.
    @Test func fetchTodayStepsPublishesMockedStepCount() {
        let store = MockHealthStepStore(stepCount: 9876)
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() }
        )

        manager.fetchTodaySteps()

        #expect(manager.todaySteps == 9876)
    }

    // Exercises the authorization success path because the app fetches steps only after HealthKit permission is granted.
    @Test func requestAuthorizationFetchesStepsAfterSuccessfulAuthorization() {
        let store = MockHealthStepStore(stepCount: 2468)
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() }
        )

        manager.requestAuthorization()

        #expect(store.authorizationRequestCount == 1)
        #expect(store.fetchRequests.count == 1)
        #expect(manager.todaySteps == 2468)
    }

    // Ensures unavailable HealthKit data short-circuits cleanly, which keeps simulator and unsupported-device runs predictable.
    @Test func requestAuthorizationSkipsHealthKitWhenDataIsUnavailable() {
        let store = MockHealthStepStore(isHealthDataAvailable: false)
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() }
        )

        manager.requestAuthorization()

        #expect(store.authorizationRequestCount == 0)
        #expect(store.fetchRequests.isEmpty)
    }
}

// Captures the step-query date range so tests can verify the manager asks only for today's samples.
private struct StepFetchRequest: Equatable {
    let startDate: Date
    let endDate: Date
}

// Replaces HKHealthStore in unit tests, preventing tests from depending on permissions or real device step data.
private final class MockHealthStepStore: HealthStepStore {
    var isHealthDataAvailable: Bool
    var authorizationRequestCount = 0
    var fetchRequests: [StepFetchRequest] = []
    private let authorizationSucceeds: Bool
    private let stepCount: Double

    init(
        isHealthDataAvailable: Bool = true,
        authorizationSucceeds: Bool = true,
        stepCount: Double = 0
    ) {
        self.isHealthDataAvailable = isHealthDataAvailable
        self.authorizationSucceeds = authorizationSucceeds
        self.stepCount = stepCount
    }

    func requestStepAuthorization(completion: @escaping (Bool, Error?) -> Void) {
        authorizationRequestCount += 1
        completion(authorizationSucceeds, nil)
    }

    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double) -> Void) {
        fetchRequests.append(StepFetchRequest(startDate: startDate, endDate: endDate))
        completion(stepCount)
    }
}
