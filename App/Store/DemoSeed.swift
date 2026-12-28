import Foundation

/// Демо-режим для автоматических скриншотов в симуляторе:
/// запуск с аргументами `-demoScreen rest -themeID neon`.
@MainActor
enum DemoSeed {
    static var screen: String? { UserDefaults.standard.string(forKey: "demoScreen") }

    static func exerciseMode(for screen: String?) -> Int {
        switch screen {
        case "bodyweight", "squat", "abs", "pushup": return 3
        case "cardio": return 2
        case "atlas", "muscle": return 0
        default: return 1
        }
    }

    static var initialTab: Int {
        switch screen {
        case "atlas", "muscle", "exercise", "cardio", "cardiodetail", "bodyweight", "squat", "abs", "pushup": return 1
        case "trends": return 4
        case "history": return 2
        case "data", "wrist", "settings", "plan", "library", "healthsetup": return 3
        default: return 0
        }
    }

    /// Экран внутри настроек для скриншотов конструктора.
    static var settingsPath: [SettingsRoute] {
        switch screen {
        case "wrist": return [.wrist]
        case "data": return [.myData]
        case "plan": return [.plan, .day("A")]
        case "library": return [.plan, .day("A"), .library(pickFor: "A")]
        case "healthsetup": return [.shortcutSetup]
        default: return []
        }
    }

    /// Экран внутри вкладки «Упражнения».
    static var exercisesPath: [ExercisesRoute] {
        switch screen {
        case "muscle": return [.muscle("lats")]
        case "exercise": return [.exercise("a1w")]
        case "cardiodetail": return [.exercise("cardio_bike")]
        case "squat": return [.exercise("bw_squat")]
        case "abs": return [.exercise("bw_reverse")]
        case "pushup": return [.exercise("bw_close")]
        default: return []
        }
    }

    static var opensWorkout: Bool {
        ["pause", "work", "cardiowork", "rest", "tech", "summary"].contains(screen ?? "")
    }

    static func storeIfRequested() -> WorkoutStore? {
        guard let screen else { return nil }
        let store = WorkoutStore(library: .bundled, plan: .bundledDefault, fileURL: nil, effects: SilentEffects(),
                                 health: DemoHealth())
        UserDefaults.standard.set(true, forKey: "healthOn")
        seed(store, screen: screen)
        return store
    }

    private static func sets(_ pairs: [(String, String)], secs: [Double] = []) -> [SetLog] {
        pairs.enumerated().map { i, p in
            SetLog(weight: p.0, reps: p.1, duration: i < secs.count ? secs[i] : 38 + Double(i * 3), done: true)
        }
    }

