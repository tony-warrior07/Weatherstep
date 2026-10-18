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
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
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
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.fetchTodaySteps()

        #expect(manager.todaySteps == 9876)
    }

    // Exercises the authorization success path because the app fetches steps only after HealthKit permission is granted.
    @Test func requestAuthorizationFetchesStepsAfterSuccessfulAuthorization() {
        let store = MockHealthStepStore(stepCount: 2468)
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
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
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.requestAuthorization()

        #expect(store.authorizationRequestCount == 0)
        #expect(store.fetchRequests.isEmpty)
    }

    @Test func fetchSessionStepsUsesTheRequestedWorkoutWindow() async {
        let start = Date(timeIntervalSince1970: 1_759_755_600)
        let end = start.addingTimeInterval(420)
        let store = MockHealthStepStore(stepCount: 1234.8)
        let manager = HealthKitManager(stepStore: store, userDefaults: makeTestDefaults())

        let steps = await manager.fetchSessionSteps(from: start, to: end)

        #expect(steps == 1234)
        #expect(store.fetchRequests == [StepFetchRequest(startDate: start, endDate: end)])
    }

    @Test(arguments: [Double?.none, .some(-1), .some(.infinity), .some(.nan), .some(Double(Int.max))])
    func failedOrInvalidSessionQueriesRemainUnavailable(value: Double?) async {
        let manager = HealthKitManager(
            stepStore: MockHealthStepStore(stepCount: value),
            userDefaults: makeTestDefaults()
        )
        #expect(await manager.fetchSessionSteps(from: Date().addingTimeInterval(-60), to: Date()) == nil)
    }

    @Test func aRealZeroIsNotAQueryFailure() async {
        let manager = HealthKitManager(
            stepStore: MockHealthStepStore(stepCount: 0),
            userDefaults: makeTestDefaults()
        )
        #expect(await manager.fetchSessionSteps(from: Date().addingTimeInterval(-60), to: Date()) == 0)
    }

    @Test func fetchTodayActivityPublishesDailyTotalsAndAggregatedLocalHourBuckets() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let fixedNow = DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: 2026,
            month: 3,
            day: 8,
            hour: 15,
            minute: 30
        ).date!
        let expectedStartOfDay = calendar.startOfDay(for: fixedNow)
        let store = MockHealthStepStore(
            stepCount: 4321,
            distanceMeters: .some(2_345.5),
            activeCalories: .some(678.25),
            hourlyCalories: [
                HourlyCalorieBucket(startHour: 7, caloriesBurned: 12),
                HourlyCalorieBucket(startHour: 7, caloriesBurned: 8),
                HourlyCalorieBucket(startHour: 8, caloriesBurned: 0)
            ]
        )
        let manager = HealthKitManager(
            stepStore: store,
            calendar: calendar,
            now: { fixedNow },
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.fetchTodayActivity()

        #expect(store.activityFetchRequests.count == 4)
        #expect(store.activityFetchRequests.allSatisfy {
            $0.startDate == expectedStartOfDay && $0.endDate == fixedNow
        })
        #expect(store.hourlyCalendars.first?.timeZone == calendar.timeZone)
        #expect(manager.todaySteps == 4321)
        #expect(manager.todayDistanceMeters == 2_345.5)
        #expect(manager.todayActiveCalories == 678.25)
        #expect(manager.hourlyCalories == [
            HourlyCalorieBucket(startHour: 7, caloriesBurned: 20),
            HourlyCalorieBucket(startHour: 8, caloriesBurned: 0)
        ])
        #expect(manager.dailyActivityMessage == nil)
    }

    @Test func emptyEnergyReadsUseAnHonestEmptyStatus() {
        let store = MockHealthStepStore(
            stepCount: 0,
            distanceResult: .success(nil),
            activeEnergyResult: .success(nil),
            hourlyEnergyResult: .success([])
        )
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.fetchTodayActivity()

        #expect(manager.todaySteps == 0)
        #expect(manager.todayDistanceMeters == nil)
        #expect(manager.todayActiveCalories == nil)
        #expect(manager.hourlyCalories.isEmpty)
        #expect(manager.dailyActivityMessage == HealthKitManager.noActiveEnergyDataMessage)
    }

    @Test func queryErrorsRemainDistinctFromEmptyReadsWithoutClaimingDenial() {
        let store = MockHealthStepStore(
            stepCount: 100,
            distanceResult: .failure(MockHealthKitError.queryFailed),
            activeEnergyResult: .success(25),
            hourlyEnergyResult: .success([
                HourlyCalorieBucket(startHour: 12, caloriesBurned: 25)
            ])
        )
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.fetchTodayActivity()

        #expect(manager.todayActiveCalories == 25)
        #expect(manager.hourlyCalories == [
            HourlyCalorieBucket(startHour: 12, caloriesBurned: 25)
        ])
        #expect(manager.dailyActivityMessage == HealthKitManager.activityDataUnavailableMessage)
        #expect(!(manager.dailyActivityMessage?.localizedCaseInsensitiveContains("denied") ?? false))
    }

    @Test func authorizationFailureUsesTheSameEmptyStatusAsNoReadableData() {
        let store = MockHealthStepStore(authorizationSucceeds: false)
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.requestAuthorization()

        #expect(store.authorizationRequestCount == 1)
        #expect(store.fetchRequests.isEmpty)
        #expect(manager.dailyActivityMessage == HealthKitManager.noActiveEnergyDataMessage)
        #expect(!(manager.dailyActivityMessage?.localizedCaseInsensitiveContains("denied") ?? false))
    }

    @Test func invalidDailyValuesAreNotPublishedAsRealMetrics() {
        let store = MockHealthStepStore(
            stepCount: -1,
            distanceMeters: .some(.infinity),
            activeCalories: .some(-4),
            hourlyCalories: [
                HourlyCalorieBucket(startHour: 3, caloriesBurned: -.infinity),
                HourlyCalorieBucket(startHour: 4, caloriesBurned: -2),
                HourlyCalorieBucket(startHour: 5, caloriesBurned: 3)
            ]
        )
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.fetchTodayActivity()

        #expect(manager.todaySteps == 0)
        #expect(manager.todayDistanceMeters == nil)
        #expect(manager.todayActiveCalories == nil)
        #expect(manager.hourlyCalories == [
            HourlyCalorieBucket(startHour: 5, caloriesBurned: 3)
        ])
        #expect(manager.dailyActivityMessage == nil)
    }

    @Test func healthAccessIsOptInPersistedAndDisableClearsDisplayedState() {
        let defaults = makeTestDefaults()
        let store = MockHealthStepStore(
            stepCount: 10,
            distanceMeters: .some(100),
            activeCalories: .some(20),
            hourlyCalories: [HourlyCalorieBucket(startHour: 9, caloriesBurned: 20)]
        )
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: defaults
        )

        #expect(!manager.healthAccessEnabled)
        #expect(store.authorizationRequestCount == 0)
        #expect(store.activityFetchRequests.isEmpty)

        manager.enableHealthAccess()
        #expect(manager.healthAccessEnabled)
        #expect(defaults.bool(forKey: "healthAccessEnabled"))
        #expect(store.authorizationRequestCount == 1)
        #expect(manager.todayActiveCalories == 20)

        manager.enableHealthAccess()
        #expect(store.authorizationRequestCount == 1)

        manager.disableHealthAccess()
        #expect(!manager.healthAccessEnabled)
        #expect(!defaults.bool(forKey: "healthAccessEnabled"))
        #expect(manager.todaySteps == 0)
        #expect(manager.todayDistanceMeters == nil)
        #expect(manager.todayActiveCalories == nil)
        #expect(manager.hourlyCalories.isEmpty)
        #expect(manager.dailyActivityMessage == nil)
    }

    @Test func persistedOptInDoesNotPromptDuringInitButRefreshDoes() {
        let defaults = makeTestDefaults()
        defaults.set(true, forKey: "healthAccessEnabled")
        let store = MockHealthStepStore()
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: defaults
        )

        #expect(manager.healthAccessEnabled)
        #expect(store.authorizationRequestCount == 0)

        manager.refreshIfEnabled()

        #expect(store.authorizationRequestCount == 1)
        #expect(store.activityFetchRequests.count == 4)
    }

    @Test func lateDailyResultsAfterDisableAreIgnored() {
        let store = MockHealthStepStore(deferActivityReads: true)
        let manager = HealthKitManager(
            stepStore: store,
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.enableHealthAccess()
        #expect(store.activityFetchRequests.count == 4)
        manager.disableHealthAccess()

        store.completeDailyActivity(
            at: 0,
            stepCount: 999,
            distanceMeters: 999,
            activeCalories: 999,
            hourlyCalories: [HourlyCalorieBucket(startHour: 10, caloriesBurned: 999)]
        )

        #expect(manager.todaySteps == 0)
        #expect(manager.todayDistanceMeters == nil)
        #expect(manager.todayActiveCalories == nil)
        #expect(manager.hourlyCalories.isEmpty)
        #expect(manager.dailyActivityMessage == nil)
    }

    @Test func olderDayResultsCannotOverwriteNewerDailyRefresh() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let firstDay = DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: 2026,
            month: 9,
            day: 3,
            hour: 15
        ).date!
        let secondDay = calendar.date(byAdding: .day, value: 1, to: firstDay)!
        var currentNow = firstDay
        let store = MockHealthStepStore(deferActivityReads: true)
        let manager = HealthKitManager(
            stepStore: store,
            calendar: calendar,
            now: { currentNow },
            updateScheduler: { update in update() },
            userDefaults: makeTestDefaults()
        )

        manager.fetchTodayActivity()
        currentNow = secondDay
        manager.fetchTodayActivity()

        store.completeDailyActivity(
            at: 1,
            stepCount: 2_000,
            distanceMeters: 2_000,
            activeCalories: 200,
            hourlyCalories: [HourlyCalorieBucket(startHour: 15, caloriesBurned: 200)]
        )
        store.completeDailyActivity(
            at: 0,
            stepCount: 1_000,
            distanceMeters: 1_000,
            activeCalories: 100,
            hourlyCalories: [HourlyCalorieBucket(startHour: 15, caloriesBurned: 100)]
        )

        #expect(manager.todaySteps == 2_000)
        #expect(manager.todayDistanceMeters == 2_000)
        #expect(manager.todayActiveCalories == 200)
        #expect(manager.hourlyCalories == [
            HourlyCalorieBucket(startHour: 15, caloriesBurned: 200)
        ])
    }
}

