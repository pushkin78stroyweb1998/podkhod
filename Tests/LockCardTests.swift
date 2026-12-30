import XCTest
@testable import Podkhod

@MainActor final class LockCardTests: XCTestCase {
    func testFirstSetFromCard() async throws {
        let fx = SilentEffects()
        let s = WorkoutStore(library: testLibrary, plan: testPlan, fileURL: nil, effects: fx)
        s.begin(dayID: "A")
        let card = try XCTUnwrap(fx.lastActivity)
        XCTAssertEqual(card.actions, ["start"])
        XCTAssertEqual(fx.permissionRequests, 1, "Запрос уведомлений до блокировки, не из фонового действия")
        XCTAssertNil(s.active?.startedAt)
        XCTAssertFalse(s.controlFromCard("more", revision: card.revision, screen: card.screen))
        XCTAssertTrue(s.controlFromCard("start", revision: card.revision, screen: card.screen))
        XCTAssertTrue(s.isWorking)
        XCTAssertFalse(s.controlFromCard("start", revision: card.revision, screen: card.screen))
        XCTAssertEqual(s.doneSetsCount, 0)
        s.discardActive(); XCTAssertNil(fx.lastActivity)
    }

    func testCardStartsAfterRestAndHandlesReplay() async throws {
        let c = TestClock(), fx = SilentEffects()
        let s = WorkoutStore(library: testLibrary, plan: testPlan, fileURL: nil, effects: fx, now: { c.now })
        s.begin(dayID: "A"); s.startSet(); c.advance(25)
        func press(_ key: String, _ snap: ActivitySnapshot) -> Bool {
            s.controlFromCard(key, revision: snap.revision, screen: snap.screen)
        }
        let work = try XCTUnwrap(fx.lastActivity)
        XCTAssertEqual(work.actions, ["stopRest", "stop", "pause"])
        XCTAssertFalse(press("start", work))
        XCTAssertTrue(press("stopRest", work))
        XCTAssertFalse(press("stopRest", work))
        XCTAssertEqual(s.doneSetsCount, 1)
        let rest = try XCTUnwrap(fx.lastActivity)
        XCTAssertEqual(rest.actions, ["start", "skipRest", "extend"])
        XCTAssertTrue(press("extend", rest)); XCTAssertFalse(press("start", rest))
        XCTAssertTrue(press("skipRest", try XCTUnwrap(fx.lastActivity)))
        XCTAssertFalse(s.isWorking); XCTAssertFalse(s.isResting); XCTAssertNil(fx.scheduledRestEnd)
        XCTAssertTrue(press("start", try XCTUnwrap(fx.lastActivity)))
        XCTAssertTrue(press("pause", try XCTUnwrap(fx.lastActivity)))
        XCTAssertTrue(s.isPaused); XCTAssertTrue(press("resume", try XCTUnwrap(fx.lastActivity)))
        XCTAssertTrue(press("stop", try XCTUnwrap(fx.lastActivity)))
        XCTAssertFalse(s.isResting); XCTAssertTrue(press("rest", try XCTUnwrap(fx.lastActivity)))
        c.advance(7); XCTAssertTrue(press("start", try XCTUnwrap(fx.lastActivity)))
        XCTAssertTrue(s.isWorking); XCTAssertNil(fx.scheduledRestEnd)
        XCTAssertTrue(press("stopRest", try XCTUnwrap(fx.lastActivity)))
        let expired = try XCTUnwrap(fx.lastActivity)
        c.advance(700); XCTAssertFalse(press("extend", expired))
        XCTAssertTrue(press("start", expired)); XCTAssertTrue(s.isWorking)
        XCTAssertFalse(press("start", expired)); XCTAssertEqual(s.doneSetsCount, 3)
        XCTAssertTrue(press("pause", try XCTUnwrap(fx.lastActivity)))
        XCTAssertTrue(press("finish", try XCTUnwrap(fx.lastActivity)))
        XCTAssertEqual(fx.lastActivity?.actions, ["back", "confirm"])
        XCTAssertTrue(press("back", try XCTUnwrap(fx.lastActivity))); XCTAssertTrue(s.isPaused)
        XCTAssertTrue(press("finish", try XCTUnwrap(fx.lastActivity)))
        XCTAssertTrue(press("confirm", try XCTUnwrap(fx.lastActivity))); XCTAssertNil(s.active)
        XCTAssertEqual(s.history.last?.doneSets, 3); XCTAssertNil(fx.lastActivity)
    }
    func testReopeningUnstartedSessionRequestsPermissionBeforeCardStart() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        WorkoutStore(library: testLibrary, plan: testPlan, fileURL: file, effects: SilentEffects()).begin(dayID: "A")
        let fx = SilentEffects()
        let s = WorkoutStore(library: testLibrary, plan: testPlan, fileURL: file, effects: fx)
        let revision = try XCTUnwrap(s.active?.revision)
        s.begin(dayID: "A")
        XCTAssertEqual(fx.permissionRequests, 1)
        XCTAssertNil(s.active?.startedAt)
        XCTAssertTrue(s.controlFromCard("start", revision: revision, screen: "ready"))
        s.begin(dayID: "A")
        XCTAssertEqual(fx.permissionRequests, 1, "Ни фоновая команда, ни уже начатая сессия не запрашивают доступ")
    }

    func testFailedCardWriteKeepsSessionAndDoesNotPublishEffects() async throws {
        for action in ["stopRest", "start", "skipRest", "extend", "confirm"] {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
            defer { try? FileManager.default.removeItem(at: dir) }
            let file = dir.appendingPathComponent("state.json")
            let fx = SilentEffects(), c = TestClock()
            let s = WorkoutStore(library: testLibrary, plan: testPlan, fileURL: file, effects: fx, now: { c.now })
            s.begin(dayID: "A"); s.startSet(); c.advance(20)
            if action != "stopRest" { s.stopSet(auto: true) }
            if action == "confirm" {
                s.startSet(); s.pauseWorkout()
                XCTAssertTrue(s.controlFromCard("finish", revision: s.active?.revision, screen: "paused"))
            }
            if action == "start" { c.now = try XCTUnwrap(fx.scheduledRestEnd) }
            if action == "skipRest" { c.now = try XCTUnwrap(fx.scheduledRestEnd).addingTimeInterval(-1) }
            let card = try XCTUnwrap(fx.lastActivity)
            let feedbacks = fx.feedbacks, alarm = fx.scheduledRestEnd, undo = s.previousSession?.revision
            let saved = try JSONDecoder().decode(PersistedState.self, from: Data(contentsOf: file))
            var changes = 0
            s.controlsChanged = { changes += 1 }
            // A directory at the destination makes atomic replacement fail even when running as root.
            try FileManager.default.moveItem(at: file, to: dir.appendingPathComponent("original.json"))
            try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
            XCTAssertFalse(s.controlFromCard(action, revision: card.revision, screen: card.screen), action)
            XCTAssertNotNil(s.storageWarning)
            XCTAssertEqual(s.active?.revision, saved.active?.revision, action)
            XCTAssertEqual(s.active?.phase, saved.active?.phase, action)
            XCTAssertEqual(s.active?.current, saved.active?.current, action)
            XCTAssertEqual(s.doneSetsCount, saved.active?.logs.values.flatMap { $0 }.filter(\.done).count, action)
            XCTAssertEqual(s.history, saved.history)
            XCTAssertNil(s.summary); XCTAssertNil(s.restEndedAt)
            XCTAssertEqual(s.previousSession?.revision, undo)
            XCTAssertEqual(changes, 0)
            XCTAssertEqual(fx.feedbacks, feedbacks)
            XCTAssertEqual(fx.scheduledRestEnd, alarm)
            XCTAssertEqual(fx.lastActivity?.revision, card.revision, action)
            XCTAssertEqual(fx.lastActivity?.screen, card.screen, action)
            if action == "skipRest" {
                s.tick()
                XCTAssertEqual(fx.feedbacks, feedbacks + [.tick], "Отклонённая команда не должна поглотить тик")
            }
        }
    }

    func testRestNotificationsWaitForAddThenCancelAndReplace() async {
        var events: [String] = []
        var wrist = false
        let queue = RestNotificationQueue(wristControls: { wrist }, remove: { delivered in
            events.append(delivered ? "cancel" : "replace")
        }, add: { _, title, _ in
            events.append("begin \(title)")
            await Task.yield()
            if title == "failure" { throw CocoaError(.fileWriteUnknown) }
            events.append("end \(title)")
        })
        queue.onFailure = { _ in events.append("error") }
        queue.schedule(at: Date(), title: "first", body: "")
        queue.cancel()
        queue.schedule(at: Date(), title: "failure", body: "")
        queue.schedule(at: Date(), title: "last", body: "")
        await queue.flush()
        XCTAssertEqual(events, ["replace", "begin first", "end first", "cancel", "replace", "begin failure",
                                "error", "replace", "begin last", "end last"])
        events.removeAll()
        wrist = true
        queue.schedule(at: Date(), title: "duplicate", body: "")
        await queue.flush()
        XCTAssertTrue(events.isEmpty)
    }

    func testColdCardAndDifferentSession() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let fx = SilentEffects(), c = TestClock()
        func load() -> WorkoutStore { WorkoutStore(library: testLibrary, plan: testPlan, fileURL: file, effects: fx, now: { c.now }) }
        let first = load(); first.begin(dayID: "A"); first.startSet(); c.advance(20)
        let card = try XCTUnwrap(fx.lastActivity)
        let second = load()
        XCTAssertFalse(second.controlFromCard("stop", revision: card.revision, screen: "ready"))
        XCTAssertTrue(second.controlFromCard("stop", revision: card.revision, screen: card.screen))
        XCTAssertEqual(load().doneSetsCount, 1)
        second.discardActive(); second.begin(dayID: "A"); second.startSet()
        XCTAssertFalse(second.controlFromCard("stop", revision: card.revision, screen: card.screen))
        XCTAssertTrue(second.isWorking)
    }
}
