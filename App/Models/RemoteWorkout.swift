import Foundation

// Each notification belongs to a single persisted state transition.
enum RemoteButton: String, CaseIterable {
    case start, stop, stopRest, rest, skipRest, skipExercise, extend, more, pause, resume, finish, confirm, back, probe
    var label: String {
        switch self {
        case .start: return "Начать подход"
        case .stop: return "Стоп без отдыха"
        case .stopRest: return "Стоп и начать отдых"
        case .rest: return "Начать отдых"
        case .skipRest: return "Закончить отдых"
        case .skipExercise: return "Пропустить упражнение"
        case .extend: return "+15 секунд"
        case .more: return "Ещё 30 секунд"
        case .pause: return "Пауза тренировки"
        case .resume: return "Продолжить"
        case .finish: return "Завершить тренировку…"
        case .confirm: return "Подтвердить завершение"
        case .back: return "Назад"
        case .probe: return "Проверить связь"
        }
    }
}

enum RemoteScreen: String, CaseIterable {
    case working, stopped, rest, ready, paused, complete, confirm, test
    var buttons: [RemoteButton] {
        switch self {
        case .working: return [.stopRest, .stop, .pause]
        case .stopped: return [.rest, .start, .pause, .skipExercise]
        case .rest: return [.skipRest, .start, .extend, .pause]
        case .ready: return [.start, .more, .skipExercise, .pause]
        case .paused: return [.resume, .finish]
        case .complete: return [.finish]
        case .confirm: return [.back, .confirm]
        case .test: return [.probe]
        }
    }
}

