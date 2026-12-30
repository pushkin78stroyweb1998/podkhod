import Foundation
import Observation

enum FeedbackKind {
    case start, stop, tick, restStart, restEnd
}

/// Снимок состояния для Live Activity (без зависимости стора от ActivityKit).
struct ActivitySnapshot: Equatable {
    var dayTitle: String
    var phase: String
    var exercise: String
    var detail: String
    var start: Date
    var end: Date?
    var progress: Double
    var revision: UUID?
    var screen: String = ""
    var actions: [String] = []
    var cardio = false
}

@MainActor
final class RestNotificationQueue {
    private var pending: Task<Void, Never>?
    private let wristControls: () -> Bool
    private let remove: (_ includeDelivered: Bool) -> Void
    private let add: @MainActor (Date, String, String) async throws -> Void
    var onFailure: ((Error) -> Void)?

    init(wristControls: @escaping () -> Bool, remove: @escaping (Bool) -> Void,
         add: @escaping @MainActor (Date, String, String) async throws -> Void) {
        self.wristControls = wristControls
        self.remove = remove
        self.add = add
    }

    func schedule(at date: Date, title: String, body: String) {
        guard !wristControls() else { return }
        enqueue {
            guard !self.wristControls() else { return }
            self.remove(false)
            do {
                try await self.add(date, title, body)
                // Wrist controls may have taken over while iOS was accepting the request.
                if self.wristControls() { self.remove(true) }
            } catch { self.onFailure?(error) }
        }
    }

    func cancel() { enqueue { self.remove(true) } }
    func flush() async { await pending?.value }

    // A cancel or replacement must not race an earlier add suspended inside iOS.
    private func enqueue(_ operation: @escaping @MainActor () async -> Void) {
        let prior = pending
        pending = Task { @MainActor in
            await prior?.value
            await operation()
        }
    }
}

/// Побочные эффекты: уведомления, звук, вибрация, Live Activity.
@MainActor
protocol WorkoutEffects: AnyObject {
    var restNotifications: RestNotificationQueue? { get }
    func requestPermissions()
    func scheduleRestEnd(at date: Date, title: String, body: String)
    func cancelRestEnd()
    func feedback(_ kind: FeedbackKind)
    func activity(_ snapshot: ActivitySnapshot?)
}

extension WorkoutEffects {
    var restNotifications: RestNotificationQueue? { nil }
}

/// Эффекты-заглушка: для тестов и демо-режима скриншотов.
@MainActor
final class SilentEffects: WorkoutEffects {
    private(set) var feedbacks: [FeedbackKind] = []
    private(set) var scheduledRestEnd: Date?
    private(set) var lastActivity: ActivitySnapshot?
    private(set) var permissionRequests = 0

    func requestPermissions() { permissionRequests += 1 }
    func scheduleRestEnd(at date: Date, title: String, body: String) { scheduledRestEnd = date }
    func cancelRestEnd() { scheduledRestEnd = nil }
    func feedback(_ kind: FeedbackKind) { feedbacks.append(kind) }
    func activity(_ snapshot: ActivitySnapshot?) { lastActivity = snapshot }
}

/// Источник пульса и калорий (HealthKit на устройстве, заглушка в тестах).
@MainActor
protocol HealthProvider: AnyObject {
    var isAvailable: Bool { get }
    /// Есть ли у подписи приложения право на HealthKit. С бесплатным Apple ID — нет.
    var isEntitled: Bool { get }
    /// nil — доступ запрошен; иначе текст ошибки iOS.
    func requestAuthorization() async -> String?
    func stats(start: Date, end: Date) async -> HealthStats?
}

@MainActor
@Observable
final class WorkoutStore {
    let baseLibrary: ExerciseLibrary
    var library: ExerciseLibrary {
        guard !state.custom.isEmpty else { return baseLibrary }
        return ExerciseLibrary(groups: baseLibrary.groups, equip: baseLibrary.equip,
                               legacyIDs: baseLibrary.legacyIDs, exercises: baseLibrary.exercises + state.custom)
    }
    var previousSession: Session?
    @ObservationIgnored var controlsChanged: (() -> Void)?
    var storageWarning: String?
    var notificationIssue: String?
    var probeResult: String?
    private var unreadable = false
    let defaultPlan: Plan
    private(set) var state: PersistedState
    /// Итог только что завершённой тренировки (показывается на экране «Готово!»).
    var summary: WorkoutRecord?
    /// Момент окончания последнего отдыха — для подсказки «Отдых окончен!».
    var restEndedAt: Date?
    /// Идёт поиск данных Apple Watch.
    private(set) var healthLoading = false

    @ObservationIgnored let effects: WorkoutEffects
    @ObservationIgnored var health: HealthProvider?
    @ObservationIgnored private let fileURL: URL?
    @ObservationIgnored var now: () -> Date
    @ObservationIgnored private var lastTickSecond: Int?

    init(library: ExerciseLibrary, plan: Plan, fileURL: URL?, effects: WorkoutEffects,
         health: HealthProvider? = nil, now: @escaping () -> Date = Date.init) {
        self.baseLibrary = library
        self.defaultPlan = plan
        self.fileURL = fileURL
        self.effects = effects
        self.health = health
        self.now = now
        if let fileURL, let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode(PersistedState.self, from: data) {
            self.state = saved
        } else {
            self.state = PersistedState()
            if let fileURL, FileManager.default.fileExists(atPath: fileURL.path) {
                unreadable = true
                storageWarning = "Не удалось прочитать данные. Исходный файл не изменён. Не удаляйте приложение."
            }
        }
        migrateLegacy()
        restEndedAt = state.active?.lastRestEnd
        effects.restNotifications?.onFailure = { [weak self] error in
            self?.notificationIssue = "Не удалось запланировать уведомление: \(error.localizedDescription)"
        }
    }

