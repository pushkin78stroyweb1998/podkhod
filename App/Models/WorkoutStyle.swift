import Foundation

enum WorkoutStyle: String, CaseIterable, Identifiable {
    case volt, focus, journal
    var id: String { rawValue }
    var title: String {
        switch self { case .volt: return "Разряд"; case .focus: return "Фокус"; case .journal: return "Журнал" }
    }
    var detail: String {
        switch self {
        case .volt: return "Яркая карточка дня и таймер с делениями"
        case .focus: return "План дня и крупные кнопки веса и повторов"
        case .journal: return "Неделя, график веса и сравнение подходов"
        }
    }
    var palette: String {
        switch self { case .volt: return "neon"; case .focus: return "indigo"; case .journal: return "mint" }
    }
    static func selected(in prefs: UserDefaults) -> Self {
        Self(rawValue: prefs.string(forKey: "styleID") ?? "") ?? .volt
    }
    func activate(in prefs: UserDefaults) {
        let old = Self.selected(in: prefs)
        guard old != self else { return }
        prefs.set(prefs.string(forKey: "themeID") ?? old.palette, forKey: "palette." + old.id)
        prefs.set(prefs.string(forKey: "palette." + id) ?? palette, forKey: "themeID")
        prefs.set(id, forKey: "styleID")
    }
    static func step(_ text: String, delta: Double) -> String {
        let old = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
        let result = min(10000, max(0, old + delta))
        return result.rounded() == result ? String(Int(result)) : String(result).replacingOccurrences(of: ".", with: ",")
    }
    static func best(_ logs: [SetLog]) -> Double? {
        logs.filter(\.done).compactMap(\.weightValue).filter { $0 > 0 }.max()
    }
    static func previous(_ logs: [SetLog], _ i: Int) -> SetLog? {
        guard logs.indices.contains(i), logs[i].done else { return nil }
        return logs[i]
    }
}
