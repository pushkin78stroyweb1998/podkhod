import Foundation

/// Нормализованный подход для аналитики. `repsWereEntered` истинно только для явно введённых повторов.
struct TrendSet: Hashable {
    var weight: Double?
    var reps: Int?
    var isDone: Bool
    var repsWereEntered: Bool

    init(weight: Double? = nil, reps: Int? = nil, isDone: Bool = false, repsWereEntered: Bool = false) {
        self.weight = weight
        self.reps = reps
        self.isDone = isDone
        self.repsWereEntered = repsWereEntered
    }

    init(_ log: SetLog) {
        self.init(
            weight: log.weightValue,
            reps: log.repsValue,
            isDone: log.done,
            repsWereEntered: log.repsSuggested == false
        )
    }

    var tonnage: Double {
        guard isDone, let weight, let reps, weight > 0, reps > 0 else { return 0 }
        return weight * Double(reps)
    }
}

/// Снимок завершённой тренировки, не зависящий от SwiftUI и стора.
struct TrendSession: Identifiable, Hashable {
    var id: UUID
    var dayID: String
    var date: Date
    var duration: TimeInterval
    var sets: [String: [TrendSet]]

    init(id: UUID = UUID(), dayID: String, date: Date, duration: TimeInterval, sets: [String: [TrendSet]]) {
        self.id = id
        self.dayID = dayID
        self.date = date
        self.duration = duration
        self.sets = sets
    }

    init(_ record: WorkoutRecord) {
        self.init(
            id: record.id,
            dayID: record.dayID,
            date: record.date,
            duration: record.duration,
            sets: record.logs.filter { CardioKind(rawValue: $0.key) == nil }.mapValues { $0.map(TrendSet.init) }
        )
    }

    var tonnage: Double {
        sets.values.flatMap { $0 }.reduce(0) { $0 + $1.tonnage }
    }

    var doneSets: Int {
        sets.values.reduce(0) { $0 + $1.filter(\.isDone).count }
    }
}

struct TrendExercise: Identifiable, Hashable {
    var id: String
    var name: String
    var primary: [String]
    var secondary: [String]

    init(id: String, name: String, primary: [String], secondary: [String]) {
        self.id = id
        self.name = name
        self.primary = primary
        self.secondary = secondary
    }

    init(_ exercise: LibraryExercise) {
        self.init(id: exercise.id, name: exercise.name, primary: exercise.primary, secondary: exercise.secondary)
    }
}

struct TrendWeightPoint: Identifiable, Hashable {
    var date: Date
    var weight: Double

    var id: Date { date }
}

enum TrendPeriod: String, CaseIterable, Hashable {
    case week
    case month

    var component: Calendar.Component {
        switch self {
        case .week: .weekOfYear
        case .month: .month
        }
    }
}

struct TrendTonnageBucket: Identifiable, Hashable {
    var start: Date
    var tonnage: Double

    var id: Date { start }
}

struct TrendAttendanceDay: Identifiable, Hashable {
    var date: Date
    var visits: Int

    var id: Date { date }
}

struct TrendWorkoutComparison: Hashable {
    var current: TrendSession
    var previous: TrendSession
    var tonnageDelta: Double
    var durationDelta: TimeInterval
    var doneSetsDelta: Int
}

struct TrendMuscleLoad: Identifiable, Hashable {
    var key: String
    var effectiveSets: Double

    var id: String { key }
}

struct TrendWeightRecommendation: Hashable {
    var exerciseID: String
    var currentWeight: Double
    var suggestedWeight: Double
    var targetReps: Int
    var sessions: Int
}

/// Чистые расчёты аналитики: их можно проверять на истории без UI и стора.
enum TrendAnalytics {
    static func workingWeight(sessions: [TrendSession], exerciseID: String) -> [TrendWeightPoint] {
        sessions
            .sorted { $0.date < $1.date }
            .compactMap { session in
                let weight = (session.sets[exerciseID] ?? [])
                    .filter(\.isDone)
                    .compactMap(\.weight)
                    .filter { $0 > 0 }
                    .max()
                return weight.map { TrendWeightPoint(date: session.date, weight: $0) }
            }
    }

