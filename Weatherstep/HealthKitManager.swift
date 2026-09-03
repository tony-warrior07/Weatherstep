import Foundation
import HealthKit
import Combine

// Defines the HealthKit operations HealthKitManager needs so tests can supply a mock store instead of real device data.
protocol HealthStepStore {
    var isHealthDataAvailable: Bool { get }

    func requestStepAuthorization(completion: @escaping (Bool, Error?) -> Void)
    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double) -> Void)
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
        healthStore.requestAuthorization(toShare: nil, read: typesToRead, completion: completion)
    }

    func fetchStepCount(from startDate: Date, to endDate: Date, completion: @escaping (Double) -> Void) {
        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount) else {
            completion(0)
            return
        }

        let predicate = HKQuery.predicateForSamples(withStart: startDate, end: endDate, options: .strictStartDate)
        let query = HKStatisticsQuery(quantityType: stepType, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, result, _ in
            completion(result?.sumQuantity()?.doubleValue(for: .count()) ?? 0)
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
        guard stepStore.isHealthDataAvailable else { return }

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
                self.todaySteps = steps
            }
        }
    }

    #if DEBUG
    // Lets debug builds override step totals manually so UI testing does not depend on walking or seeded HealthKit data.
    func overrideTodayStepsForDebug(_ steps: Double) {
        todaySteps = max(0, steps)
    }
    #endif
}
