import Foundation

/// Маршруты внутри вкладки «Настройки».
enum SettingsRoute: Hashable {
    case plan
    case day(String)
    case library(pickFor: String?)
}

enum ExercisesRoute: Hashable {
    case exercise(String)
    case muscle(String)
}
