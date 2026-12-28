/// Одно действие для закреплённой кнопки и карточки выбранного дня.
enum HomeWorkoutAction: Equatable {
    case empty(String)
    case start(String)
    case resume(String, completed: Int, total: Int)

    var dayID: String {
        switch self {
        case .empty(let id), .start(let id), .resume(let id, _, _): return id
        }
    }

    var enabled: Bool {
        if case .empty = self { return false }
        return true
    }

    var label: String {
        switch self {
        case .empty: return "Добавь упражнения в настройках"
        case .start: return "Начать тренировку"
        case .resume(_, let completed, let total): return "Продолжить · \(completed)/\(total)"
        }
    }
}

extension WorkoutStore {
    var homeAction: HomeWorkoutAction {
        let d = day(suggestedDayID)
        if d.exercises.isEmpty { return .empty(d.id) }
        if active?.dayID == d.id { return .resume(d.id, completed: doneSetsCount, total: d.totalSets) }
        return .start(d.id)
    }
}
