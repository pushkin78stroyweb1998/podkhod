import XCTest
@testable import Podkhod

let testLibrary = ExerciseLibrary.bundled
let testPlan = Plan.bundledDefault
let testAtlas = MuscleAtlas.bundled

@MainActor
final class FakeHealth: HealthProvider {
    var result: HealthStats?
    var asked: [(Date, Date)] = []
    var isAvailable: Bool { true }
    var isEntitled = true
    var authError: String?
    func requestAuthorization() async -> String? { authError }
    func stats(start: Date, end: Date) async -> HealthStats? { asked.append((start, end)); return result }
}

final class TestClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s) }
}

@MainActor
final class WorkoutStoreTests: XCTestCase {
    // XCTest создаёт новый экземпляр класса на каждый тест, поэтому состояние не протекает.
    private lazy var clock = TestClock()
    private lazy var fx = SilentEffects()

    private func makeStore(file: URL? = nil, health: HealthProvider? = nil) -> WorkoutStore {
        UserDefaults.standard.removeObject(forKey: "autoRest")
        UserDefaults.standard.removeObject(forKey: "healthOn")
        let c = clock
        return WorkoutStore(library: testLibrary, plan: testPlan, fileURL: file, effects: fx, health: health, now: { c.now })
    }

    func testFloatingWorkoutAction() {
        let store = makeStore()
        let day = store.program.days[1]
        XCTAssertEqual(store.homeAction, .start(store.suggestedDayID))
        XCTAssertEqual(store.homeAction.label, "Начать тренировку")
        store.begin(dayID: day.id)
        store.startSet()
        clock.advance(15)
        store.stopSet()
        store.pauseWorkout()
        XCTAssertEqual(store.homeAction, .resume(day.id, completed: 1, total: day.totalSets))
        XCTAssertTrue(store.homeAction.label.hasPrefix("Продолжить · 1/"))
        store.discardActive()
        XCTAssertEqual(store.homeAction, .start(store.suggestedDayID))
        XCTAssertFalse(HomeWorkoutAction.empty(day.id).enabled)
    }

    func testBundledProgramAndArt() {
        let p = Program.build(testPlan, library: testLibrary)
        XCTAssertEqual(p.days.count, 2)
        XCTAssertEqual(p.days.map { $0.exercises.count }, [7, 7])
        XCTAssertEqual(p.days[0].totalSets, 23)
        XCTAssertEqual(p.days[1].totalSets, 22)
        XCTAssertEqual(p.days[0].exercises.map(\.code), ["А1", "А2", "А3", "А4", "А5", "А6", "А7"])
        for ex in testLibrary.exercises {
            XCTAssertNotNil(Bundle.main.path(forResource: "\(ex.image)_1", ofType: "jpg"), ex.id)
            XCTAssertNotNil(Bundle.main.path(forResource: "\(ex.image)_2", ofType: "jpg"), ex.id)
            if ex.isCardio { XCTAssertNotNil(Bundle.main.path(forResource: "\(ex.image)_motion", ofType: "jpg"), ex.id) }
        }
    }

    func testDemoExerciseMode() {
        for screen in ["bodyweight", "squat", "abs", "pushup"] {
            XCTAssertEqual(DemoSeed.exerciseMode(for: screen), 3, screen)
        }
        XCTAssertEqual(DemoSeed.exerciseMode(for: "cardio"), 2)
        for screen in ["atlas", "muscle"] {
            XCTAssertEqual(DemoSeed.exerciseMode(for: screen), 0, screen)
        }
        for screen in [nil, "exercise", "cardiodetail"] {
            XCTAssertEqual(DemoSeed.exerciseMode(for: screen), 1, screen ?? "nil")
        }
    }