    static func live() -> WorkoutStore {
        WorkoutStore(library: .bundled, plan: .bundledDefault, fileURL: defaultURL(), effects: LiveEffects(),
                     health: HealthKitProvider())
    }

    static func defaultURL() -> URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("state.json")
    }

    // MARK: - Persistence

    func mutate(_ body: (inout PersistedState) -> Void) {
        var copy = state
        body(&copy)
        state = copy
        persist(state)
    }

    // Run the entire card transition (including tick and nested mutations) on a
    // value copy. No file, observers, notification delegate or Health provider
    // are attached to the draft. Only the final state can become visible.
    func commitCardCommand(_ command: (WorkoutStore) -> Bool) -> Bool {
        let buffer = CardEffects()
        let draft = WorkoutStore(library: baseLibrary, plan: defaultPlan, fileURL: nil, effects: buffer, now: now)
        draft.state = state
        draft.previousSession = previousSession
        draft.summary = summary
        draft.restEndedAt = restEndedAt
        draft.lastTickSecond = lastTickSecond

        let accepted = command(draft) && draft.active?.revision != active?.revision
        // An expired rest can advance to ready even if the tap itself was stale.
        guard accepted || (isResting && draft.phase == .ready), persist(draft.state) else { return false }
        state = draft.state
        previousSession = draft.previousSession
        summary = draft.summary
        restEndedAt = draft.restEndedAt
        lastTickSecond = draft.lastTickSecond
        for effect in buffer.pending { effect(effects) }
        syncActivity()
        if accepted { controlsChanged?() }
        if active == nil, let id = summary?.id { scheduleHealthRefresh(id) }
        return accepted
    }

    @MainActor private final class CardEffects: WorkoutEffects {
        var pending: [(WorkoutEffects) -> Void] = []
        func requestPermissions() {} // Foreground only.
        func activity(_ snapshot: ActivitySnapshot?) {} // Publish once, after commit.
        func scheduleRestEnd(at date: Date, title: String, body: String) {
            pending.append { $0.scheduleRestEnd(at: date, title: title, body: body) }
        }
        func cancelRestEnd() { pending.append { $0.cancelRestEnd() } }
        func feedback(_ kind: FeedbackKind) { pending.append { $0.feedback(kind) } }
    }

    func replaceData(_ data: PersistedState) throws {
        guard !unreadable, active == nil, data.active == nil else { throw CocoaError(.fileWriteNoPermission) }
        if let fileURL {
            let encoded = try JSONEncoder().encode(data)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                let prev = fileURL.deletingLastPathComponent().appendingPathComponent("before-import.json")
                try Data(contentsOf: fileURL).write(to: prev, options: .atomic)
            }
            try encoded.write(to: fileURL, options: .atomic)
        }
        previousSession = nil; summary = nil; state = data; storageWarning = nil
    }

    @discardableResult
    private func persist(_ candidate: PersistedState) -> Bool {
        guard !unreadable else { return false }
        guard let fileURL else { return true }
        do {
            let data = try JSONEncoder().encode(candidate)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            storageWarning = "Не удалось сохранить изменения. Проверьте свободное место."
            return false
        }
    }

    /// Версия 1.0 хранила упражнения под кодами «А1»…«Б7» и правки отдельно (overrides).
    private func migrateLegacy() {
        let map = library.legacyIDs
        func fix(_ id: String) -> String { map[id] ?? id }
        func fixLogs(_ logs: [String: [SetLog]]) -> [String: [SetLog]] {
            Dictionary(logs.map { (fix($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
        }
        let needs = state.history.contains { $0.logs.keys.contains { map[$0] != nil } }
            || (state.active?.logs.keys.contains { map[$0] != nil } ?? false)
            || !state.overrides.isEmpty
        guard needs else { return }
        var st = state
        st.history = st.history.map { r in
            var r = r
            r.logs = fixLogs(r.logs)
            r.prs = r.prs.map { var p = $0; p.exerciseID = fix(p.exerciseID); return p }
            return r
        }
        if var a = st.active {
            a.logs = fixLogs(a.logs)
            if let c = a.current { a.current = SetRef(exerciseID: fix(c.exerciseID), index: c.index) }
            st.active = a
        }
        if !st.overrides.isEmpty {
            var plan = st.plan ?? defaultPlan
            for (key, o) in st.overrides {
                let id = fix(key)
                for di in plan.days.indices {
                    for ii in plan.days[di].items.indices where plan.days[di].items[ii].exerciseID == id {
                        if let v = o.sets { plan.days[di].items[ii].sets = v }
                        if let v = o.reps, !v.isEmpty { plan.days[di].items[ii].reps = v }
                        if let v = o.rest { plan.days[di].items[ii].rest = v }
                    }
                }
            }
            st.plan = plan
            st.overrides = [:]
        }
        state = st
        persist(state)
    }

    // MARK: - Program

    var plan: Plan { state.plan ?? defaultPlan }

    var program: Program {
        var p = plan
        if let a = active, let items = a.localItems, let i = p.days.firstIndex(where: { $0.id == a.dayID }) { p.days[i].items = items }
        return Program.build(p, library: library)
    }

    var isCustomPlan: Bool { state.plan != nil && state.plan != defaultPlan }

    func day(_ id: String) -> TrainingDay {
        let days = program.days
        if let d = days.first(where: { $0.id == id }) { return d }
        return days.first ?? TrainingDay(id: id, letter: "А", title: "Тренировка", subtitle: "", exercises: [])
    }

    func hasDay(_ id: String) -> Bool { plan.days.contains { $0.id == id } }

    /// Упражнение с параметрами из текущей тренировки (или любого дня программы, или из библиотеки).
    func exercise(_ id: String) -> Exercise? {
        let days = program.days
        if let a = state.active, let d = days.first(where: { $0.id == a.dayID }),
           let e = d.exercises.first(where: { $0.id == id }) { return e }
        for d in days {
            if let e = d.exercises.first(where: { $0.id == id }) { return e }
        }
        return library.get(id).map { Exercise($0) }
    }

    // MARK: - Plan editing

    private func editPlan(_ body: (inout Plan) -> Void) {
        var p = plan
        body(&p)
        mutate { st in
            st.plan = p
            // Новые упражнения текущей тренировки получают строки подходов.
            if var s = st.active, let d = p.days.first(where: { $0.id == s.dayID }) {
                if var local = s.localItems {
                    let oldIDs = Set(plan.days.first(where: { $0.id == s.dayID })?.items.map(\.exerciseID) ?? [])
                    for new in d.items where !oldIDs.contains(new.exerciseID) && !local.contains(where: { $0.exerciseID == new.exerciseID }) { local.append(new) }
                    s.localItems = local
                }
                for item in s.localItems ?? d.items {
                    var arr = s.logs[item.exerciseID] ?? []
                    while arr.count < item.sets { arr.append(SetLog()) }
                    s.logs[item.exerciseID] = arr
                }
                st.active = s
            }
        }
    }

    @discardableResult
    func addDay() -> String {
        let id = "d" + UUID().uuidString.prefix(8).lowercased()
        editPlan { p in
            let letter = Plan.letter(at: p.days.count)
            p.days.append(PlanDay(id: id, title: "День \(letter)", items: []))
        }
        return id
    }

    func removeDay(_ id: String) {
        guard plan.days.count > 1 else { return }
        if state.active?.dayID == id { discardActive() }
        editPlan { $0.days.removeAll { $0.id == id } }
    }

    func moveDays(from: IndexSet, to: Int) {
        editPlan { $0.days.moveItems(from: from, to: to) }
    }

    func renameDay(_ id: String, _ title: String) {
        editPlan { p in
            if let i = p.days.firstIndex(where: { $0.id == id }) { p.days[i].title = title }
        }
    }

    func addExercise(_ exerciseID: String, to dayID: String) {
        guard let lib = library.get(exerciseID) else { return }
        editPlan { p in
            guard let i = p.days.firstIndex(where: { $0.id == dayID }),
                  !p.days[i].items.contains(where: { $0.exerciseID == exerciseID }) else { return }
            p.days[i].items.append(PlanItem(lib))
        }
    }

    func removeExercise(_ exerciseID: String, from dayID: String) {
        editPlan { p in
            if let i = p.days.firstIndex(where: { $0.id == dayID }) { p.days[i].items.removeAll { $0.exerciseID == exerciseID } }
        }
    }

    func moveExercises(in dayID: String, from: IndexSet, to: Int) {
        editPlan { p in
            if let i = p.days.firstIndex(where: { $0.id == dayID }) { p.days[i].items.moveItems(from: from, to: to) }
        }
    }

    func contains(_ exerciseID: String, dayID: String) -> Bool {
        plan.days.first { $0.id == dayID }?.items.contains { $0.exerciseID == exerciseID } ?? false
    }

    /// Меняет подходы/повторы/отдых упражнения в дне (по умолчанию — в текущей тренировке или во всех днях).
    func setOverride(_ exerciseID: String, dayID: String? = nil, sets: Int? = nil, reps: String? = nil, rest: Int? = nil, cardioMinutes: Int? = nil) {
        let minutes = CardioKind(rawValue: exerciseID) == nil ? nil : cardioMinutes.map { min(180, max(1, $0)) }
        if let a = active, dayID == nil || dayID == a.dayID,
           var items = a.localItems, let index = items.firstIndex(where: { $0.exerciseID == exerciseID }) {
            if let minutes { items[index].cardioMinutes = minutes }
            if let rest { items[index].rest = max(15,min(600,rest)) }
            if let reps { items[index].reps = reps }
            if let sets { items[index].sets = max(1,min(10,sets)) }
            mutate { $0.active?.localItems = items }; return
        }
        let target = dayID ?? (state.active.flatMap { contains(exerciseID, dayID: $0.dayID) ? $0.dayID : nil })
        editPlan { p in
            for di in p.days.indices where target == nil || p.days[di].id == target {
                for ii in p.days[di].items.indices where p.days[di].items[ii].exerciseID == exerciseID {
                    if let minutes { p.days[di].items[ii].cardioMinutes = minutes }
                    if let sets { p.days[di].items[ii].sets = max(1, min(10, sets)) }
                    if let reps { p.days[di].items[ii].reps = reps }
                    if let rest { p.days[di].items[ii].rest = max(15, min(600, rest)) }
                }
            }
        }
    }

    func adjustRestTarget(_ exerciseID: String, _ delta: Int) {
        guard let ex = exercise(exerciseID) else { return }
        setOverride(exerciseID, rest: ex.rest + delta)
        if case .stopped = phase, currentExerciseID == exerciseID, let updated = exercise(exerciseID) {
            mutate { $0.active?.phase = .stopped(restTarget: updated.rest) }
        }
    }

    func resetProgram() {
        if let a = state.active, !defaultPlan.days.contains(where: { $0.id == a.dayID }) { discardActive() }
        mutate { $0.plan = nil; $0.overrides = [:] }
    }

    // MARK: - Session access

    var active: Session? { state.active }
    var phase: Phase { state.active?.phase ?? .ready }
    var currentRef: SetRef? { state.active?.current }
    var currentExerciseID: String? { state.active?.current?.exerciseID }
    var currentExercise: Exercise? { currentExerciseID.flatMap(exercise) }

    var isWorking: Bool { if case .working = phase { return true } else { return false } }
    var isResting: Bool { if case .resting = phase { return true } else { return false } }

    var restJustEnded: Bool {
        guard restEndedAt != nil, case .ready = phase else { return false }
        return true
    }

    func log(_ exerciseID: String, _ index: Int) -> SetLog {
        guard let arr = state.active?.logs[exerciseID], index >= 0, index < arr.count else { return SetLog() }
        return arr[index]
    }

    func isCurrent(_ exerciseID: String, _ index: Int) -> Bool {
        state.active?.current == SetRef(exerciseID: exerciseID, index: index)
    }

    func updateLog(_ exerciseID: String, _ index: Int, _ change: (inout SetLog) -> Void) {
        guard state.active != nil else { return }
        mutate { st in
            guard var s = st.active else { return }
            var arr = s.logs[exerciseID] ?? []
            while arr.count <= index { arr.append(SetLog()) }
            let prior = arr[index].reps
            change(&arr[index])
            if let kind = CardioKind(rawValue: exerciseID) {
                guard arr[index].cardio?.valid(for: kind) != false else { return }
                arr[index].weight = ""; arr[index].reps = ""; arr[index].repsSuggested = nil
            } else { arr[index].cardio = nil }
            if arr[index].reps != prior { arr[index].repsSuggested = false }
            s.logs[exerciseID] = arr
            st.active = s
        }
    }

    func doneCount(_ exerciseID: String) -> Int {
        guard let ex = exercise(exerciseID) else { return 0 }
        return (0..<ex.sets).filter { log(exerciseID, $0).done }.count
    }

    func isExerciseDone(_ exerciseID: String) -> Bool {
        guard let ex = exercise(exerciseID) else { return false }
        return doneCount(exerciseID) >= ex.sets
    }

    func firstUndoneIndex(_ exerciseID: String) -> Int? {
        guard active?.skipped?.contains(exerciseID) != true, let ex = exercise(exerciseID) else { return nil }
        return (0..<ex.sets).first { !log(exerciseID, $0).done }
    }

    /// Следующий невыполненный подход: сначала в текущем упражнении, затем по порядку.
    func nextUndone(preferring exerciseID: String?) -> SetRef? {
        guard let s = state.active else { return nil }
        if let exerciseID, let next = roundNext(exerciseID) { return next }
        if let exerciseID, let i = firstUndoneIndex(exerciseID) {
            return SetRef(exerciseID: exerciseID, index: i)
        }
        for e in day(s.dayID).exercises {
            if let i = firstUndoneIndex(e.id) { return SetRef(exerciseID: e.id, index: i) }
        }
        return nil
    }

    var progress: Double {
        guard let s = state.active else { return 0 }
        let d = day(s.dayID)
        let total = d.totalSets
        guard total > 0 else { return 0 }
        let done = d.exercises.reduce(0) { $0 + doneCount($1.id) }
        return Double(done) / Double(total)
    }

    var doneSetsCount: Int {
        guard let s = state.active else { return 0 }
        return day(s.dayID).exercises.reduce(0) { $0 + doneCount($1.id) }
    }

    var elapsed: TimeInterval {
        guard let start = state.active?.startedAt else { return 0 }
        return max(0, (active?.pausedAt ?? now()).timeIntervalSince(start) - (active?.pauseTotal ?? 0))
    }

    // MARK: - History helpers

    var history: [WorkoutRecord] { state.history }

    func record(_ id: UUID) -> WorkoutRecord? { state.history.first { $0.id == id } }

    func lastRecord(dayID: String) -> WorkoutRecord? { state.history.last { $0.dayID == dayID } }

    func lastDate(dayID: String) -> Date? { lastRecord(dayID: dayID)?.date }

    /// Статистика упражнения по истории: сколько раз делали, лучший вес, последние результаты.
    struct ExerciseStats {
        var sessions: Int = 0
        var bestWeight: Double?
        var bestReps: Int?
        var lastDate: Date?
        var lastSets: [SetLog] = []
        var tonnage: Double = 0
    }

    func stats(for exerciseID: String) -> ExerciseStats {
        var st = ExerciseStats()
        for rec in state.history {
            let done = (rec.logs[exerciseID] ?? []).filter(\.done)
            guard !done.isEmpty else { continue }
            st.sessions += 1
            st.lastDate = rec.date
            st.lastSets = done
            st.tonnage += done.reduce(0) { $0 + $1.volume }
            for l in done {
                if let w = l.weightValue, w > (st.bestWeight ?? -1) {
                    st.bestWeight = w
                    st.bestReps = l.repsValue
                }
            }
        }
        return st
    }

    /// Дни программы, в которых есть упражнение.
    func days(containing exerciseID: String) -> [TrainingDay] {
        program.days.filter { d in d.exercises.contains { $0.id == exerciseID } }
    }

    func title(of record: WorkoutRecord) -> String {
        hasDay(record.dayID) ? day(record.dayID).title : (record.dayTitle ?? "Тренировка")
    }

    func letter(of record: WorkoutRecord) -> String {
        hasDay(record.dayID) ? day(record.dayID).letter : (record.dayLetter ?? "•")
    }

    /// Упражнения записи истории: в порядке дня программы, затем остальные.
    func exercises(of record: WorkoutRecord) -> [Exercise] {
        let done = Set(record.logs.filter { $0.value.contains(where: \.done) }.keys)
        var result: [Exercise] = []
        if hasDay(record.dayID) {
            result = day(record.dayID).exercises.filter { done.contains($0.id) }
        }
        let rest = done.subtracting(result.map(\.id)).sorted()
        result += rest.compactMap { exercise($0) }
        return result
    }

    /// Подход прошлой тренировки (того же дня) с тем же номером.
    func lastLog(_ exerciseID: String, _ index: Int) -> SetLog? {
        guard let rec = state.history.last(where: { ($0.logs[exerciseID]?.contains { $0.done }) ?? false }),
              let arr = rec.logs[exerciseID] else { return nil }
        if index < arr.count, arr[index].done { return arr[index] }
        return arr.last { $0.done }
    }

    func lastTimeHint(_ exerciseID: String) -> String? {
        guard let rec = state.history.last(where: { ($0.logs[exerciseID]?.contains { $0.done }) ?? false }),
              let arr = rec.logs[exerciseID]?.filter(\.done), !arr.isEmpty else { return nil }
        if let kind = CardioKind(rawValue: exerciseID) {
            return arr.map { row in
                let seconds = Int(row.duration ?? 0)
                let time = String(format: "%d:%02d", seconds / 60, seconds % 60)
                let metrics = row.cardio?.description(for: kind) ?? ""
                return metrics.isEmpty ? time : time + " · " + metrics
            }.joined(separator: " / ")
        }
        let weights = Set(arr.map(\.weight))
        if weights.count == 1, let w = arr.first?.weight, !w.isEmpty {
            return "\(w) кг × " + arr.map { $0.reps.isEmpty ? "—" : $0.reps }.joined(separator: " · ")
        }
        return arr.map { "\($0.weight.isEmpty ? "—" : $0.weight)×\($0.reps.isEmpty ? "—" : $0.reps)" }.joined(separator: " · ")
    }

    var suggestedDayID: String {
        if let a = state.active { return a.dayID }
        let days = program.days
        guard let last = state.history.last, let idx = days.firstIndex(where: { $0.id == last.dayID }) else {
            return days[0].id
        }
        return days[(idx + 1) % days.count].id
    }

    private var weekRecords: [WorkoutRecord] {
        var cal = Calendar(identifier: .iso8601)
        cal.locale = Locale(identifier: "ru_RU")
        guard let week = cal.dateInterval(of: .weekOfYear, for: now()) else { return [] }
        return state.history.filter { week.contains($0.date) }
    }

    var weekCount: Int { weekRecords.count }
    var weekDuration: TimeInterval { weekRecords.reduce(0) { $0 + $1.duration } }
    var weekTonnage: Double { weekRecords.reduce(0) { $0 + $1.tonnage } }

    func deleteRecord(_ id: UUID) {
        mutate { $0.history.removeAll { $0.id == id } }
    }

    func clearHistory() {
        mutate { $0.history = [] }
    }

    // MARK: - Workout flow

    func begin(dayID: String) {
        if let a = state.active, a.dayID == dayID {
            if a.startedAt == nil, a.current != nil { effects.requestPermissions() }
            syncActivity()
            return
        }
        let d = day(dayID)
        previousSession = nil; summary = nil
        var s = Session(dayID: dayID)
        s.revision = UUID()
        for e in d.exercises { s.logs[e.id] = Array(repeating: SetLog(), count: e.sets) }
        if let first = d.exercises.first { s.current = SetRef(exerciseID: first.id, index: 0) }
        restEndedAt = nil
        mutate { $0.active = s }
        // The first set may start from the lock screen; ask while the app is visible.
        if s.current != nil { effects.requestPermissions() }
        syncActivity()
    }

    var canStartSet: Bool {
        guard state.active != nil else { return false }
        return !isWorking && !isPaused
    }

    func startSet(_ ref: SetRef? = nil) {
        guard !isPaused else { return }
        tick()
        guard var s = state.active, let target = ref ?? s.current ?? nextUndone(preferring: nil),
              let dayEx = day(s.dayID).exercises.first(where: { $0.id == target.exerciseID }),
              (0..<dayEx.sets).contains(target.index), !log(target.exerciseID, target.index).done else { return }
        if case .working = s.phase { return }
        saveUndo(); s.lastRestEnd = nil; s.confirming = nil; s.revision = UUID()
        if case .resting(let since, _) = s.phase {
            s.restTotal += max(0, now().timeIntervalSince(since))
            effects.cancelRestEnd()
        }
        if s.startedAt == nil {
            s.startedAt = now()
        }
        s.current = target
        s.phase = .working(since: now())
        restEndedAt = nil
        mutate { $0.active = s }
        if !dayEx.isCardio { prefillWeight(target) }
        effects.feedback(.start)
        syncActivity(); controlsChanged?()
    }

    private func prefillWeight(_ ref: SetRef) {
        guard log(ref.exerciseID, ref.index).weight.isEmpty else { return }
        var value: String?
        if ref.index > 0 {
            value = (0..<ref.index).reversed().map { log(ref.exerciseID, $0).weight }.first { !$0.isEmpty }
        }
        if value == nil, let last = lastLog(ref.exerciseID, ref.index), !last.weight.isEmpty {
            value = last.weight
        }
        if let value { updateLog(ref.exerciseID, ref.index) { $0.weight = value } }
    }

    func stopSet(auto: Bool? = nil) {
        guard !isPaused else { return }
        guard var s = state.active, case .working(let since) = s.phase, let cur = s.current else { return }
        saveUndo(); s.revision = UUID(); s.confirming = nil
        var arr = s.logs[cur.exerciseID] ?? []
        while arr.count <= cur.index { arr.append(SetLog()) }
        arr[cur.index].duration = max(0, now().timeIntervalSince(since))
        arr[cur.index].done = true
        if CardioKind(rawValue: cur.exerciseID) != nil {
            arr[cur.index].weight = ""; arr[cur.index].reps = ""; arr[cur.index].repsSuggested = nil
        } else if arr[cur.index].reps.isEmpty {
            arr[cur.index].repsSuggested = true
            // Подставляем ожидаемые повторы — их легко поправить в строке подхода.
            if let last = lastLog(cur.exerciseID, cur.index), !last.reps.isEmpty {
                arr[cur.index].reps = last.reps
            } else if let ex = exercise(cur.exerciseID) {
                arr[cur.index].reps = ex.repsUpper
            }
        }
        s.logs[cur.exerciseID] = arr
        let restTarget = exercise(cur.exerciseID)?.rest ?? 90
        s.phase = .stopped(restTarget: restTarget)
        mutate { $0.active = s }
        let next = nextUndone(preferring: cur.exerciseID)
        mutate { $0.active?.current = next }
        effects.feedback(.stop)
        let items = currentItems
        let block = items.first { $0.exerciseID == cur.exerciseID }?.block
        let withinRound = block != nil && next?.index == cur.index && items.first { $0.exerciseID == next?.exerciseID }?.block == block
        if next != nil, auto ?? (!withinRound && UserDefaults.standard.bool(forKey: "autoRest")) {
            startRest(remember: false)
        } else {
            syncActivity(); controlsChanged?()
        }
    }

    func startRest(remember: Bool = true) {
        guard !isPaused else { return }
        guard var s = state.active, case .stopped(let target) = s.phase, s.current != nil else { return }
        if remember { saveUndo() }
        s.revision = UUID(); s.lastRestEnd = nil
        let start = now()
        let end = start.addingTimeInterval(TimeInterval(target))
        s.phase = .resting(since: start, until: end)
        mutate { $0.active = s }
        lastTickSecond = nil
        effects.scheduleRestEnd(at: end, title: "Отдых окончен", body: nextSetText)
        effects.feedback(.restStart)
        syncActivity(); controlsChanged?()
    }

    func adjustRest(_ delta: TimeInterval) {
        guard var s = state.active, case .resting(let since, let until) = s.phase else { return }
        guard !isPaused else { return }
        saveUndo(); s.revision = UUID()
        let newEnd = max(now().addingTimeInterval(1), until.addingTimeInterval(delta))
        s.phase = .resting(since: since, until: newEnd)
        mutate { $0.active = s }
        lastTickSecond = nil
        effects.scheduleRestEnd(at: newEnd, title: "Отдых окончен", body: nextSetText)
        syncActivity(); controlsChanged?()
    }

    func skipRest() {
        guard !isPaused else { return }
        tick()
        guard var s = state.active, case .resting(let since, _) = s.phase else { return }
        saveUndo(); s.revision = UUID(); s.lastRestEnd = nil
        s.restTotal += max(0, now().timeIntervalSince(since))
        s.phase = .ready
        mutate { $0.active = s }
        effects.cancelRestEnd()
        restEndedAt = nil
        syncActivity(); controlsChanged?()
    }

    /// Вызывается 4 раза в секунду: сигналы 3-2-1 и окончание отдыха.
    func tick() {
        guard !isPaused else { return }
        guard let s = state.active, case .resting(let since, let until) = s.phase else { return }
        let left = until.timeIntervalSince(now())
        if left <= 0 {
            mutate { st in
                st.active?.restTotal += max(0, until.timeIntervalSince(since))
                st.active?.phase = .ready
                st.active?.lastRestEnd = until
            }
            restEndedAt = now()
            lastTickSecond = nil
            // Если приложение вернулось из фона сильно позже — сигнал уже дало уведомление.
            if left > -2 { effects.feedback(.restEnd) }
            syncActivity()
            return
        }
        let sec = Int(left.rounded(.up))
        if sec >= 1, sec <= 3, sec != lastTickSecond {
            lastTickSecond = sec
            effects.feedback(.tick)
        }
    }

    var nextSetText: String {
        guard let ref = currentRef, let ex = exercise(ref.exerciseID) else { return "Все подходы выполнены" }
        if ex.isCardio { return ex.name + " · " + ex.prescription }
        var text = "Подход \(ref.index + 1) из \(ex.sets): \(ex.name.lowercasedFirst)"
        let w = log(ref.exerciseID, ref.index).weight
        let fallback = lastLog(ref.exerciseID, ref.index)
        if !w.isEmpty { text += ", \(w) кг" } else if let fw = fallback?.weight, !fw.isEmpty { text += ", \(fw) кг" }
        return text
    }

    @discardableResult
    func finish() -> WorkoutRecord? {
        tick()
        guard var s = state.active else { return nil }
        if case .resting(let since, _) = s.phase {
            s.restTotal += max(0, (s.pausedAt ?? now()).timeIntervalSince(since))
            effects.cancelRestEnd()
        }
        if case .working = s.phase { return nil }
        let start = s.startedAt ?? now()
        let d = day(s.dayID)
        var prs: [PersonalRecord] = []
        for e in d.exercises {
            let mine = (s.logs[e.id] ?? []).filter(\.done).compactMap { l -> (Double, Int)? in
                guard let w = l.weightValue, w > 0 else { return nil }
                return (w, l.repsValue ?? 0)
            }
            guard let best = mine.max(by: { $0.0 < $1.0 }) else { continue }
            let previous = state.history
                .flatMap { ($0.logs[e.id] ?? []).filter(\.done).compactMap(\.weightValue) }
                .max()
            if let previous, best.0 > previous {
                prs.append(PersonalRecord(exerciseID: e.id, name: e.name, weight: best.0, reps: best.1, previous: previous))
            }
        }
        var record = WorkoutRecord(dayID: s.dayID, date: start, duration: elapsed,
                                   restTotal: s.restTotal, plannedSets: d.totalSets, logs: s.logs, prs: prs,
                                   dayTitle: d.title, dayLetter: d.letter)
        record.actualEnd = now()
        let hasAny = record.doneSets > 0
        mutate { st in
            if hasAny { st.history.append(record) }
            st.active = nil
        }
        restEndedAt = nil
        summary = hasAny ? record : nil
        previousSession = nil; controlsChanged?()
        effects.activity(nil)
        if hasAny { scheduleHealthRefresh(record.id) }
        return hasAny ? record : nil
    }

    private func scheduleHealthRefresh(_ id: UUID) {
        if healthKitActive {
            Task { [weak self] in
                // Часы досылают тренировку в «Здоровье» с задержкой: пробуем сразу и ещё дважды.
                for delay in [0, 20, 60] as [UInt64] {
                    if delay > 0 { try? await Task.sleep(nanoseconds: delay * 1_000_000_000) }
                    guard let self else { return }
                    await self.refreshHealth(id)
                    if self.record(id)?.health?.fromWatchWorkout == true { return }
                }
            }
        }
    }

    // MARK: - Apple Watch / «Здоровье»

    var healthEnabled: Bool { UserDefaults.standard.bool(forKey: "healthOn") && health != nil }

    var healthAvailable: Bool { health?.isAvailable ?? false }

    /// Без права на HealthKit (бесплатный Apple ID) пульс берётся через приложение «Команды».
    var healthViaShortcut: Bool { !(health?.isEntitled ?? false) }

    /// Автоматический поиск в «Здоровье» работает только при прямом доступе.
    var healthKitActive: Bool { healthEnabled && !healthViaShortcut }

    /// Текст ошибки для пользователя (показывается алертом).
    var healthError: String?
    /// Результат проверки команды из настроек.
    var shortcutTestResult: String?

    nonisolated static let shortcutName = "Подход пульс"
    /// Через сколько часов после тренировки ещё имеет смысл забирать замеры командой.
    nonisolated static let shortcutWindowHours: Double = 6

    /// Запрашивает доступ к пульсу, калориям и тренировкам. Возвращает true, если включено.
    @discardableResult
    func enableHealth() async -> Bool {
        guard let health, health.isAvailable else { return false }
        if healthViaShortcut {
            UserDefaults.standard.set(true, forKey: "healthOn")
            return true
        }
        if let error = await health.requestAuthorization() {
            UserDefaults.standard.set(false, forKey: "healthOn")
            healthError = "iOS не дала доступ к «Здоровью»: \(error)"
            return false
        }
        UserDefaults.standard.set(true, forKey: "healthOn")
        await refreshPendingHealth()
        return true
    }

    func disableHealth() {
        UserDefaults.standard.set(false, forKey: "healthOn")
    }

    /// Ищет пульс и калории за время тренировки и сохраняет их в запись истории.
    func refreshHealth(_ id: UUID) async {
        guard healthKitActive, let health, let rec = record(id) else { return }
        healthLoading = true
        let stats = await health.stats(start: rec.date, end: rec.end)
        healthLoading = false
        mutate { st in
            guard let i = st.history.firstIndex(where: { $0.id == id }) else { return }
            if let stats, !stats.isEmpty,
               st.history[i].health?.fromWatchWorkout != true || stats.fromWatchWorkout {
                st.history[i].health = stats
            }
            st.history[i].healthCheckedAt = now()
        }
        if summary?.id == id { summary = record(id) }
    }

    /// Дозагружает данные часов для тренировок последних трёх дней, где их ещё нет.
    func refreshPendingHealth() async {
        guard healthKitActive else { return }
        let cutoff = now().addingTimeInterval(-3 * 86_400)
        let ids = state.history.filter { $0.date > cutoff && $0.health?.fromWatchWorkout != true }.map(\.id)
        for id in ids { await refreshHealth(id) }
    }

    // MARK: Пульс через «Команды»

    /// Можно ли ещё забрать замеры командой (окно «последние N минут» считается от начала тренировки).
    func canUseShortcut(for record: WorkoutRecord) -> Bool {
        now().timeIntervalSince(record.end) < Self.shortcutWindowHours * 3_600
    }

    /// Ссылка, которая запускает команду и возвращает её вывод в приложение.
    /// Вход команды — сколько минут назад началась тренировка.
    func shortcutURL(for record: WorkoutRecord?) -> URL? {
        let minutes = record.map { Int((now().timeIntervalSince($0.date) / 60).rounded(.up)) + 1 } ?? 60
        let id = record?.id.uuidString ?? "test"
        func callback(_ path: String) -> String { "podkhod://\(path)?id=\(id)" }
        let items: [(String, String)] = [
            ("name", Self.shortcutName), ("input", "text"), ("text", String(max(1, minutes))),
            ("x-success", callback("health")), ("x-error", callback("health-error")), ("x-cancel", callback("health-cancel")),
        ]
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let query = items.map { k, v in "\(k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v)" }
            .joined(separator: "&")
        return URL(string: "shortcuts://x-callback-url/run-shortcut?" + query)
    }

    /// Разбирает вывод команды: «pulse=112,4 max=151 kcal=318».
    nonisolated static func parseShortcutResult(_ text: String) -> HealthStats? {
        func value(_ keys: [String]) -> Double? {
            for key in keys {
                let pattern = "\(key)\\s*[=:]\\s*([0-9][0-9\\s\u{00A0}\u{202F}]*(?:[.,][0-9]+)?)"
                guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                      let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                      let r = Range(m.range(at: 1), in: text) else { continue }
                let cleaned = text[r].filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
                if let v = Double(cleaned), v > 0 { return v }
            }
            return nil
        }
        let stats = HealthStats(avgHeartRate: value(["pulse", "пульс"]), maxHeartRate: value(["max", "макс"]),
                                minHeartRate: nil, activeCalories: value(["kcal", "ккал"]),
                                watchDuration: nil, watchActivity: nil, fromWatchWorkout: false, source: "shortcut")
        return stats.isEmpty ? nil : stats
    }

    /// Обрабатывает возврат из «Команд»: podkhod://health?id=…&result=…
    @discardableResult
    func handleURL(_ url: URL) -> Bool {
        guard url.scheme == "podkhod" else { return false }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func q(_ name: String) -> String? { items.first { $0.name == name }?.value }
        let id = q("id") ?? ""
        switch url.host {
        case "health":
            let result = q("result") ?? ""
            guard let stats = Self.parseShortcutResult(result) else {
                let shown = result.isEmpty ? "пусто" : "«\(result.prefix(120))»"
                healthError = "Команда «\(Self.shortcutName)» не вернула пульс и калории (ответ: \(shown)). Проверь, что часы синхронизировались, и шаги настройки команды."
                return true
            }
            if id == "test" {
                shortcutTestResult = "Команда работает. За последний час: " + Self.describe(stats)
            } else if let uuid = UUID(uuidString: id) {
                setHealth(uuid, stats)
            }
        case "health-error":
            healthError = "Команда «\(Self.shortcutName)» не выполнилась: \(q("errorMessage") ?? "неизвестная ошибка"). Если команды нет — создай её по инструкции в настройках."
        default:
            break
        }
        return true
    }

    /// Пульс и калории, введённые вручную с итогов тренировки на часах.
    func setManualHealth(_ id: UUID, avg: Double?, max: Double?, kcal: Double?, minutes: Double?) {
        let stats = HealthStats(avgHeartRate: avg, maxHeartRate: max, minHeartRate: nil, activeCalories: kcal,
                                watchDuration: minutes.map { $0 * 60 }, watchActivity: nil,
                                fromWatchWorkout: false, source: "manual")
        if stats.isEmpty {
            mutate { st in
                if let i = st.history.firstIndex(where: { $0.id == id }) { st.history[i].health = nil }
            }
            if summary?.id == id { summary = record(id) }
        } else {
            setHealth(id, stats)
        }
    }

    private func setHealth(_ id: UUID, _ stats: HealthStats) {
        mutate { st in
            guard let i = st.history.firstIndex(where: { $0.id == id }) else { return }
            st.history[i].health = stats
            st.history[i].healthCheckedAt = now()
        }
        if summary?.id == id { summary = record(id) }
    }

    nonisolated static func describe(_ h: HealthStats) -> String {
        var parts: [String] = []
        if let v = h.avgHeartRate { parts.append("средний пульс \(Int(v.rounded()))") }
        if let v = h.maxHeartRate { parts.append("максимальный \(Int(v.rounded()))") }
        if let v = h.activeCalories { parts.append("\(Int(v.rounded())) ккал") }
        return parts.joined(separator: ", ")
    }

    func discardActive() {
        effects.cancelRestEnd()
        effects.activity(nil)
        restEndedAt = nil
        mutate { $0.active = nil }
        previousSession = nil; controlsChanged?()
    }

    // MARK: - Live Activity

    func resyncActivity() { syncActivity() }

    private func syncActivity() {
        guard let s = state.active, s.current != nil || s.startedAt != nil else { effects.activity(nil); return }
        let d = day(s.dayID)
        var name = "Тренировка"
        var detail = "Все подходы выполнены"
        if let ref = s.current, let ex = exercise(ref.exerciseID) {
            name = ex.name
            detail = ex.isCardio ? ex.prescription : "Подход \(ref.index + 1) из \(ex.sets)"
        }
        var snap = ActivitySnapshot(dayTitle: d.title, phase: "ready", exercise: name, detail: detail,
                                    start: now(), end: nil, progress: progress)
        switch s.phase {
        case .working(let since):
            snap.phase = "work"
            snap.start = since
        case .resting(let since, let until):
            snap.phase = "rest"
            snap.start = since
            snap.end = until
            snap.detail = "Далее: " + detail.lowercasedFirst
        case .stopped:
            snap.detail = "Записано · далее " + detail.lowercasedFirst
        case .ready:
            break
        }
        if isPaused { snap.phase = "paused"; snap.end = nil; snap.detail = "Тренировка на паузе" }
        snap.screen = controlScreen.rawValue
        snap.revision = s.revision
        snap.actions = availableCardButtons.map(\.rawValue)
        snap.cardio = currentExercise?.isCardio == true
        if controlScreen == .complete { snap.detail = "Выполнено этапов: \(doneSetsCount)" }
        if controlScreen == .confirm { snap.detail = "Сохранить выполненные этапы: \(doneSetsCount)?" }
        effects.activity(snap)
    }
}

extension String {
    var lowercasedFirst: String {
        guard let f = first else { return self }
        return f.lowercased() + dropFirst()
    }

    var nonEmpty: String? { isEmpty ? nil : self }
}