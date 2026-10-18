import Foundation
import HealthKit
import Combine

// Defines the HealthKit operations HealthKitManager needs so tests can supply a mock store instead of real device data.
protocol HealthStepStore {
    var isHealthDataAvailable: Bool { get }

    func requestStepAuthorization(completion: @escaping (Bool, Error?) -> Void)
    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double?) -> Void)

    // These result-based methods keep an empty HealthKit result separate from a
    // query error. The default implementations preserve compatibility with
    // small step-only test doubles and older callers of this protocol.
    func fetchDailyStepCount(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    )
    func fetchDistanceWalkingRunning(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    )
    func fetchActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    )
    func fetchHourlyActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        calendar: Calendar,
        completion: @escaping (Result<[HourlyCalorieBucket], Error>) -> Void
    )
}

extension HealthStepStore {
    func fetchDailyStepCount(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        fetchStepCount(from: startDate, to: endDate) { completion(.success($0)) }
    }

    func fetchDistanceWalkingRunning(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        completion(.success(nil))
    }

    func fetchActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        completion(.success(nil))
    }

    func fetchHourlyActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        calendar: Calendar,
        completion: @escaping (Result<[HourlyCalorieBucket], Error>) -> Void
    ) {
        completion(.success([]))
    }
}

// Wraps HKHealthStore so production code still uses HealthKit while HealthKitManager depends on a mockable boundary.
final class HealthKitStepStore: HealthStepStore {
    private let healthStore = HKHealthStore()

    private enum QueryError: Error {
        case quantityTypeUnavailable(HKQuantityTypeIdentifier)
    }

    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestStepAuthorization(completion: @escaping (Bool, Error?) -> Void) {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let distanceType = HKQuantityType.quantityType(forIdentifier: .distanceWalkingRunning),
              let activeEnergyType = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else {
            completion(false, nil)
            return
        }

        let typesToRead: Set<HKObjectType> = [stepType, distanceType, activeEnergyType]
        healthStore.requestAuthorization(toShare: nil, read: typesToRead) { success, error in
            Task { @MainActor in completion(success, error) }
        }
    }

    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double?) -> Void) {
        fetchDailyStepCount(from: startDate, to: endDate) { result in
            switch result {
            case .success(let count): completion(count ?? 0)
            case .failure: completion(nil)
            }
        }
    }

    func fetchDailyStepCount(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        fetchCumulativeQuantity(
            identifier: .stepCount,
            unit: .count(),
            from: startDate,
            to: endDate,
            completion: completion
        )
    }

    func fetchDistanceWalkingRunning(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        fetchCumulativeQuantity(
            identifier: .distanceWalkingRunning,
            unit: .meter(),
            from: startDate,
            to: endDate,
            completion: completion
        )
    }

    func fetchActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        fetchCumulativeQuantity(
            identifier: .activeEnergyBurned,
            unit: .kilocalorie(),
            from: startDate,
            to: endDate,
            completion: completion
        )
    }

    func fetchHourlyActiveEnergy(
        from startDate: Date,
        to endDate: Date,
        calendar: Calendar,
        completion: @escaping (Result<[HourlyCalorieBucket], Error>) -> Void
    ) {
        guard let activeEnergyType = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else {
            completeOnMain(.failure(QueryError.quantityTypeUnavailable(.activeEnergyBurned)), completion: completion)
            return
        }

        let predicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: endDate,
            options: [.strictStartDate, .strictEndDate]
        )
        let query = HKStatisticsCollectionQuery(
            quantityType: activeEnergyType,
            quantitySamplePredicate: predicate,
            options: .cumulativeSum,
            anchorDate: startDate,
            intervalComponents: DateComponents(hour: 1)
        )
        query.initialResultsHandler = { [weak self] _, collection, error in
            if let error {
                self?.completeOnMain(.failure(error), completion: completion)
                return
            }

            var caloriesByHour: [Int: Double] = [:]
            collection?.enumerateStatistics(from: startDate, to: endDate) { statistics, _ in
                guard let quantity = statistics.sumQuantity() else { return }
                let calories = quantity.doubleValue(for: .kilocalorie())
                guard calories.isFinite, calories >= 0 else { return }

                let hour = calendar.component(.hour, from: statistics.startDate)
                caloriesByHour[hour, default: 0] += calories
            }

            let buckets = caloriesByHour.keys.sorted().compactMap { hour -> HourlyCalorieBucket? in
                guard let calories = caloriesByHour[hour], calories.isFinite, calories >= 0 else { return nil }
                return HourlyCalorieBucket(startHour: hour, caloriesBurned: calories)
            }
            self?.completeOnMain(.success(buckets), completion: completion)
        }

        healthStore.execute(query)
    }

    private func fetchCumulativeQuantity(
        identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        from startDate: Date,
        to endDate: Date,
        completion: @escaping (Result<Double?, Error>) -> Void
    ) {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            completeOnMain(.failure(QueryError.quantityTypeUnavailable(identifier)), completion: completion)
            return
        }

        let predicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: endDate,
            options: [.strictStartDate, .strictEndDate]
        )
        let query = HKStatisticsQuery(
            quantityType: quantityType,
            quantitySamplePredicate: predicate,
            options: .cumulativeSum
        ) { [weak self] _, result, error in
            if let error {
                self?.completeOnMain(.failure(error), completion: completion)
                return
            }

            let value = result?.sumQuantity()?.doubleValue(for: unit)
            self?.completeOnMain(.success(value), completion: completion)
        }

        healthStore.execute(query)
    }

    private func completeOnMain<T>(
        _ result: Result<T, Error>,
        completion: @escaping (Result<T, Error>) -> Void
    ) {
        Task { @MainActor in completion(result) }
    }
}

