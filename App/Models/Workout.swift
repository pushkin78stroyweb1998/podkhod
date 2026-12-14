import Foundation

struct SetLog: Codable, Hashable {
    var weight: String = ""
    var reps: String = ""
    var duration: TimeInterval?
    var done: Bool = false

    var weightValue: Double? {
        Double(weight.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }

    var repsValue: Int? { Int(reps.trimmingCharacters(in: .whitespaces)) }

    var volume: Double { (weightValue ?? 0) * Double(repsValue ?? 0) }
}

struct SetRef: Codable, Hashable {
    var exerciseID: String
    var index: Int
}

enum Phase: Codable, Equatable {
    /// Ждём нажатия «Старт подхода».
    case ready
    /// Идёт подход.
    case working(since: Date)
    /// Подход остановлен, можно начать отдых.
    case stopped(restTarget: Int)
    /// Идёт отдых с обратным отсчётом.
    case resting(since: Date, until: Date)
}

struct Session: Codable {
    var dayID: String
    var startedAt: Date?
    var logs: [String: [SetLog]] = [:]
    var current: SetRef?
    var phase: Phase = .ready
    var restTotal: TimeInterval = 0
}

struct PersonalRecord: Codable, Hashable, Identifiable {
    var exerciseID: String
    var name: String
    var weight: Double
    var reps: Int
    var previous: Double?

    var id: String { exerciseID }
}

struct WorkoutRecord: Codable, Identifiable, Hashable {
    var id = UUID()
    var dayID: String
    var date: Date
    var duration: TimeInterval
    var restTotal: TimeInterval
    var plannedSets: Int
    var logs: [String: [SetLog]]
    var prs: [PersonalRecord]

    var doneSets: Int { logs.values.reduce(0) { $0 + $1.filter(\.done).count } }

    var tonnage: Double {
        logs.values.reduce(0) { acc, sets in acc + sets.filter(\.done).reduce(0) { $0 + $1.volume } }
    }
}

struct ExerciseOverride: Codable, Hashable {
    var sets: Int?
    var reps: String?
    var rest: Int?
}

struct PersistedState: Codable {
    var active: Session?
    var history: [WorkoutRecord] = []
    var overrides: [String: ExerciseOverride] = [:]
}