    func testBodyweightCardsAndReps() throws {
        let cards = testLibrary.bodyweightItems
        XCTAssertTrue(cards.allSatisfy { $0.equip == "Свой вес" && !$0.isCardio })
        let fresh = cards.filter { $0.id.hasPrefix("bw_") }
        XCTAssertGreaterThanOrEqual(fresh.count, 10)
        for id in ["c_pushup", "a7", "bw_squat", "bw_reverse", "bw_close"] {
            XCTAssertTrue(cards.contains { $0.id == id }, id)
        }
        for item in fresh {
            XCTAssertFalse(item.isCardio)
            XCTAssertFalse(item.note.isEmpty)
            XCTAssertGreaterThanOrEqual(item.technique.count, 5)
            XCTAssertTrue(item.technique.last?.hasPrefix("Частые ошибки:") == true)
        }
        let s = makeStore(), id = "bw_squat"
        let day = s.addDay()
        s.addExercise(id, to: day)
        XCTAssertEqual(try XCTUnwrap(s.day(day).exercises.first).id, id)
        s.begin(dayID: day); s.startSet(); clock.advance(24)
        s.updateLog(id, 0) { $0.reps = "12" }; s.stopSet()
        let record = try XCTUnwrap(s.finish())
        XCTAssertEqual(record.logs[id]?.first?.reps, "12")
        XCTAssertEqual(record.tonnage, 0)
        let data = try ClubData.exportProgram(plan: s.plan, custom: [], includePhotos: false)
        let imported = try ClubData.importProgram(data, into: s.state, baseLibrary: testLibrary)
        XCTAssertEqual(imported.plan?.days.last?.items.first?.exerciseID, id)
    }

    func testLibraryIntegrity() {
        let lib = testLibrary
        XCTAssertGreaterThanOrEqual(lib.exercises.count, 60)
        XCTAssertEqual(Set(lib.exercises.map(\.id)).count, lib.exercises.count, "id не повторяются")
        for e in lib.exercises {
            XCTAssertTrue(lib.groups.contains(e.group), e.id)
            XCTAssertTrue(lib.equip.contains(e.equip), e.id)
            XCTAssertGreaterThanOrEqual(e.technique.count, 3, e.id)
            XCTAssertTrue((1...10).contains(e.sets) && (15...600).contains(e.rest), e.id)
        }
        for d in testPlan.days { for i in d.items { XCTAssertNotNil(lib.get(i.exerciseID), i.exerciseID) } }
        for (old, new) in lib.legacyIDs { XCTAssertNotNil(lib.get(new), old) }
    }

    func testCardioStepsAndProgramSharing() throws {
        let s = makeStore(), id = "cardio_stepper", day = s.addDay()
        XCTAssertTrue(testLibrary.get("cardio_bike")?.matches("велосипед") == true)
        XCTAssertTrue(testLibrary.get("cardio_elliptical")?.matches("эллипс") == true)
        s.addExercise(id, to: day); s.setOverride(id, dayID: day, cardioMinutes: 12)
        let bytes = try ClubData.exportProgram(plan: s.plan, custom: [], includePhotos: false)
        let imported = try ClubData.importProgram(bytes, into: s.state, baseLibrary: testLibrary)
        XCTAssertEqual(imported.plan?.days.last?.items.first?.cardioMinutes, 12)
        s.begin(dayID: day); s.startSet(); clock.advance(40)
        s.updateLog(id, 0) { $0.cardio = CardioMetrics(level: "5", amount: "60") }
        s.updateLog(id, 0) { $0.cardio?.amount = "2,7" }
        s.stopSet(); s.extraSet(id); s.startSet(); clock.advance(20); s.stopSet()
        let record = try XCTUnwrap(s.finish())
        XCTAssertEqual(record.cardioDuration, 60)
        XCTAssertEqual(record.logs[id]?.first?.cardio?.amount, "60")
        XCTAssertTrue(s.lastTimeHint(id)?.contains("Шаги: 60") == true)
        XCTAssertEqual(record.tonnage, 0)
    }

