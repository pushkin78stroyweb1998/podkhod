import Foundation
import UserNotifications

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    @MainActor private weak var store: WorkoutStore?
    @MainActor private var pending: Task<Void, Never>?
    @MainActor private var responding = false
    private let controlID = "podkhod.control"
    private let alarmID = "podkhod.next"
    private let probeID = "podkhod.test"

    static var categories: Set<UNNotificationCategory> {
        Set(RemoteScreen.allCases.map { screen in
            let actions = screen.buttons.map { b in
                UNNotificationAction(identifier: b.rawValue, title: b.label, options: b == .confirm ? [.destructive] : [])
            }
            return UNNotificationCategory(identifier: screen.rawValue, actions: actions, intentIdentifiers: [], options: [])
        })
    }

    @MainActor func connect(_ value: WorkoutStore) {
        let center = UNUserNotificationCenter.current()
        store = value
        center.delegate = self
        center.setNotificationCategories(Self.categories)
        value.controlsChanged = { [weak self] in self?.refresh() }
    }

    static func content(_ screen: RemoteScreen, revision: UUID, title: String, body: String, sound: Bool) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.categoryIdentifier = screen.rawValue
        c.title = title; c.body = body
        c.userInfo = ["revision": revision.uuidString]
        if sound && Prefs.bool("soundOn") { c.sound = .default }
        return c
    }

    @MainActor private func refresh() {
        let prior = pending
        let quick = responding
        pending = Task { @MainActor [weak self] in
            await prior?.value
            guard let self, let store = self.store else { return }
            let center = UNUserNotificationCenter.current()
            let ids = [self.controlID, self.alarmID]
            center.removePendingNotificationRequests(withIdentifiers: ids)
            center.removeDeliveredNotifications(withIdentifiers: ids)
            guard UserDefaults.standard.bool(forKey: "wristControls") else { return }
            center.removePendingNotificationRequests(withIdentifiers: ["rest-end"])
            center.removeDeliveredNotifications(withIdentifiers: ["rest-end"])
            guard let current = store.active, current.startedAt != nil, let rev = current.revision else { return }
            let screen = store.controlScreen
            let title: String
            var body = store.nextSetText
            let delay: TimeInterval = quick ? 1 : 5
            do {
                switch screen {
                case .working: title = store.currentExercise?.isCardio == true ? "Идёт кардио" : "Идёт подход"
                case .stopped: title = "Результат записан"
                case .ready: title = store.currentExercise?.isCardio == true ? "Далее — кардио" : "Следующий подход"
                case .paused: title = "Тренировка на паузе"
                case .complete: title = "Можно завершить тренировку"; body = "Выполнено этапов: \(store.doneSetsCount)"
                case .confirm:
                    title = "Завершить тренировку?"
                    body = "Сохранятся только завершённые этапы: \(store.doneSetsCount)."
                case .test: return
                case .rest:
                    guard case .resting(_, let end) = current.phase else { return }
                    let left = end.timeIntervalSinceNow
                    let next = Self.content(.ready, revision: rev, title: "Отдых окончен", body: body, sound: true)
                    try await center.add(UNNotificationRequest(identifier: self.alarmID, content: next,
                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1,left), repeats: false)))
                    guard end.timeIntervalSinceNow > delay + 1, store.active?.revision == rev else { return }
                    title = "Отдых до " + DateFormatter.localizedString(from: end, dateStyle: .none, timeStyle: .medium)
                }
                let content = Self.content(screen, revision: rev, title: title, body: body, sound: false)
                try await center.add(UNNotificationRequest(identifier: self.controlID, content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)))
            } catch { store.notificationIssue = "Не удалось запланировать уведомление: \(error.localizedDescription)" }
        }
    }

    @MainActor func flushControls() async { await pending?.value }

    @MainActor func test() async -> String {
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.sound, .alert, .badge]) else { return "Разрешите уведомления в настройках iPhone." }
            let content = Self.content(.test, revision: UUID(), title: "Проверка управления", body: "Нажмите «Проверить связь». Тренировка не изменится.", sound: true)
            try await center.add(UNNotificationRequest(identifier: probeID, content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)))
            return "Заблокируйте iPhone. Через 10 секунд раскройте уведомление на часах и нажмите «Проверить связь»."
        } catch { return error.localizedDescription }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler(notification.request.identifier.hasPrefix("podkhod.") ? [.banner, .list] : [.list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let c = response.notification.request.content
        guard let screen = RemoteScreen(rawValue: c.categoryIdentifier),
              let raw = c.userInfo["revision"] as? String, let rev = UUID(uuidString: raw),
              let button = RemoteButton(rawValue: response.actionIdentifier), screen.buttons.contains(button) else { completionHandler(); return }
        Task { @MainActor in
            defer { completionHandler() }
            guard let store = self.store else { return }
            if button == .probe {
                let message = UNMutableNotificationContent(); message.title = "Команда получена"; message.body = "iPhone обработал нажатие."
                store.probeResult = message.body
                do { try await center.add(UNNotificationRequest(identifier: "podkhod.reply", content: message, trigger: nil)) }
                catch { store.notificationIssue = error.localizedDescription }
                return
            }
            guard UserDefaults.standard.bool(forKey: "wristControls") else { return }
            self.responding = true
            let accepted = store.performRemote(button, revision: rev, screen: screen)
            self.responding = false
            guard accepted else { return }
            await self.pending?.value
        }
    }
}