import Foundation

/// Маршруты внутри вкладки «Настройки».
enum SettingsRoute: Hashable {
    case plan
    case day(String)
    case library(pickFor: String?)
}