private extension Result {
    var hasError: Bool {
        if case .failure = self { return true }
        return false
    }
}

private struct DailyActivitySnapshot {
    let stepCount: Result<Double?, Error>
    let distanceMeters: Result<Double?, Error>
    let activeCalories: Result<Double?, Error>
    let hourlyCalories: Result<[HourlyCalorieBucket], Error>
}

private final class DailyActivityAccumulator {
    private let lock = NSLock()
    private var remainingResults = 4
    private var didFinish = false
    private var stepCount: Result<Double?, Error>?
    private var distanceMeters: Result<Double?, Error>?
    private var activeCalories: Result<Double?, Error>?
    private var hourlyCalories: Result<[HourlyCalorieBucket], Error>?

    func recordStepCount(_ result: Result<Double?, Error>) -> DailyActivitySnapshot? {
        record {
            stepCount = result
        }
    }

    func recordDistance(_ result: Result<Double?, Error>) -> DailyActivitySnapshot? {
        record {
            distanceMeters = result
        }
    }

    func recordActiveCalories(_ result: Result<Double?, Error>) -> DailyActivitySnapshot? {
        record {
            activeCalories = result
        }
    }

    func recordHourlyCalories(_ result: Result<[HourlyCalorieBucket], Error>) -> DailyActivitySnapshot? {
        record {
            hourlyCalories = result
        }
    }

    private func record(_ update: () -> Void) -> DailyActivitySnapshot? {
        lock.lock()
        defer { lock.unlock() }

        guard !didFinish else { return nil }
        update()
        remainingResults -= 1
        guard remainingResults == 0 else { return nil }
        didFinish = true

        guard let stepCount, let distanceMeters, let activeCalories, let hourlyCalories else {
            return nil
        }
        return DailyActivitySnapshot(
            stepCount: stepCount,
            distanceMeters: distanceMeters,
            activeCalories: activeCalories,
            hourlyCalories: hourlyCalories
        )
    }
}

class HealthKitManager: ObservableObject {
    static let noActiveEnergyDataMessage = "No active energy data available"
    static let activityDataUnavailableMessage = "Unable to load activity data"

    @Published var todaySteps: Double = 0
    @Published var todayDistanceMeters: Double?
    @Published var todayActiveCalories: Double?
    @Published var hourlyCalories: [HourlyCalorieBucket] = []
    @Published var dailyActivityMessage: String?
    @Published private(set) var healthAccessEnabled: Bool

    private static let healthAccessEnabledKey = "healthAccessEnabled"
    private let stepStore: HealthStepStore
    private let calendar: Calendar
    private let now: () -> Date
    private let updateScheduler: (@escaping () -> Void) -> Void
    private let userDefaults: UserDefaults
    private var hasRequestedAuthorization = false
    private var lifecycleGeneration = 0
    private var activityRequestID = 0

    // Injects the store, clock, scheduler, and defaults so tests can verify
    // HealthKit behavior without real device data or persistent test state.
    init(
        stepStore: HealthStepStore = HealthKitStepStore(),
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init,
        updateScheduler: @escaping (@escaping () -> Void) -> Void = { update in
            DispatchQueue.main.async(execute: update)
        },
        userDefaults: UserDefaults = .standard
    ) {
        self.stepStore = stepStore
        self.calendar = calendar
        self.now = now
        self.updateScheduler = updateScheduler
        self.userDefaults = userDefaults
        self._healthAccessEnabled = Published(initialValue: userDefaults.bool(forKey: Self.healthAccessEnabledKey))
    }

