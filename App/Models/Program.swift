import Foundation

// MARK: - Библиотека упражнений

struct LibraryExercise: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let group: String
    let equip: String
    let muscles: String
    let equipment: String
    let sets: Int
    let reps: String
    let rest: Int
    let technique: [String]
    let note: String
    let image: String
    /// Основные и вспомогательные мышцы (ключи атласа).
    let primary: [String]
    let secondary: [String]

    func works(_ muscle: String) -> Bool { primary.contains(muscle) || secondary.contains(muscle) }
}

struct ExerciseLibrary: Codable {
    let groups: [String]
    let equip: [String]
    /// Старые идентификаторы упражнений (версия 1.0: «А1»…«Б7») → id библиотеки.
    let legacyIDs: [String: String]
    let exercises: [LibraryExercise]

    var bodyweightItems: [LibraryExercise] {
        let items = exercises.filter { $0.equip == "Свой вес" && !$0.isCardio }
        return items.filter { $0.id.hasPrefix("bw_") } + items.filter { !$0.id.hasPrefix("bw_") }
    }

    func get(_ id: String) -> LibraryExercise? { exercises.first { $0.id == id } }

    static func load(from data: Data) throws -> ExerciseLibrary {
        try JSONDecoder().decode(ExerciseLibrary.self, from: data)
    }

    static let bundled: ExerciseLibrary = {
        guard let url = Bundle.main.url(forResource: "library", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let lib = try? ExerciseLibrary.load(from: data) else {
            fatalError("library.json не найден в бандле приложения")
        }
        return lib
    }()
}

// MARK: - Программа пользователя

struct PlanItem: Codable, Hashable, Identifiable {
    var block: String?
    var cardioMinutes: Int?
    var exerciseID: String
    var sets: Int
    var reps: String
    var rest: Int

    var id: String { exerciseID }

    init(exerciseID: String, sets: Int, reps: String, rest: Int) {
        self.exerciseID = exerciseID
        cardioMinutes = CardioKind(rawValue: exerciseID) == nil ? nil : 10
        self.sets = sets
        self.reps = reps
        self.rest = rest
    }

    init(_ ex: LibraryExercise) {
        self.init(exerciseID: ex.id, sets: ex.sets, reps: ex.reps, rest: ex.rest)
    }
}

struct PlanDay: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var items: [PlanItem]
}

struct Plan: Codable, Hashable {
    var days: [PlanDay]

    static let letters = Array("АБВГДЕЖЗИКЛМНОПРСТУФ").map(String.init)

    static func letter(at index: Int) -> String {
        index < letters.count ? letters[index] : "\(index + 1)"
    }

    static func load(from data: Data) throws -> Plan {
        try JSONDecoder().decode(Plan.self, from: data)
    }

    static let bundledDefault: Plan = {
        guard let url = Bundle.main.url(forResource: "plan", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let plan = try? Plan.load(from: data) else {
            fatalError("plan.json не найден в бандле приложения")
        }
        return plan
    }()
}

// MARK: - Развёрнутая программа (то, с чем работают экраны)

struct Exercise: Codable, Identifiable, Hashable {
    let id: String
    var cardioMinutes: Int?
    /// Номер в тренировке: «А1», «Б3». Для упражнений вне программы — пусто.
    var code: String
    let name: String
    let group: String
    let equip: String
    var sets: Int
    var reps: String
    let equipment: String
    let muscles: String
    let technique: [String]
    let note: String
    var rest: Int
    let image: String
    let primary: [String]
    let secondary: [String]

    init(_ lib: LibraryExercise, item: PlanItem? = nil, code: String = "") {
        id = lib.id
        cardioMinutes = item?.cardioMinutes
        self.code = code
        name = lib.name
        group = lib.group
        equip = lib.equip
        sets = item?.sets ?? lib.sets
        reps = item?.reps ?? lib.reps
        equipment = lib.equipment
        muscles = lib.muscles
        technique = lib.technique
        note = lib.note
        rest = item?.rest ?? lib.rest
        image = lib.image
        primary = lib.primary
        secondary = lib.secondary
    }

    /// Текст бейджа: код в программе или первая буква группы мышц.
    var badge: String { code.isEmpty ? String(group.prefix(1)) : code }

    /// Короткое название снаряда для строки под заголовком.
    var shortEquipment: String {
        let head = equipment.components(separatedBy: CharacterSet(charactersIn: ",(")).first ?? equipment
        return head.trimmingCharacters(in: .whitespaces)
    }

    var muscleList: [String] {
        muscles.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Верхняя граница диапазона повторов: «6–10» → 10, «8–10 на ногу» → 10.
    var repsUpper: String {
        let parts = reps.components(separatedBy: CharacterSet(charactersIn: "–-"))
        let last = parts.last?.trimmingCharacters(in: .whitespaces) ?? reps
        let digits = last.prefix { $0.isNumber }
        return digits.isEmpty ? last : String(digits)
    }
}

struct TrainingDay: Codable, Identifiable, Hashable {
    let id: String
    let letter: String
    var title: String
    var subtitle: String
    var exercises: [Exercise]

    var hasCardio: Bool { exercises.contains(where: \.isCardio) }
    var totalSets: Int { exercises.reduce(0) { $0 + $1.sets } }

    /// Оценка длительности: ~40 с на подход + отдых + 5 мин разминки.
    var estimatedMinutes: Int {
        let seconds = exercises.reduce(0) { total, ex in
            if ex.isCardio { return total + ex.sets * ex.targetMinutes * 60 }
            return total + ex.sets * (40 + ex.rest)
        }
        return seconds / 60 + (exercises.contains { !$0.isCardio } ? 5 : 0)
    }
}

struct Program: Codable {
    var days: [TrainingDay]

    static func build(_ plan: Plan, library: ExerciseLibrary) -> Program {
        let days = plan.days.enumerated().map { di, d -> TrainingDay in
            let letter = Plan.letter(at: di)
            var n = 0
            let exs = d.items.compactMap { item -> Exercise? in
                guard let lib = library.get(item.exerciseID) else { return nil }
                n += 1
                return Exercise(lib, item: item, code: "\(letter)\(n)")
            }
            var groups: [String] = []
            for e in exs where !groups.contains(e.group) { groups.append(e.group) }
            let subtitle = groups.isEmpty ? "Пока нет упражнений" : groups.joined(separator: ", ").lowercased().capitalizedFirst
            return TrainingDay(id: d.id, letter: letter, title: d.title, subtitle: subtitle, exercises: exs)
        }
        return Program(days: days)
    }

    static var bundled: Program { build(.bundledDefault, library: .bundled) }
}

extension String {
    var capitalizedFirst: String {
        guard let f = first else { return self }
        return f.uppercased() + dropFirst()
    }
}

extension Array {
    /// Аналог SwiftUI `move(fromOffsets:toOffset:)` без зависимости от SwiftUI.
    mutating func moveItems(from source: IndexSet, to destination: Int) {
        let moving = source.sorted().map { self[$0] }
        var dest = destination
        for i in source.sorted(by: >) {
            remove(at: i)
            if i < dest { dest -= 1 }
        }
        insert(contentsOf: moving, at: Swift.min(Swift.max(0, dest), count))
    }
}