    func testCardioTargetsPauseAndBackup() throws {
        let s = makeStore(), id = "cardio_treadmill"
        let day = s.addDay(); s.addExercise(id, to: day)
        s.setOverride(id, dayID: day, cardioMinutes: 25)
        XCTAssertEqual(s.day(day).estimatedMinutes, 25)
        s.begin(dayID: day); s.startSet(); clock.advance(35); s.pauseWorkout()
        clock.advance(120); s.resumeWorkout(); clock.advance(25)
        let metrics = CardioMetrics(level: "4", amount: "0,12")
        XCTAssertFalse(metrics.valid(for: .stairs))
        XCTAssertTrue(metrics.valid(for: .treadmill))
        s.updateLog(id, 0) { $0.cardio = metrics; $0.weight = "80"; $0.reps = "12" }
        s.stopSet(); let record = try XCTUnwrap(s.finish())
        XCTAssertEqual(record.logs[id]?.first?.duration, 60)
        XCTAssertTrue(record.prs.isEmpty); XCTAssertEqual(record.tonnage, 0)
        let backup = try ClubData.exportBackup(from: s.state)
        let state = try ClubData.importBackup(backup, baseLibrary: testLibrary)
        XCTAssertEqual(state.history.last?.logs[id]?.first?.cardio, metrics)
        XCTAssertEqual(state.plan?.days.last?.items.first?.cardioMinutes, 25)
        var plan = s.plan; plan.days[0].items[0].cardioMinutes = 0
        XCTAssertThrowsError(try ClubData.validate(plan: plan, library: testLibrary))
    }

    func testCardioLibraryAndMixedDay() throws {
        let expected = ["cardio_stepper", "cardio_bike", "cardio_treadmill", "cardio_elliptical", "cardio_rower", "cardio_stairs"]
        XCTAssertEqual(testLibrary.exercises.filter { $0.group == "Кардио" }.map(\.id).sorted(), expected.sorted())
        let s = makeStore()
        let day = s.addDay()
        s.addExercise("cardio_stepper", to: day)
        s.addExercise("a1w", to: day)
        s.addExercise("cardio_bike", to: day)
        XCTAssertEqual(s.day(day).exercises.map(\.id), ["cardio_stepper", "a1w", "cardio_bike"])
        guard s.day(day).exercises.first?.id == "cardio_stepper" else { return }
        s.begin(dayID: day); s.startSet(); clock.advance(90); s.stopSet()
        XCTAssertEqual(s.log("cardio_stepper", 0).reps, "")
        XCTAssertEqual(s.log("cardio_stepper", 0).duration, 90)
        XCTAssertEqual(s.currentExerciseID, "a1w")
        s.startSet(); clock.advance(20)
        s.updateLog("a1w", 0) { $0.weight = "60"; $0.reps = "5" }; s.stopSet()
        s.startSet(SetRef(exerciseID: "cardio_bike", index: 0)); clock.advance(180); s.stopSet()
        let record = try XCTUnwrap(s.finish())
        XCTAssertEqual(record.tonnage, 300)
        XCTAssertNil(TrendSession(record).sets["cardio_stepper"])
    }

    func testAtlasIntegrity() {
        let atlas = testAtlas
        XCTAssertEqual(atlas.muscles.count, 17)
        let keys = Set(atlas.muscles.map(\.key))
        let shapeKeys = Set((atlas.front + atlas.back).compactMap(\.key))
        XCTAssertEqual(shapeKeys, keys, "каждая мышца есть на схеме и наоборот")
        for e in testLibrary.exercises {
            XCTAssertFalse(e.primary.isEmpty, e.id)
            XCTAssertTrue(Set(e.primary + e.secondary).isSubset(of: keys), e.id)
        }
        for m in atlas.muscles {
            XCTAssertEqual(m.exerciseCount, testLibrary.exercises.filter { $0.works(m.key) }.count, m.key)
        }
    }

