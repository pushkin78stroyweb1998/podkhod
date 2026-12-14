import XCTest
@testable import Podkhod

final class TestClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s) }
}

@MainActor
final class WorkoutStoreTests: XCTestCase {
    // XCTest создаёт новый экземпляр класса на каждый тест, поэтому состояние не протекает.
    private lazy var clock = TestClock()
    private lazy var fx = SilentEffects()

    private func makeStore(file: URL? = nil) -> WorkoutStore {
        UserDefaults.standard.removeObject(forKey: "autoRest")
        let c = clock
        return WorkoutStore(program: .bundled, fileURL: file, effects: fx, now: { c.now })
    }

    func testBundledProgramAndArt() {
        let p = Program.bundled
        XCTAssertEqual(p.days.count, 2)
        XCTAssertEqual(p.days.map { $0.exercises.count }, [7, 7])
        XCTAssertEqual(p.days[0].totalSets, 23)
        XCTAssertEqual(p.days[1].totalSets, 22)
        for ex in p.days.flatMap(\.exercises) {
            XCTAssertNotNil(Bundle.main.path(forResource: "\(ex.image)_1", ofType: "jpg"), ex.id)
            XCTAssertNotNil(Bundle.main.path(forResource: "\(ex.image)_2", ofType: "jpg"), ex.id)
        }
    }

    func testStartStopRecordsDurationAndMovesToNextSet() {
        let store = makeStore()
        store.begin(dayID: "A")
        store.startSet()
        XCTAssertTrue(store.isWorking)
        XCTAssertEqual(fx.permissionRequests, 1)
        clock.advance(40)
        store.stopSet()
        let log = store.log("А1", 0)
        XCTAssertTrue(log.done)
        XCTAssertEqual(log.duration ?? 0, 40, accuracy: 0.01)
        XCTAssertEqual(log.reps, "10", "подставляется верхняя граница диапазона 6–10")
        XCTAssertEqual(store.phase, .stopped(restTarget: 150))
        XCTAssertEqual(store.currentRef, SetRef(exerciseID: "А1", index: 1))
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
        store.startSet(SetRef(exerciseID: "А3", index: 0))
        clock.advance(50)
        store.stopSet()
        XCTAssertEqual(store.currentRef, SetRef(exerciseID: "А3", index: 1))
    }

    func testFinishBuildsRecordWithTonnageAndPR() {
        let store = makeStore()
        // Прошлая тренировка: жим 60 кг.
        store.begin(dayID: "A")
        store.startSet(); store.updateLog("А1", 0) { $0.weight = "60"; $0.reps = "10" }
        clock.advance(30); store.stopSet()
        let first = store.finish()
        XCTAssertNotNil(first)
        XCTAssertEqual(first?.prs.count, 0, "первая тренировка не даёт рекордов")
        store.summary = nil

        clock.advance(3 * 86_400)
        store.begin(dayID: "A")
        store.startSet()
        XCTAssertEqual(store.log("А1", 0).weight, "60", "вес подставляется из прошлой тренировки")
        store.updateLog("А1", 0) { $0.weight = "65"; $0.reps = "8" }
        clock.advance(30); store.stopSet()
        let rec = store.finish()
        XCTAssertEqual(rec?.tonnage ?? 0, 520, accuracy: 0.01)
        XCTAssertEqual(rec?.doneSets, 1)
        XCTAssertEqual(rec?.plannedSets, 23)
        XCTAssertEqual(rec?.prs.first?.exerciseID, "А1")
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
        store.setOverride("А1", sets: 5)
        XCTAssertEqual(store.exercise("А1")?.sets, 5)
        XCTAssertEqual(store.day("A").totalSets, 24)
        store.adjustRestTarget("А1", -30)
        XCTAssertEqual(store.exercise("А1")?.rest, 120)
        store.resetProgram()
        XCTAssertEqual(store.exercise("А1")?.sets, 4)
    }

    func testPersistenceRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("podkhod-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let s1 = makeStore(file: url)
        s1.begin(dayID: "B")
        s1.startSet(); clock.advance(30); s1.stopSet()
        let s2 = makeStore(file: url)
        XCTAssertEqual(s2.active?.dayID, "B")
        XCTAssertTrue(s2.log("Б1", 0).done)
        XCTAssertEqual(s2.phase, .stopped(restTarget: 120))
    }
}
