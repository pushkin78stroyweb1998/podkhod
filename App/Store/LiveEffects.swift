import ActivityKit
import AudioToolbox
import Foundation
import UIKit
import UserNotifications

enum Prefs {
    static func bool(_ key: String, default value: Bool = true) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? value
    }
}

@MainActor
final class LiveEffects: WorkoutEffects {
    private let restID = "rest-end"

    func requestPermissions() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func scheduleRestEnd(at date: Date, title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [restID])
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if Prefs.bool("soundOn") { content.sound = .default }
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: restID, content: content, trigger: trigger))
    }

    func cancelRestEnd() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [restID])
        center.removeDeliveredNotifications(withIdentifiers: [restID])
    }

    func feedback(_ kind: FeedbackKind) {
        let sound = Prefs.bool("soundOn")
        let haptics = Prefs.bool("hapticsOn")
        switch kind {
        case .start:
            if haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
            if sound { AudioServicesPlaySystemSound(1104) }
        case .stop:
            if haptics { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
            if sound { AudioServicesPlaySystemSound(1104) }
        case .restStart:
            if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        case .tick:
            guard Prefs.bool("ticksOn") else { return }
            if sound { AudioServicesPlaySystemSound(1103) }
            if haptics { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        case .restEnd:
            if haptics {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
            }
            if sound { AudioServicesPlaySystemSound(1007) }
        }
    }

    func activity(_ snapshot: ActivitySnapshot?) {
        LiveActivityManager.shared.apply(snapshot)
    }
}

/// Управляет Live Activity. Любые ошибки (например, при бесплатной подписи) молча игнорируются:
/// таймер и уведомления работают независимо от Live Activity.
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private var activity: Activity<WorkoutActivityAttributes>?
    private var last: ActivitySnapshot?

    func apply(_ snapshot: ActivitySnapshot?) {
        guard let snapshot else { end(); return }
        guard Prefs.bool("liveActivityOn"), ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard snapshot != last else { return }
        last = snapshot
        let state = WorkoutActivityAttributes.ContentState(phase: snapshot.phase, exercise: snapshot.exercise,
                                                           detail: snapshot.detail, start: snapshot.start,
                                                           end: snapshot.end, progress: snapshot.progress)
        let content = ActivityContent(state: state, staleDate: nil)
        if activity == nil { activity = Activity<WorkoutActivityAttributes>.activities.first }
        if let current = activity {
            Task { await current.update(content) }
        } else {
            let attrs = WorkoutActivityAttributes(dayTitle: snapshot.dayTitle,
                                                  themeID: UserDefaults.standard.string(forKey: "themeID") ?? "graphite")
            activity = try? Activity.request(attributes: attrs, content: content, pushType: nil)
        }
    }

    func end() {
        last = nil
        let all = Activity<WorkoutActivityAttributes>.activities
        activity = nil
        for a in all {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }
}

/// В открытом приложении звук и вибрацию даёт само приложение, поэтому баннер без звука.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.list])
    }
}
