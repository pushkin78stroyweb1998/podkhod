import Foundation

struct Exercise: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    var sets: Int
    var reps: String
    let equipment: String
    let muscles: String
    let technique: [String]
    let note: String
    var rest: Int
    let image: String

    /// Короткое название снаряда для строки под заголовком.
    var shortEquipment: String {
        let head = equipment.components(separatedBy: CharacterSet(charactersIn: ",(")).first ?? equipment
        return head.trimmingCharacters(in: .whitespaces)
    }

    var muscleList: [String] {
        muscles.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Верхняя граница диапазона повторов: «6–10» → 10.
    var repsUpper: String {
        let parts = reps.components(separatedBy: CharacterSet(charactersIn: "–-"))
        return parts.last?.trimmingCharacters(in: .whitespaces) ?? reps
    }
}

struct TrainingDay: Codable, Identifiable, Hashable {
    let id: String
    let letter: String
    let title: String
    let subtitle: String
    var exercises: [Exercise]

    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    /// Оценка длительности: ~40 с на подход + отдых + 5 мин разминки.
    var estimatedMinutes: Int {
        let seconds = exercises.reduce(0) { $0 + $1.sets * (40 + $1.rest) }
        return seconds / 60 + 5
    }
}

struct Program: Codable {
    var days: [TrainingDay]

    static let bundled: Program = {
        guard let url = Bundle.main.url(forResource: "program", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let program = try? JSONDecoder().decode(Program.self, from: data) else {
            fatalError("program.json не найден в бандле приложения")
        }
        return program
    }()
}
