import Foundation
import HealthKit
import Combine

// Defines the HealthKit operations HealthKitManager needs so tests can supply a mock store instead of real device data.
protocol HealthStepStore {
    var isHealthDataAvailable: Bool { get }

    func requestStepAuthorization(completion: @escaping (Bool, Error?) -> Void)
    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double?) -> Void)
}

// Wraps HKHealthStore so production code still uses HealthKit while HealthKitManager depends on a mockable boundary.
final class HealthKitStepStore: HealthStepStore {
    private let healthStore = HKHealthStore()

    var isHealthDataAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    func requestStepAuthorization(completion: @escaping (Bool, Error?) -> Void) {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) else {
            completion(false, nil)
            return
        }

        let typesToRead: Set<HKObjectType> = [stepType]
        healthStore.requestAuthorization(toShare: nil, read: typesToRead) { success, error in
            Task { @MainActor in completion(success, error) }
        }
    }

    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double?) -> Void) {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) else {
            completion(nil)
            return
        }

        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: [.strictStartDate, .strictEndDate])
        let query = HKStatisticsQuery(quantityType: stepType, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, result, error in
            let count = error == nil ? (result?.sumQuantity()?.doubleValue(for: .count()) ?? 0) : nil
            Task { @MainActor in completion(count) }
        }

        healthStore.execute(query)
    }
}

class HealthKitManager: ObservableObject {
    @Published var todaySteps: Double = 0
    private let stepStore: HealthStepStore
    private let calendar: Calendar
    private let now: () -> Date
    private let updateScheduler: (@escaping () -> Void) -> Void
    private var hasRequestedAuthorization = false

    // Injects the store, clock, and update scheduler so unit tests can verify step-fetching without HealthKit or the main queue.
    init(
        stepStore: HealthStepStore = HealthKitStepStore(),
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init,
        updateScheduler: @escaping (@escaping () -> Void) -> Void = { update in
            DispatchQueue.main.async(execute: update)
        }
    ) {
        self.stepStore = stepStore
        self.calendar = calendar
        self.now = now
        self.updateScheduler = updateScheduler
    }

    func requestAuthorization() {
        guard stepStore.isHealthDataAvailable, !hasRequestedAuthorization else { return }
        hasRequestedAuthorization = true

        stepStore.requestStepAuthorization { success, error in
            if success {
                self.updateScheduler {
                    self.fetchTodaySteps()
                }
            } else if let error = error {
                print("HealthKit authorization failed: \(error.localizedDescription)")
            }
        }
    }

    func fetchTodaySteps() {
        let endDate = now()
        let startOfDay = calendar.startOfDay(for: endDate)

        stepStore.fetchStepCount(from: startOfDay, to: endDate) { steps in
            self.updateScheduler {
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
