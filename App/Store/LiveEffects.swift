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
    private static let restID = "rest-end"
    let restNotifications: RestNotificationQueue? = RestNotificationQueue(
        wristControls: { UserDefaults.standard.bool(forKey: "wristControls") },
        remove: { includeDelivered in
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [LiveEffects.restID])
            if includeDelivered { center.removeDeliveredNotifications(withIdentifiers: [LiveEffects.restID]) }
        },
        add: { date, title, body in
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if Prefs.bool("soundOn") { content.sound = .default }
            content.interruptionLevel = .active
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
            let request = UNNotificationRequest(identifier: LiveEffects.restID, content: content, trigger: trigger)
            try await UNUserNotificationCenter.current().add(request)
        })

    func requestPermissions() {
        guard UIApplication.shared.applicationState == .active else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func scheduleRestEnd(at date: Date, title: String, body: String) {
        restNotifications?.schedule(at: date, title: title, body: body)
    }

    func cancelRestEnd() {
        restNotifications?.cancel()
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
    private var lastPalette: String?
    private var endingIDs: Set<String> = []
    private var pending: Task<Void, Never>?

    func flush() async { await pending?.value }
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let prior = pending
        pending = Task { @MainActor in
            await prior?.value
            await operation()
        }
    }

    func apply(_ snapshot: ActivitySnapshot?) {
        guard let snapshot else { end(); return }
        guard Prefs.bool("liveActivityOn"), ActivityAuthorizationInfo().areActivitiesEnabled else { end(); return }
        let palette = UserDefaults.standard.string(forKey: "themeID") ?? "neon"
        if activity == nil {
            activity = Activity<WorkoutActivityAttributes>.activities.first { !endingIDs.contains($0.id) }
        }
        guard snapshot != last || palette != lastPalette || activity == nil else { return }
        let state = WorkoutActivityAttributes.ContentState(phase: snapshot.phase, exercise: snapshot.exercise,
                                                           detail: snapshot.detail, start: snapshot.start,
                                                           end: snapshot.end, progress: snapshot.progress,
                                                           revision: snapshot.revision, screen: snapshot.screen,
                                                           actions: snapshot.actions, cardio: snapshot.cardio,
                                                           palette: palette, day: snapshot.dayTitle)
        let content = ActivityContent(state: state, staleDate: nil)
        if let current = activity {
            enqueue { await current.update(content) }
        } else {
            let attrs = WorkoutActivityAttributes(dayTitle: snapshot.dayTitle,
                                                  themeID: UserDefaults.standard.string(forKey: "themeID") ?? "neon")
            activity = try? Activity.request(attributes: attrs, content: content, pushType: nil)
        }
        if activity != nil { last = snapshot; lastPalette = palette }
    }

    func end() {
        last = nil
        let all = Activity<WorkoutActivityAttributes>.activities
        activity = nil
        for a in all where endingIDs.insert(a.id).inserted {
            enqueue { [weak self] in
                await a.end(nil, dismissalPolicy: .immediate)
                self?.endingIDs.remove(a.id)
            }
        }
    }
}