// Captures the step-query date range so tests can verify the manager asks only for today's samples.
private struct StepFetchRequest: Equatable {
    let startDate: Date
    let endDate: Date
}

private struct ActivityFetchRequest: Equatable {
    let startDate: Date
    let endDate: Date
}

private enum MockHealthKitError: Error {
    case queryFailed
}

private func makeTestDefaults() -> UserDefaults {
    let suiteName = "HealthKitManagerTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
}

// Replaces HKHealthStore in unit tests, preventing tests from depending on permissions or real device step data.
private final class MockHealthStepStore: HealthStepStore {
    var isHealthDataAvailable: Bool
    var authorizationRequestCount = 0
    var fetchRequests: [StepFetchRequest] = []
    var activityFetchRequests: [ActivityFetchRequest] = []
    var hourlyCalendars: [Calendar] = []
    private let authorizationSucceeds: Bool
    private let stepCount: Double?
    private let distanceResult: Result<Double?, Error>
    private let activeEnergyResult: Result<Double?, Error>
    private let hourlyEnergyResult: Result<[HourlyCalorieBucket], Error>
    private let deferActivityReads: Bool
    private var pendingStepCompletions: [(Result<Double?, Error>) -> Void] = []
    private var pendingDistanceCompletions: [(Result<Double?, Error>) -> Void] = []
    private var pendingActiveEnergyCompletions: [(Result<Double?, Error>) -> Void] = []
    private var pendingHourlyCompletions: [(Result<[HourlyCalorieBucket], Error>) -> Void] = []

