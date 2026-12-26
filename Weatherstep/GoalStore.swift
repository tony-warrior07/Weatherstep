import Foundation
import Combine

/// Persists daily and workout goals so they survive app restarts.
final class GoalStore: ObservableObject {
    @Published var dailyCalorieGoal: Double {
        didSet { UserDefaults.standard.set(dailyCalorieGoal, forKey: "goal.calories") }
    }
    
    init() {
        self.dailyCalorieGoal = UserDefaults.standard.double(forKey: "goal.calories")
        if self.dailyCalorieGoal == 0 {
            self.dailyCalorieGoal = 500 // Default goal
        }
    }
}