    /// Enables the user's HealthKit opt-in and makes the first authorization request.
    func enableHealthAccess() {
        setHealthAccessEnabled(true)
    }

    /// Disables local HealthKit reads and clears displayed values. HealthKit data
    /// and previously exported workouts remain untouched.
    func disableHealthAccess() {
        setHealthAccessEnabled(false)
    }

    /// Persists the local opt-in preference. Re-enabling after a disable starts a
    /// fresh authorization lifecycle, while repeated enables do not prompt again.
    func setHealthAccessEnabled(_ enabled: Bool) {
        if enabled {
            let wasEnabled = healthAccessEnabled
            userDefaults.set(true, forKey: Self.healthAccessEnabledKey)
            healthAccessEnabled = true
            if !wasEnabled {
                requestAuthorizationIfNeeded()
            }
            return
        }

        userDefaults.set(false, forKey: Self.healthAccessEnabledKey)
        healthAccessEnabled = false
        hasRequestedAuthorization = false
        lifecycleGeneration &+= 1
        activityRequestID &+= 1
        clearDisplayedActivity()
    }

    /// Retained for existing callers and tests. The direct call is itself an
    /// explicit opt-in, so it records the preference before requesting access.
    func requestAuthorization() {
        if !healthAccessEnabled {
            userDefaults.set(true, forKey: Self.healthAccessEnabledKey)
            healthAccessEnabled = true
        }
        requestAuthorizationIfNeeded()
    }

    /// Refreshes access and today's values after the app returns to the
    /// foreground, but never starts a read when the user has not opted in.
    func refreshIfEnabled() {
        guard healthAccessEnabled, stepStore.isHealthDataAvailable else { return }
        if hasRequestedAuthorization {
            fetchTodayActivity()
        } else {
            requestAuthorizationIfNeeded()
        }
    }

    private func requestAuthorizationIfNeeded() {
        guard stepStore.isHealthDataAvailable, !hasRequestedAuthorization else { return }
        hasRequestedAuthorization = true
        let generation = lifecycleGeneration

        stepStore.requestStepAuthorization { [weak self] success, _ in
            guard let self else { return }
            self.updateScheduler { [weak self] in
                guard let self,
                      self.healthAccessEnabled,
                      self.lifecycleGeneration == generation else { return }

                if success {
                    self.fetchTodayActivity()
                } else {
                    // HealthKit does not expose read authorization as a reliable
                    // app-readable state. Keep this indistinguishable from an
                    // empty read rather than reporting a denial.
                    self.hasRequestedAuthorization = false
                    self.todayDistanceMeters = nil
                    self.todayActiveCalories = nil
                    self.hourlyCalories = []
                    self.dailyActivityMessage = Self.noActiveEnergyDataMessage
                }
            }
        }
    }

    func fetchTodayActivity() {
        let endDate = now()
        let startOfDay = calendar.startOfDay(for: endDate)
        let requestID = nextActivityRequestID()
        let generation = lifecycleGeneration
        let accumulator = DailyActivityAccumulator()

        stepStore.fetchDailyStepCount(from: startOfDay, to: endDate) { [weak self] result in
            guard let self, let snapshot = accumulator.recordStepCount(result) else { return }
            self.scheduleDailyActivityPublication(
                snapshot,
                requestID: requestID,
                generation: generation,
                startOfDay: startOfDay
            )
        }
        stepStore.fetchDistanceWalkingRunning(from: startOfDay, to: endDate) { [weak self] result in
            guard let self, let snapshot = accumulator.recordDistance(result) else { return }
            self.scheduleDailyActivityPublication(
                snapshot,
                requestID: requestID,
                generation: generation,
                startOfDay: startOfDay
            )
        }
        stepStore.fetchActiveEnergy(from: startOfDay, to: endDate) { [weak self] result in
            guard let self, let snapshot = accumulator.recordActiveCalories(result) else { return }
            self.scheduleDailyActivityPublication(
                snapshot,
                requestID: requestID,
                generation: generation,
                startOfDay: startOfDay
            )
        }
        stepStore.fetchHourlyActiveEnergy(
            from: startOfDay,
            to: endDate,
            calendar: calendar
        ) { [weak self] result in
            guard let self, let snapshot = accumulator.recordHourlyCalories(result) else { return }
            self.scheduleDailyActivityPublication(
                snapshot,
                requestID: requestID,
                generation: generation,
                startOfDay: startOfDay
            )
        }
    }