@MainActor
extension WorkoutStore {
    var currentItems: [PlanItem] {
        guard let a = active else { return [] }
        return a.localItems ?? plan.days.first { $0.id == a.dayID }?.items ?? []
    }
    var isPaused: Bool { active?.pausedAt != nil }
    var controlScreen: RemoteScreen {
        if active?.confirming == true { return .confirm }
        if isPaused { return .paused }
        if currentRef == nil { return .complete }
        switch phase {
        case .working: return .working
        case .ready: return .ready
        case .stopped: return .stopped
        case .resting: return .rest
        }
    }
    func saveUndo() { previousSession = active }
    func publish(_ a: Session) {
        var s = a
        s.revision = UUID()
        mutate { $0.active = s }
        resyncActivity()
        controlsChanged?()
    }
    func resendControls() {
        tick()
        guard let s = active else { controlsChanged?(); return }
        publish(s)
    }
    func pauseWorkout() {
        guard !isPaused, active?.startedAt != nil else { return }
        tick()
        guard var s = active else { return }
        saveUndo(); s.pausedAt = now(); effects.cancelRestEnd(); publish(s)
    }
    func resumeWorkout() {
        guard var s = active, let at = s.pausedAt else { return }
        saveUndo(); s.confirming = nil
        let diff = max(0, now().timeIntervalSince(at))
        s.pauseTotal = (s.pauseTotal ?? 0) + diff
        s.pausedAt = nil
        switch s.phase {
        case .working(let start): s.phase = .working(since: start.addingTimeInterval(diff))
        case .resting(let start, let end):
            s.phase = .resting(since: start.addingTimeInterval(diff), until: end.addingTimeInterval(diff))
        default: break
        }
        publish(s); restoreAlarm()
    }
    private func restoreAlarm() {
        if case .resting(_, let end) = phase, !isPaused {
            effects.scheduleRestEnd(at: end, title: "Отдых окончен", body: nextSetText)
        }
    }
    func undoLast() {
        guard let old = previousSession, old.dayID == active?.dayID else { return }
        previousSession = nil; effects.cancelRestEnd(); restEndedAt = old.lastRestEnd
        var s = old; s.confirming = nil
        if case .resting(let since, let until) = s.phase, s.pausedAt == nil, until <= now() {
            s.phase = .ready; s.restTotal += max(0, until.timeIntervalSince(since)); s.lastRestEnd = until
            restEndedAt = until
        }
        publish(s); restoreAlarm()
    }
    func groupExercises(dayID: String, ids: [String]) {
        guard active?.dayID != dayID, var d = plan.days.first(where: { $0.id == dayID }) else { return }
        let chosen = Set(ids)
        let key = UUID().uuidString
        for i in d.items.indices where chosen.isEmpty || chosen.contains(d.items[i].exerciseID) {
            d.items[i].block = chosen.count >= 2 ? key : nil
        }
        let grouped = Dictionary(grouping: d.items.compactMap(\.block), by: { $0 })
        for i in d.items.indices {
            if let key = d.items[i].block, grouped[key]?.count == 1 { d.items[i].block = nil }
        }
        var p = plan
        if let n = p.days.firstIndex(where: { $0.id == dayID }) { p.days[n] = d; mutate { $0.plan = p } }
    }
    func roundNext(_ id: String) -> SetRef? {
        let items = currentItems
        guard let group = items.first(where: { $0.exerciseID == id })?.block else { return nil }
        // Least completed round, ties in plan order. Unequal set counts are supported.
        var next: SetRef?
        for item in items where item.block == group {
            if let i = firstUndoneIndex(item.exerciseID), i < (next?.index ?? Int.max) {
                next = SetRef(exerciseID: item.exerciseID, index: i)
            }
        }
        return next
    }
    func extraSet(_ id: String) {
        var items = currentItems
        guard var s = active, !isPaused, let i = items.firstIndex(where: { $0.exerciseID == id }), items[i].sets < 30 else { return }
        saveUndo(); let n = items[i].sets; items[i].sets += 1
        s.localItems = items
        var logs = s.logs[id] ?? []
        while logs.count <= n { logs.append(SetLog()) }
        s.logs[id] = logs; s.skipped?.removeAll { $0 == id }
        if s.current == nil { s.current = SetRef(exerciseID: id, index: n); s.phase = .ready }
        publish(s)
    }
    func swapExercise(_ id: String, with target: String) {
        var items = currentItems
        guard var s = active, !isPaused, !isWorking, !isResting, let i = items.firstIndex(where: { $0.exerciseID == id }),
              !items.contains(where: { $0.exerciseID == target }), let lib = library.get(target),
              !(s.logs[id] ?? []).contains(where: \.done) else { return }
        saveUndo(); let block = items[i].block
        items[i] = PlanItem(lib); items[i].block = block
        s.localItems = items; s.logs[id] = nil; s.logs[target] = Array(repeating: SetLog(), count: lib.sets)
        s.skipped?.removeAll { $0 == id || $0 == target }
        if s.current?.exerciseID == id || s.current == nil { s.current = SetRef(exerciseID: target, index: 0) }
        publish(s)
    }
    func skipExercise() {
        guard !isWorking, !isResting, !isPaused, var s = active, let id = s.current?.exerciseID else { return }
        saveUndo(); s.skipped = (s.skipped ?? []) + [id]
        mutate { $0.active = s }
        s.current = nextUndone(preferring: id)
        s.phase = s.current == nil ? .stopped(restTarget: 90) : .ready
        publish(s)
    }
    @discardableResult
    func performRemote(_ action: RemoteButton, revision: UUID, screen: RemoteScreen) -> Bool {
        guard active?.revision == revision else { return false }
        tick()
        guard let a = active, a.revision == revision, screen == controlScreen, screen.buttons.contains(action) else { return false }
        switch action {
        case .start: startSet()
        case .stop: stopSet(auto: false)
        case .stopRest: stopSet(auto: true)
        case .rest: startRest()
        case .skipRest: skipRest()
        case .extend: adjustRest(15)
        case .skipExercise: skipExercise()
        case .more:
            var s = a; saveUndo(); s.phase = .resting(since: now(), until: now().addingTimeInterval(30))
            s.lastRestEnd = nil; restEndedAt = nil; publish(s); restoreAlarm()
        case .pause: pauseWorkout()
        case .resume: resumeWorkout()
        case .finish, .back:
            var s = a; s.confirming = action == .finish; publish(s)
        case .confirm: finishFromControls()
        case .probe: return false
        }
        return true
    }
    func finishFromControls() {
        // Save completed sets only. Never mark an interrupted set as completed.
        if isWorking { mutate { $0.active?.phase = .ready } }
        _ = finish()
    }
}

extension RemoteScreen {
    var cardButtons: [RemoteButton] {
        switch self {
        case .working: return [.stopRest, .stop, .pause]
        case .rest: return [.start, .skipRest, .extend]
        case .ready: return [.start, .more, .pause]
        case .stopped: return [.rest, .start, .pause]
        case .paused: return [.resume, .finish]
        case .complete: return [.finish]
        case .confirm: return [.back, .confirm]
        case .test: return []
        }
    }
}

@MainActor extension WorkoutStore {
    var availableCardButtons: [RemoteButton] {
        guard let active else { return [] }
        if active.startedAt == nil { return active.current == nil ? [] : [.start] }
        return controlScreen.cardButtons
    }

    @discardableResult
    func controlFromCard(_ key: String, revision: UUID?, screen: String) -> Bool {
        guard storageWarning == nil, let revision, active?.revision == revision,
              let origin = RemoteScreen(rawValue: screen), let action = RemoteButton(rawValue: key),
              origin.cardButtons.contains(action) else { return false }
        return commitCardCommand { draft in
            draft.tick()
            // Expiry keeps the same revision. A start tap at 0:00 still means start this exact next set.
            let actual = draft.controlScreen
            let afterExpiry = origin == .rest && actual == .ready && action == .start && draft.active?.lastRestEnd != nil
            guard (origin == actual || afterExpiry), draft.availableCardButtons.contains(action) else { return false }
            return draft.performRemote(action, revision: revision, screen: actual)
        }
    }
}