    private static func seed(_ store: WorkoutStore, screen: String) {
        let now = Date()
        let day: TimeInterval = 86_400
        let a = store.day("A"), b = store.day("B")
        let recA = WorkoutRecord(
            dayID: "A", date: now.addingTimeInterval(-11 * day), duration: 3_130, restTotal: 2_100, plannedSets: a.totalSets,
            logs: [
                "a1w": sets([("60", "10"), ("60", "10"), ("60", "9"), ("60", "8")]),
                "a2": sets([("40", "12"), ("40", "10"), ("40", "10")]),
                "a3": sets([("130", "12"), ("130", "12"), ("130", "11"), ("130", "10")]),
                "a4d": sets([("16", "12"), ("16", "10"), ("16", "9")]),
                "a5": sets([("8", "15"), ("8", "14"), ("8", "12")]),
                "a6": sets([("25", "15"), ("25", "13"), ("25", "12")]),
                "a7": sets([("0", "20"), ("0", "18"), ("0", "16")]),
            ], prs: [])
        let recB = WorkoutRecord(
            dayID: "B", date: now.addingTimeInterval(-4 * day), duration: 3_020, restTotal: 1_980, plannedSets: b.totalSets,
            logs: [
                "b1": sets([("55", "12"), ("55", "10"), ("55", "10"), ("55", "9")]),
                "b2": sets([("50", "12"), ("50", "10"), ("50", "10")]),
                "b3": sets([("45", "12"), ("45", "11"), ("45", "10")]),
                "b4": sets([("50", "10"), ("50", "10"), ("50", "9")]),
                "b5": sets([("30", "15"), ("30", "13"), ("30", "12")]),
                "b6": sets([("12", "12"), ("12", "10"), ("12", "10")]),
                "b7": sets([("60", "20"), ("60", "18"), ("60", "16")]),
            ], prs: [])
        var hA = recA, hB = recB
        hA.health = HealthStats(avgHeartRate: 112, maxHeartRate: 151, minHeartRate: 78, activeCalories: 318,
                                watchDuration: nil, watchActivity: nil, fromWatchWorkout: false, source: "shortcut")
        hB.health = HealthStats(avgHeartRate: 108, maxHeartRate: 146, minHeartRate: 74, activeCalories: 296,
                                watchDuration: nil, watchActivity: nil, fromWatchWorkout: false, source: "shortcut")
        store.mutate { $0.history = [hA, hB] }

        guard opensWorkout else { return }
        if screen == "cardiowork" {
            store.addExercise("cardio_stepper", to: "A")
            store.begin(dayID: "A")
            store.startSet(SetRef(exerciseID: "cardio_stepper", index: 0))
            store.updateLog("cardio_stepper", 0) { $0.cardio = CardioMetrics(level: "4", amount: "183") }
            store.mutate { st in
                st.active?.startedAt = now.addingTimeInterval(-215)
                st.active?.phase = .working(since: now.addingTimeInterval(-215))
            }
            return
        }
        store.begin(dayID: "A")
        store.mutate { st in
            guard var s = st.active else { return }
            s.startedAt = now.addingTimeInterval(-18 * 60 - 42)
            switch screen {
            case "pause", "work", "tech":
                if screen == "pause" { s.pausedAt = now }
                s.logs["a1w"] = [SetLog(weight: "60", reps: "10", duration: 38, done: true),
                                SetLog(weight: "65", reps: "8", duration: 41, done: true),
                                SetLog(weight: "65"), SetLog()]
                s.current = SetRef(exerciseID: "a1w", index: 2)
                s.phase = .working(since: now.addingTimeInterval(-24))
            case "rest":
                s.logs["a1w"] = [SetLog(weight: "60", reps: "10", duration: 38, done: true),
                                SetLog(weight: "65", reps: "8", duration: 41, done: true),
                                SetLog(weight: "65", reps: "8", duration: 40, done: true),
                                SetLog(weight: "65")]
                s.current = SetRef(exerciseID: "a1w", index: 3)
                s.phase = .resting(since: now.addingTimeInterval(-72), until: now.addingTimeInterval(78))
            case "summary":
                let full: [String: [SetLog]] = [
                    "a1w": sets([("60", "10"), ("65", "8"), ("65", "8"), ("65", "8")]),
                    "a2": sets([("40", "12"), ("42,5", "10"), ("42,5", "10")]),
                    "a3": sets([("140", "12"), ("140", "12"), ("140", "11"), ("140", "10")]),
                    "a4d": sets([("16", "12"), ("16", "11"), ("16", "10")]),
                    "a5": sets([("8", "15"), ("8", "15"), ("8", "13")]),
                    "a6": sets([("25", "15"), ("27,5", "12"), ("27,5", "12")]),
                    "a7": sets([("0", "20"), ("0", "20"), ("0", "18")]),
                ]
                s.logs = full
                s.current = nil
                s.phase = .stopped(restTarget: 60)
                s.startedAt = now.addingTimeInterval(-52 * 60 - 10)
                s.restTotal = 36 * 60 + 20
            default:
                break
            }
            st.active = s
        }
        if screen == "summary", let rec = store.finish() {
            store.mutate { st in
                if let i = st.history.firstIndex(where: { $0.id == rec.id }) {
                    st.history[i].health = HealthStats(avgHeartRate: 117, maxHeartRate: 158, minHeartRate: 81, activeCalories: 342,
                                                       watchDuration: nil, watchActivity: nil,
                                                       fromWatchWorkout: false, source: "shortcut")
                    st.history[i].healthCheckedAt = Date()
                }
            }
            store.summary = store.record(rec.id)
        }
    }
}

/// Как на iPhone с бесплатным Apple ID: «Здоровье» есть, права HealthKit нет — режим «Команды».
@MainActor
final class DemoHealth: HealthProvider {
    var isAvailable: Bool { true }
    var isEntitled: Bool { false }
    func requestAuthorization() async -> String? { nil }
    func stats(start: Date, end: Date) async -> HealthStats? { nil }
}