    init(
        isHealthDataAvailable: Bool = true,
        authorizationSucceeds: Bool = true,
        stepCount: Double? = 0,
        distanceMeters: Double? = nil,
        activeCalories: Double? = nil,
        hourlyCalories: [HourlyCalorieBucket] = [],
        distanceResult: Result<Double?, Error>? = nil,
        activeEnergyResult: Result<Double?, Error>? = nil,
        hourlyEnergyResult: Result<[HourlyCalorieBucket], Error>? = nil,
        deferActivityReads: Bool = false
    ) {
        self.isHealthDataAvailable = isHealthDataAvailable
        self.authorizationSucceeds = authorizationSucceeds
        self.stepCount = stepCount
        self.distanceResult = distanceResult ?? .success(distanceMeters)
        self.activeEnergyResult = activeEnergyResult ?? .success(activeCalories)
        self.hourlyEnergyResult = hourlyEnergyResult ?? .success(hourlyCalories)
        self.deferActivityReads = deferActivityReads
    }

    func requestStepAuthorization(completion: @escaping (Bool, Error?) -> Void) {
        authorizationRequestCount += 1
        completion(authorizationSucceeds, nil)
    }

    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double?) -> Void) {
        fetchRequests.append(StepFetchRequest(startDate: startDate, endDate: endDate))
        completion(stepCount)
    }

    func fetchDailyStepCount(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        fetchRequests.append(StepFetchRequest(startDate: startDate, endDate: endDate))
        activityFetchRequests.append(ActivityFetchRequest(startDate: startDate, endDate: endDate))
        let result = Result<Double?, Error>.success(stepCount)
        if deferActivityReads {
            pendingStepCompletions.append(completion)
        } else {
            completion(result)
        }
    }

    func fetchDistanceWalkingRunning(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        activityFetchRequests.append(ActivityFetchRequest(startDate: startDate, endDate: endDate))
        if deferActivityReads {
            pendingDistanceCompletions.append(completion)
        } else {
            completion(distanceResult)
        }
    }

    func fetchActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        activityFetchRequests.append(ActivityFetchRequest(startDate: startDate, endDate: endDate))
        if deferActivityReads {
            pendingActiveEnergyCompletions.append(completion)
        } else {
            completion(activeEnergyResult)
        }
    }

    func fetchHourlyActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        calendar: Calendar,
        completion: @escaping (Result<[HourlyCalorieBucket], Error>) -> Void
    ) {
        activityFetchRequests.append(ActivityFetchRequest(startDate: startDate, endDate: endDate))
        hourlyCalendars.append(calendar)
        if deferActivityReads {
            pendingHourlyCompletions.append(completion)
        } else {
            completion(hourlyEnergyResult)
        }
    }

    func completeDailyActivity(
        at index: Int,
        stepCount: Double?,
        distanceMeters: Double?,
        activeCalories: Double?,
        hourlyCalories: [HourlyCalorieBucket]
    ) {
        let stepCompletion = pendingStepCompletions.remove(at: index)
        let distanceCompletion = pendingDistanceCompletions.remove(at: index)
        let activeEnergyCompletion = pendingActiveEnergyCompletions.remove(at: index)
        let hourlyCompletion = pendingHourlyCompletions.remove(at: index)
        stepCompletion(.success(stepCount))
        distanceCompletion(.success(distanceMeters))
        activeEnergyCompletion(.success(activeCalories))
        hourlyCompletion(.success(hourlyCalories))
    }
}