    func testExerciseStats() {
        let store = makeStore()
        XCTAssertEqual(store.stats(for: "a1w").sessions, 0)
        store.begin(dayID: "A")
        store.startSet(); store.updateLog("a1w", 0) { $0.weight = "60"; $0.reps = "10" }; clock.advance(30); store.stopSet()
        store.startSet(); store.updateLog("a1w", 1) { $0.weight = "70"; $0.reps = "6" }; clock.advance(30); store.stopSet()
        store.finish()
        let st = store.stats(for: "a1w")
        XCTAssertEqual(st.sessions, 1)
        XCTAssertEqual(st.bestWeight, 70)
        XCTAssertEqual(st.bestReps, 6)
        XCTAssertEqual(st.tonnage, 1020, accuracy: 0.01)
        XCTAssertEqual(store.days(containing: "a1w").map(\.id), ["A"])
    }

    func testPlanEditing() {
        let store = makeStore()
        let id = store.addDay()
        XCTAssertEqual(store.program.days.count, 3)
        XCTAssertEqual(store.day(id).letter, "В")
        XCTAssertEqual(store.day(id).title, "День В")
        store.addExercise("k_pullup", to: id)
        store.addExercise("q1", to: id)
        store.addExercise("q1", to: id)   // повтор не добавляется
        XCTAssertEqual(store.day(id).exercises.map(\.id), ["k_pullup", "q1"])
        XCTAssertEqual(store.day(id).exercises.map(\.code), ["В1", "В2"])
        XCTAssertEqual(store.day(id).subtitle, "Спина, ноги")
        store.moveExercises(in: id, from: IndexSet(integer: 1), to: 0)
        XCTAssertEqual(store.day(id).exercises.first?.id, "q1")
        store.setOverride("q1", dayID: id, sets: 5, reps: "5", rest: 180)
        XCTAssertEqual(store.day(id).exercises.first?.sets, 5)
        XCTAssertEqual(store.day("A").exercises.count, 7, "другие дни не меняются")
        store.renameDay(id, "Ноги и спина")
        XCTAssertEqual(store.day(id).title, "Ноги и спина")
        XCTAssertTrue(store.isCustomPlan)
        // После дня Б предлагается новый день В.
        store.begin(dayID: "B"); store.startSet(); clock.advance(30); store.stopSet(); store.finish()
        XCTAssertEqual(store.suggestedDayID, id)
        store.removeExercise("k_pullup", from: id)
        XCTAssertEqual(store.day(id).exercises.count, 1)
        store.removeDay(id)
        XCTAssertEqual(store.program.days.count, 2)
        store.resetProgram()
        XCTAssertFalse(store.isCustomPlan)
    }

