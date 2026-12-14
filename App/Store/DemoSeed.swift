import Foundation

/// Демо-режим для автоматических скриншотов в симуляторе:
/// запуск с аргументами `-demoScreen rest -themeID neon`.
@MainActor
enum DemoSeed {
    static var screen: String? { UserDefaults.standard.string(forKey: "demoScreen") }

    static var initialTab: Int {
        switch screen {
        case "history": return 1
        case "settings": return 2
        default: return 0
        }
    }

    static var opensWorkout: Bool {
        ["work", "rest", "tech", "summary"].contains(screen ?? "")
    }

    static func storeIfRequested() -> WorkoutStore? {
        guard let screen else { return nil }
        let store = WorkoutStore(program: .bundled, fileURL: nil, effects: SilentEffects())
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
                "А1": sets([("60", "10"), ("60", "10"), ("60", "9"), ("60", "8")]),
                "А2": sets([("40", "12"), ("40", "10"), ("40", "10")]),
                "А3": sets([("130", "12"), ("130", "12"), ("130", "11"), ("130", "10")]),
                "А4": sets([("16", "12"), ("16", "10"), ("16", "9")]),
                "А5": sets([("8", "15"), ("8", "14"), ("8", "12")]),
                "А6": sets([("25", "15"), ("25", "13"), ("25", "12")]),
                "А7": sets([("0", "20"), ("0", "18"), ("0", "16")]),
            ], prs: [])
        let recB = WorkoutRecord(
            dayID: "B", date: now.addingTimeInterval(-4 * day), duration: 3_020, restTotal: 1_980, plannedSets: b.totalSets,
            logs: [
                "Б1": sets([("55", "12"), ("55", "10"), ("55", "10"), ("55", "9")]),
                "Б2": sets([("50", "12"), ("50", "10"), ("50", "10")]),
                "Б3": sets([("45", "12"), ("45", "11"), ("45", "10")]),
                "Б4": sets([("50", "10"), ("50", "10"), ("50", "9")]),
                "Б5": sets([("30", "15"), ("30", "13"), ("30", "12")]),
                "Б6": sets([("12", "12"), ("12", "10"), ("12", "10")]),
                "Б7": sets([("60", "20"), ("60", "18"), ("60", "16")]),
            ], prs: [])
        store.mutate { $0.history = [recA, recB] }

        guard opensWorkout else { return }
        store.begin(dayID: "A")
        store.mutate { st in
            guard var s = st.active else { return }
            s.startedAt = now.addingTimeInterval(-18 * 60 - 42)
            switch screen {
            case "work", "tech":
                s.logs["А1"] = [SetLog(weight: "60", reps: "10", duration: 38, done: true),
                                SetLog(weight: "65", reps: "8", duration: 41, done: true),
                                SetLog(weight: "65"), SetLog()]
                s.current = SetRef(exerciseID: "А1", index: 2)
                s.phase = .working(since: now.addingTimeInterval(-24))
            case "rest":
                s.logs["А1"] = [SetLog(weight: "60", reps: "10", duration: 38, done: true),
                                SetLog(weight: "65", reps: "8", duration: 41, done: true),
                                SetLog(weight: "65", reps: "8", duration: 40, done: true),
                                SetLog(weight: "65")]
                s.current = SetRef(exerciseID: "А1", index: 3)
                s.phase = .resting(since: now.addingTimeInterval(-72), until: now.addingTimeInterval(78))
            case "summary":
                let full: [String: [SetLog]] = [
                    "А1": sets([("60", "10"), ("65", "8"), ("65", "8"), ("65", "8")]),
                    "А2": sets([("40", "12"), ("42,5", "10"), ("42,5", "10")]),
                    "А3": sets([("140", "12"), ("140", "12"), ("140", "11"), ("140", "10")]),
                    "А4": sets([("16", "12"), ("16", "11"), ("16", "10")]),
                    "А5": sets([("8", "15"), ("8", "15"), ("8", "13")]),
                    "А6": sets([("25", "15"), ("27,5", "12"), ("27,5", "12")]),
                    "А7": sets([("0", "20"), ("0", "20"), ("0", "18")]),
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
        if screen == "summary" { store.finish() }
    }
}
