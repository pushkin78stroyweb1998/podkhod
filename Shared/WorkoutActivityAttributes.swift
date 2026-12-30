import ActivityKit
import Foundation

/// Live Activity: экран блокировки и Dynamic Island во время тренировки.
struct WorkoutActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        /// "work" — идёт подход, "rest" — отдых, "ready" — ожидание старта.
        var phase: String
        var exercise: String
        var detail: String
        var start: Date
        var end: Date?
        var progress: Double
        var revision: UUID?
        var screen: String?
        var actions: [String]?
        var cardio: Bool?
        var palette: String?
        var day: String?
    }

    var dayTitle: String
    var themeID: String
}