    private func scheduleDailyActivityPublication(
        _ snapshot: DailyActivitySnapshot,
        requestID: Int,
        generation: Int,
        startOfDay: Date
    ) {
        updateScheduler { [weak self] in
            guard let self,
                  self.activityRequestID == requestID,
                  self.lifecycleGeneration == generation,
                  self.calendar.startOfDay(for: self.now()) == startOfDay else { return }
            self.publish(snapshot)
        }
    }

    private func publish(_ snapshot: DailyActivitySnapshot) {
        if case .success(let steps) = snapshot.stepCount {
            todaySteps = steps.map { $0.isFinite ? max(0, $0) : 0 } ?? 0
        }

        todayDistanceMeters = normalizedValue(from: snapshot.distanceMeters)
        todayActiveCalories = normalizedValue(from: snapshot.activeCalories)
        hourlyCalories = normalizedBuckets(from: snapshot.hourlyCalories)

        let hasError = [
            snapshot.stepCount.hasError,
            snapshot.distanceMeters.hasError,
            snapshot.activeCalories.hasError,
            snapshot.hourlyCalories.hasError
        ].contains(true)
        if hasError {
            dailyActivityMessage = Self.activityDataUnavailableMessage
        } else if hourlyCalories.isEmpty {
            dailyActivityMessage = Self.noActiveEnergyDataMessage
        } else {
            dailyActivityMessage = nil
        }
    }

    private func normalizedValue(from result: Result<Double?, Error>) -> Double? {
        guard case .success(let value) = result,
              let value,
              value.isFinite,
              value >= 0 else { return nil }
        return value
    }

    private func normalizedBuckets(
        from result: Result<[HourlyCalorieBucket], Error>
    ) -> [HourlyCalorieBucket] {
        guard case .success(let buckets) = result else { return [] }

        // Aggregate by local hour so a repeated fallback hour remains a stable
        // chart identity, while a skipped spring-forward hour stays absent.
        var caloriesByHour: [Int: Double] = [:]
        for bucket in buckets where (0..<24).contains(bucket.startHour) {
            guard bucket.caloriesBurned.isFinite, bucket.caloriesBurned >= 0 else { continue }
            caloriesByHour[bucket.startHour, default: 0] += bucket.caloriesBurned
        }

        return caloriesByHour.keys.sorted().compactMap { hour in
            guard let calories = caloriesByHour[hour], calories.isFinite, calories >= 0 else { return nil }
            return HourlyCalorieBucket(startHour: hour, caloriesBurned: calories)
        }
    }

    private func nextActivityRequestID() -> Int {
        activityRequestID &+= 1
        return activityRequestID
    }

    private func clearDisplayedActivity() {
        todaySteps = 0
        todayDistanceMeters = nil
        todayActiveCalories = nil
        hourlyCalories = []
        dailyActivityMessage = nil
    }

    // Legacy step-only refresh retained for existing callers and tests.
    func fetchTodaySteps() {
        let endDate = now()
        let startOfDay = calendar.startOfDay(for: endDate)
        let requestID = nextActivityRequestID()
        let generation = lifecycleGeneration

        stepStore.fetchStepCount(from: startOfDay, to: endDate) { [weak self] steps in
            guard let self else { return }
            self.updateScheduler {
                guard self.activityRequestID == requestID,
                      self.lifecycleGeneration == generation,
                      self.calendar.startOfDay(for: self.now()) == startOfDay else { return }
                if let steps, steps.isFinite { self.todaySteps = max(0, steps) }
            }
        }
    }

    /// Reads the HealthKit total for one workout window without changing the
    /// dashboard's todaySteps value. The live session normally uses
    /// CMPedometer; this query supplies a HealthKit fallback and the final
    /// reconciliation value, including steps that may arrive from Apple Watch.
    func fetchSessionSteps(from startDate: Date, to endDate: Date) async -> Int? {
        guard stepStore.isHealthDataAvailable, endDate > startDate else { return nil }

        let steps = await withCheckedContinuation { continuation in
            stepStore.fetchStepCount(from: startDate, to: endDate) { steps in
                continuation.resume(returning: steps)
            }
        }
        guard let steps, steps.isFinite, steps >= 0, steps < Double(Int.max) else { return nil }
        return Int(steps.rounded(.down))
    }

    #if DEBUG
    // Lets debug builds override step totals manually so UI testing does not depend on HealthKit data.
    func overrideTodayStepsForDebug(_ steps: Double) {
        todaySteps = steps.isFinite ? max(0, steps) : 0
    }
    #endif
}
