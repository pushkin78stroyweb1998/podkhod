import Foundation

struct SetLog: Codable, Hashable {
    var weight: String = ""
    var reps: String = ""
    var duration: TimeInterval?
    var done: Bool = false
    var repsSuggested: Bool?
    var cardio: CardioMetrics?

    var weightValue: Double? {
        guard let value = Double(weight.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)),
              (0...10000).contains(value) else { return nil }
        return value
    }

    var repsValue: Int? {
        guard let value = Int(reps.trimmingCharacters(in: .whitespaces)), (0...10000).contains(value) else { return nil }
        return value
    }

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
    var pausedAt: Date?
    var pauseTotal: TimeInterval?
    var localItems: [PlanItem]?
    var skipped: [String]?
    var revision: UUID?
    var confirming: Bool?
    var lastRestEnd: Date?

}

struct PersonalRecord: Codable, Hashable, Identifiable {
    var exerciseID: String
    var name: String
    var weight: Double
    var reps: Int
    var previous: Double?

    var id: String { exerciseID }
}

/// Данные Apple Watch / «Здоровья» за время тренировки.
struct HealthStats: Codable, Hashable {
    var avgHeartRate: Double?
    var maxHeartRate: Double?
    var minHeartRate: Double?
    var activeCalories: Double?
    /// Длительность тренировки на часах (если найдена тренировка Apple Watch).
    var watchDuration: TimeInterval?
    /// Название активности на часах, например «Силовая тренировка».
    var watchActivity: String?
    /// true — данные взяты из тренировки Apple Watch; false — из замеров «Здоровья» за то же время.
    var fromWatchWorkout: Bool
    /// Откуда данные: nil — «Здоровье» напрямую, "shortcut" — через «Команды», "manual" — введено вручную.
    var source: String? = nil

    var isEmpty: Bool { avgHeartRate == nil && activeCalories == nil && watchDuration == nil }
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
    /// Название и буква дня на момент тренировки (день могут переименовать или удалить).
    var dayTitle: String?
    var dayLetter: String?
    /// Пульс и калории с Apple Watch; nil — ещё не получены.
    var health: HealthStats?
    /// Когда последний раз искали данные в «Здоровье».
    var healthCheckedAt: Date?

    init(dayID: String, date: Date, duration: TimeInterval, restTotal: TimeInterval, plannedSets: Int,
         logs: [String: [SetLog]], prs: [PersonalRecord], dayTitle: String? = nil, dayLetter: String? = nil,
         health: HealthStats? = nil) {
        self.dayID = dayID
        self.date = date
        self.duration = duration
        self.restTotal = restTotal
        self.plannedSets = plannedSets
        self.logs = logs
        self.prs = prs
        self.dayTitle = dayTitle
        self.dayLetter = dayLetter
        self.health = health
    }

    var actualEnd: Date?
    var end: Date { actualEnd ?? date.addingTimeInterval(duration) }

    var hasCardio: Bool { logs.contains { CardioKind(rawValue: $0.key) != nil && $0.value.contains(where: \.done) } }
    var cardioDuration: TimeInterval {
        logs.reduce(0.0) { total, pair in
            guard CardioKind(rawValue: pair.key) != nil else { return total }
            return total + pair.value.filter(\.done).compactMap(\.duration).reduce(0, +)
        }
    }

    var doneSets: Int { logs.values.reduce(0) { $0 + $1.filter(\.done).count } }

    var tonnage: Double {
        logs.filter { CardioKind(rawValue: $0.key) == nil }.values.reduce(0) { acc, sets in acc + sets.filter(\.done).reduce(0) { $0 + $1.volume } }
    }
}

struct ExerciseOverride: Codable, Hashable {
    var sets: Int?
    var reps: String?
    var rest: Int?
}

struct PersistedState: Codable {
    var measurements: [BodyEntry] = []
    var custom: [LibraryExercise] = []
    var active: Session?
    var history: [WorkoutRecord] = []
    /// Устаревшие правки программы версии 1.0; при загрузке переносятся в `plan`.
    var overrides: [String: ExerciseOverride] = [:]
    /// Программа пользователя; nil — программа по умолчанию.
    var plan: Plan?

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        custom = try c.decodeIfPresent([LibraryExercise].self, forKey: .custom) ?? []
        measurements = try c.decodeIfPresent([BodyEntry].self, forKey: .measurements) ?? []
        active = try c.decodeIfPresent(Session.self, forKey: .active)
        history = try c.decodeIfPresent([WorkoutRecord].self, forKey: .history) ?? []
        overrides = try c.decodeIfPresent([String: ExerciseOverride].self, forKey: .overrides) ?? [:]
        plan = try c.decodeIfPresent(Plan.self, forKey: .plan)
    }
}