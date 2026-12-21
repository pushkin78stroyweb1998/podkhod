import Foundation

/// Маршруты внутри вкладки «Настройки».
enum SettingsRoute: Hashable {
    case plan
    case day(String)
    case library(pickFor: String?)
    case myData, wrist
    case shortcutSetup
}

enum ExercisesRoute: Hashable {
    case exercise(String)
    case muscle(String)
}