    static func tonnage(
        sessions: [TrendSession],
        period: TrendPeriod,
        calendar: Calendar = .current
    ) -> [TrendTonnageBucket] {
        var values: [Date: Double] = [:]
        for session in sessions {
            guard let start = calendar.dateInterval(of: period.component, for: session.date)?.start else { continue }
            values[start, default: 0] += session.tonnage
        }
        return values
            .map { TrendTonnageBucket(start: $0.key, tonnage: $0.value) }
            .sorted { $0.start < $1.start }
    }

    /// Только дни запрошенного месяца; несколько тренировок в один день не схлопываются в одну.
    static func attendance(
        sessions: [TrendSession],
        monthContaining date: Date,
        calendar: Calendar = .current
    ) -> [TrendAttendanceDay] {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return [] }
        var visits: [Date: Int] = [:]
        for session in sessions where session.date >= interval.start && session.date < interval.end {
            let day = calendar.startOfDay(for: session.date)
            visits[day, default: 0] += 1
        }
        return visits
            .map { TrendAttendanceDay(date: $0.key, visits: $0.value) }
            .sorted { $0.date < $1.date }
    }

    static func comparison(sessions: [TrendSession], dayID: String) -> TrendWorkoutComparison? {
        let sameWorkout = sessions
            .filter { $0.dayID == dayID }
            .sorted { $0.date > $1.date }
        guard sameWorkout.count >= 2 else { return nil }
        let current = sameWorkout[0]
        let previous = sameWorkout[1]
        return TrendWorkoutComparison(
            current: current,
            previous: previous,
            tonnageDelta: current.tonnage - previous.tonnage,
            durationDelta: current.duration - previous.duration,
            doneSetsDelta: current.doneSets - previous.doneSets
        )
    }

    /// Эквивалентные подходы за ISO-неделю: основная мышца = 1, вспомогательная = 0,5.
    static func muscleLoad(
        sessions: [TrendSession],
        exercises: [TrendExercise],
        weekContaining date: Date,
        calendar: Calendar = .current
    ) -> [TrendMuscleLoad] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        let exercisesByID = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
        var values: [String: Double] = [:]

        for session in sessions where session.date >= week.start && session.date < week.end {
            for (exerciseID, sets) in session.sets {
                guard let exercise = exercisesByID[exerciseID] else { continue }
                let completed = Double(sets.filter(\.isDone).count)
                guard completed > 0 else { continue }
                for key in exercise.primary { values[key, default: 0] += completed }
                for key in exercise.secondary { values[key, default: 0] += completed * 0.5 }
            }
        }

        return values
            .map { TrendMuscleLoad(key: $0.key, effectiveSets: $0.value) }
            .sorted { $0.key < $1.key }
    }

    /// Совет, а не изменение программы. Нужны две последние тренировки упражнения с одинаковым рабочим весом,
    /// в каждой — явно введённые повторы не ниже цели. Автоподставленные (`repsSuggested != false`) не учитываются.
    static func recommendation(
        sessions: [TrendSession],
        exerciseID: String,
        targetReps: Int,
        step: Double = 2.5
    ) -> TrendWeightRecommendation? {
        guard targetReps > 0, step > 0 else { return nil }
        let recent = sessions
            .filter { ($0.sets[exerciseID] ?? []).contains(where: \.isDone) }
            .sorted { $0.date > $1.date }
            .prefix(2)
        guard recent.count == 2 else { return nil }

        let actualSets = recent.map { session in
            (session.sets[exerciseID] ?? []).filter {
                $0.isDone && ($0.weight ?? 0) > 0
            }
        }
        guard actualSets.allSatisfy({ !$0.isEmpty }),
              let weight = actualSets[0].compactMap(\.weight).max(),
              actualSets.dropFirst().allSatisfy({ sets in
                  sets.compactMap(\.weight).max().map { abs($0 - weight) < 0.000_1 } ?? false
              }) else { return nil }

        for sets in actualSets {
            let workingSets = sets.filter { abs(($0.weight ?? 0) - weight) < 0.000_1 }
            guard !workingSets.isEmpty,
                  workingSets.allSatisfy({ $0.repsWereEntered && ($0.reps ?? 0) >= targetReps }) else { return nil }
        }

        return TrendWeightRecommendation(
            exerciseID: exerciseID,
            currentWeight: weight,
            suggestedWeight: weight + step,
            targetReps: targetReps,
            sessions: 2
        )
    }
}