import Foundation

// Stable identifiers: a user-created strength exercise can have the same title.
enum CardioKind: String, CaseIterable {
    case stepper = "cardio_stepper", bike = "cardio_bike", treadmill = "cardio_treadmill"
    case elliptical = "cardio_elliptical", rower = "cardio_rower", stairs = "cardio_stairs"
    var usesSteps: Bool { self == .stepper || self == .stairs }
    var keywords: String {
        switch self {
        case .stepper: return "степер шаги stepper"
        case .bike: return "велосипед сайкл спиннинг bike cycling"
        case .treadmill: return "бег ходьба дорожка treadmill"
        case .elliptical: return "эллипс эллипсоид орбитрек elliptical"
        case .rower: return "гребля гребной тренажер rowing"
        case .stairs: return "лестница ступени климбер stairmaster"
        }
    }
}

extension LibraryExercise {
    var isCardio: Bool { CardioKind(rawValue: id) != nil }
    func matches(_ text: String) -> Bool {
        let q = text.lowercased()
        return q.isEmpty || name.lowercased().contains(q) || muscles.lowercased().contains(q) ||
            group.lowercased().contains(q) || CardioKind(rawValue: id)?.keywords.contains(q) == true
    }
}

extension Exercise {
    var cardio: CardioKind? { CardioKind(rawValue: id) }
    var isCardio: Bool { cardio != nil }
    var targetMinutes: Int { cardioMinutes ?? 10 }
    var prescription: String {
        if isCardio { return (sets > 1 ? "\(sets) × " : "") + "\(targetMinutes) мин" }
        return "\(sets) × \(reps)"
    }
}

struct CardioMetrics: Codable, Hashable {
    var level = ""
    var amount = ""

    func valid(for kind: CardioKind) -> Bool {
        func numeric(_ text: String, decimal: Bool, limit: Int) -> Bool {
            if text.isEmpty { return true }
            guard text.count <= limit else { return false }
            let digits = text.replacingOccurrences(of: ",", with: ".")
            let parts = digits.split(separator: ".", omittingEmptySubsequences: false)
            return parts.count <= (decimal ? 2 : 1) && !parts[0].isEmpty &&
                parts.allSatisfy { $0.allSatisfy { $0.isASCII && $0.isNumber } }
        }
        return numeric(level, decimal: true, limit: 5) && numeric(amount, decimal: !kind.usesSteps, limit: 8)
    }
    func description(for kind: CardioKind) -> String {
        var parts: [String] = []
        if !amount.isEmpty { parts.append(kind.usesSteps ? "Шаги: \(amount)" : "\(amount) км") }
        if !level.isEmpty { parts.append("Уровень: \(level)") }
        return parts.joined(separator: " · ")
    }
}
