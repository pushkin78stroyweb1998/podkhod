import Foundation
import AppIntents
import ActivityKit

/// Both targets declare the same intent. Only the application owns the workout store.
struct WorkoutCardIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Управлять тренировкой"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { false }

    @Parameter(title: "Команда") var command: String
    @Parameter(title: "Состояние") var screen: String
    @Parameter(title: "Версия тренировки") var revision: String

    init() {}
    init(command: String, screen: String, revision: UUID) {
        self.command = command
        self.screen = screen
        self.revision = revision.uuidString
    }

    @MainActor func perform() async throws -> some IntentResult {
        #if PODKHOD_APP
        if let rev = UUID(uuidString: revision), Prefs.bool("liveActivityOn") {
            let store = WorkoutRuntime.shared
            if !store.controlFromCard(command, revision: rev, screen: screen) {
                if let warning = store.storageWarning {
                    throw NSError(domain: "Podkhod.WorkoutCard", code: 1, userInfo: [NSLocalizedDescriptionKey: warning])
                }
                store.resyncActivity()
            }
            await store.effects.restNotifications?.flush()
            await LiveActivityManager.shared.flush()
            await NotificationDelegate.shared.flushControls()
        }
        #endif
        return .result()
    }
}