    func testAddingExerciseToActiveWorkoutCreatesSetRows() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.addExercise("r_bb_curl", to: "A")
        XCTAssertEqual(store.active?.logs["r_bb_curl"]?.count, 3)
        XCTAssertEqual(store.day("A").totalSets, 26)
        store.startSet(SetRef(exerciseID: "r_bb_curl", index: 0)); clock.advance(25); store.stopSet()
        XCTAssertTrue(store.log("r_bb_curl", 0).done)
    }

    func testLegacyStateMigrates() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("podkhod-legacy-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        var st = PersistedState()
        st.history = [WorkoutRecord(dayID: "A", date: clock.now, duration: 600, restTotal: 300, plannedSets: 23,
                                    logs: ["А1": [SetLog(weight: "60", reps: "10", duration: 40, done: true)]],
                                    prs: [PersonalRecord(exerciseID: "А1", name: "Жим", weight: 60, reps: 10, previous: 55)])]
        st.overrides = ["А1": ExerciseOverride(sets: 5, reps: nil, rest: 120)]
        try JSONEncoder().encode(st).write(to: url)
        let store = makeStore(file: url)
        XCTAssertEqual(store.history.first?.logs.keys.first, "a1w")
        XCTAssertEqual(store.history.first?.prs.first?.exerciseID, "a1w")
        XCTAssertEqual(store.exercise("a1w")?.sets, 5)
        XCTAssertEqual(store.exercise("a1w")?.rest, 120)
        XCTAssertTrue(store.state.overrides.isEmpty)
        XCTAssertEqual(store.lastLog("a1w", 0)?.weight, "60", "прошлый вес виден после миграции")
    }

    func testHealthStatsAttachToRecord() async {
        let health = FakeHealth()
        let store = makeStore(health: health)
        store.begin(dayID: "A")
        store.startSet(); clock.advance(40); store.stopSet()
        clock.advance(600)
        let rec = store.finish()!
        XCTAssertNil(store.record(rec.id)?.health, "без разрешения данные не ищутся")
        health.result = HealthStats(avgHeartRate: 120, maxHeartRate: 160, minHeartRate: 80, activeCalories: 300,
                                    watchDuration: 700, watchActivity: "Силовая тренировка", fromWatchWorkout: true)
        let ok = await store.enableHealth()
        XCTAssertTrue(ok)
        XCTAssertEqual(store.record(rec.id)?.health?.avgHeartRate, 120)
        XCTAssertEqual(health.asked.last?.0, rec.date)
        XCTAssertEqual(health.asked.last?.1, rec.end)
        // Замеры без тренировки часов не затирают данные тренировки часов.
        health.result = HealthStats(avgHeartRate: 90, fromWatchWorkout: false)
        await store.refreshHealth(rec.id)
        XCTAssertEqual(store.record(rec.id)?.health?.avgHeartRate, 120)
        XCTAssertNotNil(store.record(rec.id)?.healthCheckedAt)
        UserDefaults.standard.removeObject(forKey: "healthOn")
    }

    func testShortcutModeWithoutEntitlement() async {
        let health = FakeHealth()
        health.isEntitled = false
        let store = makeStore(health: health)
        store.begin(dayID: "A")
        store.startSet(); clock.advance(40); store.stopSet()
        clock.advance(1_200)
        let rec = store.finish()!
        let ok = await store.enableHealth()
        XCTAssertTrue(ok)
        XCTAssertTrue(store.healthViaShortcut)
        XCTAssertFalse(store.healthKitActive)
        await store.refreshHealth(rec.id)
        XCTAssertTrue(health.asked.isEmpty, "без права HealthKit не опрашивается")

        clock.advance(180)
        let url = store.shortcutURL(for: rec)!.absoluteString
        XCTAssertTrue(url.hasPrefix("shortcuts://x-callback-url/run-shortcut?name=%D0%9F"))
        XCTAssertTrue(url.contains("&text=25&"), url)
        XCTAssertTrue(url.contains("x-success=podkhod%3A%2F%2Fhealth%3Fid%3D\(rec.id.uuidString)"), url)
        XCTAssertTrue(store.canUseShortcut(for: rec))

        let back = URL(string: "podkhod://health?id=\(rec.id.uuidString)&result=pulse%3D112%2C43%20max%3D151%20kcal%3D1%C2%A0318%2C5")!
        XCTAssertTrue(store.handleURL(back))
        let h = store.record(rec.id)?.health
        XCTAssertEqual(h?.avgHeartRate ?? 0, 112.43, accuracy: 0.001)
        XCTAssertEqual(h?.maxHeartRate, 151)
        XCTAssertEqual(h?.activeCalories ?? 0, 1318.5, accuracy: 0.001)
        XCTAssertEqual(h?.source, "shortcut")
        XCTAssertNil(store.healthError)

        store.handleURL(URL(string: "podkhod://health?id=\(rec.id.uuidString)&result=")!)
        XCTAssertNotNil(store.healthError, "пустой ответ — понятная ошибка")
        XCTAssertEqual(store.record(rec.id)?.health?.maxHeartRate, 151, "пустой ответ не затирает данные")
        store.healthError = nil
        store.handleURL(URL(string: "podkhod://health-error?id=test&errorMessage=Not%20found")!)
        XCTAssertTrue(store.healthError?.contains("Not found") == true)
        store.handleURL(URL(string: "podkhod://health?id=test&result=pulse%3D80")!)
        XCTAssertEqual(store.shortcutTestResult, "Команда работает. За последний час: средний пульс 80")

        store.setManualHealth(rec.id, avg: 118, max: nil, kcal: 340, minutes: 55)
        XCTAssertEqual(store.record(rec.id)?.health?.source, "manual")
        XCTAssertEqual(store.record(rec.id)?.health?.watchDuration, 3_300)
        clock.advance(7 * 3_600)
        XCTAssertFalse(store.canUseShortcut(for: rec))
        UserDefaults.standard.removeObject(forKey: "healthOn")
    }

    func testHealthKitErrorIsShown() async {
        let health = FakeHealth()
        health.authError = "Missing com.apple.developer.healthkit entitlement."
        let store = makeStore(health: health)
        let ok = await store.enableHealth()
        XCTAssertFalse(ok)
        XCTAssertFalse(store.healthEnabled)
        XCTAssertTrue(store.healthError?.contains("entitlement") == true)
    }

    func testStartStopRecordsDurationAndMovesToNextSet() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.startSet()
        XCTAssertTrue(store.isWorking)
        XCTAssertEqual(fx.permissionRequests, 1)
        clock.advance(40)
        store.stopSet()
        let log = store.log("a1w", 0)
        XCTAssertTrue(log.done)
        XCTAssertEqual(log.duration ?? 0, 40, accuracy: 0.01)
        XCTAssertEqual(log.reps, "10", "подставляется верхняя граница диапазона 6–10")
        XCTAssertEqual(store.phase, .stopped(restTarget: 150))
        XCTAssertEqual(store.currentRef, SetRef(exerciseID: "a1w", index: 1))
    }

    func testRestCountdownTicksAndEnds() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.startSet(); clock.advance(30); store.stopSet()
        store.startRest()
        XCTAssertEqual(fx.scheduledRestEnd, clock.now.addingTimeInterval(150))
        clock.advance(147.5); store.tick()   // осталось 2.5 с → сигнал «3»
        clock.advance(1.0); store.tick()     // 1.5 с → «2»
        clock.advance(1.0); store.tick()     // 0.5 с → «1»
        XCTAssertEqual(fx.feedbacks.filter { $0 == .tick }.count, 3)
        clock.advance(0.6); store.tick()
        XCTAssertEqual(store.phase, .ready)
        XCTAssertTrue(store.restJustEnded)
        XCTAssertEqual(fx.feedbacks.last, .restEnd)
        XCTAssertEqual(store.active?.restTotal ?? 0, 150, accuracy: 0.01)
    }

    func testAdjustAndSkipRest() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.startSet(); clock.advance(30); store.stopSet()
        store.startRest()
        let start = clock.now
        store.adjustRest(-15)
        XCTAssertEqual(store.phase, .resting(since: start, until: start.addingTimeInterval(135)))
        store.adjustRest(-1000)
        XCTAssertEqual(store.phase, .resting(since: start, until: start.addingTimeInterval(1)))
        clock.advance(0.5)
        store.skipRest()
        XCTAssertEqual(store.phase, .ready)
        XCTAssertNil(fx.scheduledRestEnd)
        XCTAssertEqual(store.active?.restTotal ?? 0, 0.5, accuracy: 0.01)
    }

    func testStartingSetDuringRestCancelsRest() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.startSet(); clock.advance(30); store.stopSet()
        store.startRest(); clock.advance(20)
        store.startSet()
        XCTAssertTrue(store.isWorking)
        XCTAssertNil(fx.scheduledRestEnd)
        XCTAssertEqual(store.active?.restTotal ?? 0, 20, accuracy: 0.01)
    }

    func testOutOfOrderExerciseKeepsFocus() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.startSet(SetRef(exerciseID: "a3", index: 0))
        clock.advance(50)
        store.stopSet()
        XCTAssertEqual(store.currentRef, SetRef(exerciseID: "a3", index: 1))
    }

    func testFinishBuildsRecordWithTonnageAndPR() {
        let store = makeStore()
        // Прошлая тренировка: жим 60 кг.
        store.begin(dayID: "A")
        store.startSet(); store.updateLog("a1w", 0) { $0.weight = "60"; $0.reps = "10" }
        clock.advance(30); store.stopSet()
        let first = store.finish()
        XCTAssertNotNil(first)
        XCTAssertEqual(first?.prs.count, 0, "первая тренировка не даёт рекордов")
        store.summary = nil

        clock.advance(3 * 86_400)
        store.begin(dayID: "A")
        store.startSet()
        XCTAssertEqual(store.log("a1w", 0).weight, "60", "вес подставляется из прошлой тренировки")
        store.updateLog("a1w", 0) { $0.weight = "65"; $0.reps = "8" }
        clock.advance(30); store.stopSet()
        let rec = store.finish()
        XCTAssertEqual(rec?.tonnage ?? 0, 520, accuracy: 0.01)
        XCTAssertEqual(rec?.doneSets, 1)
        XCTAssertEqual(rec?.plannedSets, 23)
        XCTAssertEqual(rec?.prs.first?.exerciseID, "a1w")
        XCTAssertEqual(rec?.prs.first?.previous, 60)
        XCTAssertEqual(store.history.count, 2)
        XCTAssertNil(store.active)
        XCTAssertEqual(store.suggestedDayID, "B")
    }

    func testFinishWithoutSetsSavesNothing() {
        let store = makeStore()
        store.begin(dayID: "B")
        XCTAssertNil(store.finish())
        XCTAssertTrue(store.history.isEmpty)
    }

    func testOverridesChangeProgramAndResizeSession() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.setOverride("a1w", sets: 5)
        XCTAssertEqual(store.active?.logs["a1w"]?.count, 5)
        XCTAssertEqual(store.exercise("a1w")?.sets, 5)
        XCTAssertEqual(store.day("A").totalSets, 24)
        store.adjustRestTarget("a1w", -30)
        XCTAssertEqual(store.exercise("a1w")?.rest, 120)
        store.resetProgram()
        XCTAssertEqual(store.exercise("a1w")?.sets, 4)
    }

    func testPersistenceRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("podkhod-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let s1 = makeStore(file: url)
        s1.begin(dayID: "B")
        s1.startSet(); clock.advance(30); s1.stopSet()
        let s2 = makeStore(file: url)
        XCTAssertEqual(s2.active?.dayID, "B")
        XCTAssertTrue(s2.log("b1", 0).done)
        XCTAssertEqual(s2.phase, .stopped(restTarget: 120))
    }

    func testRemoteSequenceAndReplay() throws {
        let s = makeStore()
        s.begin(dayID: "A"); s.startSet()
        let rev = try XCTUnwrap(s.active?.revision)
        XCTAssertFalse(s.performRemote(.resume, revision: rev, screen: .working))
        clock.advance(24)
        XCTAssertTrue(s.performRemote(.stopRest, revision: rev, screen: .working))
        XCTAssertTrue(s.isResting)
        XCTAssertFalse(s.performRemote(.stopRest, revision: rev, screen: .working))
        let rest = try XCTUnwrap(s.active?.revision)
        clock.advance(151)
        XCTAssertTrue(s.performRemote(.more, revision: rest, screen: .ready))
        XCTAssertEqual(fx.scheduledRestEnd, clock.now.addingTimeInterval(30))
        XCTAssertEqual(s.active?.restTotal, 150)
        let extended = try XCTUnwrap(s.active?.revision)
        XCTAssertTrue(s.performRemote(.skipRest, revision: extended, screen: .rest))
        XCTAssertNil(fx.scheduledRestEnd)
        XCTAssertTrue(s.performRemote(.skipExercise, revision: try XCTUnwrap(s.active?.revision), screen: .ready))
        XCTAssertEqual(s.currentExerciseID, "a2")
        XCTAssertEqual(s.doneSetsCount, 1)
    }

    func testPauseAcrossRelaunchAndConfirmFinish() throws {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: f) }
        let s = makeStore(file: f); s.begin(dayID: "A"); s.startSet()
        clock.advance(7); s.pauseWorkout(); clock.advance(42)
        let t = makeStore(file: f)
        XCTAssertTrue(t.isPaused); XCTAssertEqual(t.elapsed, 7)
        t.resumeWorkout(); clock.advance(3); t.stopSet(); t.startRest()
        XCTAssertEqual(t.log("a1w", 0).duration, 10)
        XCTAssertEqual(t.log("a1w", 0).repsSuggested, true)
        clock.advance(20); t.pauseWorkout(); clock.advance(360); t.tick()
        XCTAssertNil(fx.scheduledRestEnd); t.resumeWorkout()
        XCTAssertEqual(fx.scheduledRestEnd, clock.now.addingTimeInterval(130))
        clock.advance(5); t.pauseWorkout()
        XCTAssertTrue(t.performRemote(.finish, revision: try XCTUnwrap(t.active?.revision), screen: .paused))
        XCTAssertTrue(t.history.isEmpty)
        XCTAssertTrue(t.performRemote(.confirm, revision: try XCTUnwrap(t.active?.revision), screen: .confirm))
        XCTAssertEqual(t.history.last?.duration, 35); XCTAssertEqual(t.history.last?.restTotal, 25)
        XCTAssertEqual(t.history.last?.end, clock.now)
    }

    func testRoundsSwapBonusAndUndo() throws {
        let s = makeStore(); s.groupExercises(dayID: "A", ids: ["a1w","a2"])
        s.begin(dayID: "A"); s.startSet(); s.stopSet()
        XCTAssertEqual(s.currentExerciseID, "a2")
        s.startSet(); s.stopSet(); XCTAssertEqual(s.currentExerciseID, "a1w")
        let old = try XCTUnwrap(s.active?.revision)
        s.undoLast(); XCTAssertTrue(s.isWorking); XCTAssertEqual(s.currentExerciseID, "a2")
        XCTAssertNotEqual(old, s.active?.revision); s.stopSet()
        s.extraSet("a1w"); XCTAssertEqual(s.exercise("a1w")?.sets, 5)
        XCTAssertEqual(s.plan.days.first?.items.first?.sets, 4)
        s.undoLast(); XCTAssertEqual(s.exercise("a1w")?.sets, 4)
        s.swapExercise("a3", with: "b1"); XCTAssertTrue(s.day("A").exercises.contains { $0.id == "b1" })
        s.discardActive(); XCTAssertFalse(s.day("A").exercises.contains { $0.id == "b1" })
    }

    func testSkipThroughLastExerciseAndUndo() throws {
        let s = makeStore(); s.begin(dayID: "A"); s.startSet(); s.stopSet(auto: false)
        for _ in s.day("A").exercises { s.skipExercise() }
        XCTAssertNil(s.currentRef); XCTAssertEqual(s.controlScreen, .complete)
        guard case .stopped = s.phase else { return XCTFail("Нет кнопки завершения") }
        s.undoLast(); XCTAssertNotNil(s.currentRef)
    }

    func testInvalidMetricStringsDoNotAffectStats() {
        XCTAssertNil(SetLog(weight: "inf").weightValue)
        XCTAssertNil(SetLog(weight: "1e80").weightValue)
        XCTAssertNil(SetLog(reps: "-12").repsValue)
    }

    func testLegacy12AndExpiredCard() throws {
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: f) }
        let st = makeStore(file: f); st.begin(dayID: "A"); st.startSet(); st.stopSet(); st.startRest()
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: f)) as? [String:Any])
        obj["custom"] = nil; obj["measurements"] = nil
        var a = try XCTUnwrap(obj["active"] as? [String:Any]); a["revision"] = nil; obj["active"] = a
        try JSONSerialization.data(withJSONObject: obj).write(to: f)
        let t = makeStore(file: f); XCTAssertEqual(t.doneSetsCount, 1); XCTAssertTrue(t.isResting)
        t.resendControls(); let rev = try XCTUnwrap(t.active?.revision)
        clock.advance(160); XCTAssertFalse(t.performRemote(.extend, revision: rev, screen: .rest))
        XCTAssertTrue(t.performRemote(.start, revision: rev, screen: .ready))
        XCTAssertTrue(t.isWorking); XCTAssertEqual(t.active?.restTotal, 150)
    }
}