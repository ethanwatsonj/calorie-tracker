import Foundation
import SwiftData
import WidgetKit

@Model
final class FoodEntry {
    var name: String = ""
    var calories: Int = 0
    var date: Date = Date()

    init(name: String, calories: Int, date: Date = Date()) {
        self.name = name
        self.calories = calories
        self.date = date
    }
}

@Model
final class SavedFood {
    var name: String = ""
    var calories: Int = 0

    init(name: String, calories: Int) {
        self.name = name
        self.calories = calories
    }
}

@Model
final class UserSettings {
    var dailyGoal: Int = 1900
    var maintenanceCalories: Int = 2400
    var weeklyLossRate: Double = 1.0
    var currentWeight: Double = 0
    var goalWeight: Double = 0

    var computedDailyGoal: Int {
        maintenanceCalories - Int(weeklyLossRate * 500)
    }

    init(maintenanceCalories: Int = 2400, weeklyLossRate: Double = 1.0, currentWeight: Double = 0, goalWeight: Double = 0) {
        self.maintenanceCalories = maintenanceCalories
        self.weeklyLossRate = weeklyLossRate
        self.currentWeight = currentWeight
        self.goalWeight = goalWeight
        self.dailyGoal = maintenanceCalories - Int(weeklyLossRate * 500)
    }
}

@Model
final class WeightEntry {
    var weight: Double = 0
    var date: Date = Date()

    init(weight: Double, date: Date = Date()) {
        self.weight = weight
        self.date = date
    }
}

// MARK: - Widget Data

enum WidgetDataManager {
    static let suiteName = "group.ewew.design.Calorie-Tracker"

    static func update(consumed: Int, goal: Int) {
        let defaults = UserDefaults(suiteName: suiteName)
        defaults?.set(consumed, forKey: "todayCalories")
        defaults?.set(goal, forKey: "dailyGoal")
        WidgetCenter.shared.reloadAllTimelines()
        AppIconProgressManager.update(consumed: consumed, goal: goal)
    }
}

// MARK: - Data Migration from UserDefaults

enum DataMigration {
    private struct LegacyFoodEntry: Codable {
        let id: UUID
        var name: String
        var calories: Int
        var date: Date
    }

    private struct LegacySavedFood: Codable {
        let id: UUID
        var name: String
        var calories: Int
    }

    static func migrateIfNeeded(to context: ModelContext) {
        let alreadyMigrated = UserDefaults.standard.bool(forKey: "swiftDataMigrationComplete")
        guard !alreadyMigrated else { return }

        if let data = UserDefaults.standard.data(forKey: "calorieEntries"),
           let entries = try? JSONDecoder().decode([LegacyFoodEntry].self, from: data) {
            for entry in entries {
                context.insert(FoodEntry(name: entry.name, calories: entry.calories, date: entry.date))
            }
        }

        if let data = UserDefaults.standard.data(forKey: "savedFoods"),
           let foods = try? JSONDecoder().decode([LegacySavedFood].self, from: data) {
            for food in foods {
                context.insert(SavedFood(name: food.name, calories: food.calories))
            }
        }

        let goal = UserDefaults.standard.integer(forKey: "dailyGoal")
        if goal > 0 {
            let settings = UserSettings(maintenanceCalories: goal + 500)
            settings.dailyGoal = goal
            context.insert(settings)
        }

        try? context.save()

        UserDefaults.standard.set(true, forKey: "swiftDataMigrationComplete")
        UserDefaults.standard.removeObject(forKey: "calorieEntries")
        UserDefaults.standard.removeObject(forKey: "savedFoods")
        UserDefaults.standard.removeObject(forKey: "dailyGoal")
    }
}
