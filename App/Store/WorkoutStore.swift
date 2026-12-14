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
}

/// Побочные эффекты: уведомления, звук, вибрация, Live Activity.
@MainActor
protocol WorkoutEffects: AnyObject {
    func requestPermissions()
    func scheduleRestEnd(at date: Date, title: String, body: String)
    func cancelRestEnd()
    func feedback(_ kind: FeedbackKind)
    func activity(_ snapshot: ActivitySnapshot?)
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
    func requestAuthorization() async -> Bool
    func stats(start: Date, end: Date) async -> HealthStats?
}

@MainActor
@Observable
final class WorkoutStore {
    let library: ExerciseLibrary
    let defaultPlan: Plan
    private(set) var state: PersistedState
    /// Итог только что завершённой тренировки (показывается на экране «Готово!»).
    var summary: WorkoutRecord?
    /// Момент окончания последнего отдыха — для подсказки «Отдых окончен!».
    private(set) var restEndedAt: Date?
    /// Идёт поиск данных Apple Watch.
    private(set) var healthLoading = false

    @ObservationIgnored let effects: WorkoutEffects
    @ObservationIgnored var health: HealthProvider?
    @ObservationIgnored private let fileURL: URL?
    @ObservationIgnored var now: () -> Date
    @ObservationIgnored private var lastTickSecond: Int?

    init(library: ExerciseLibrary, plan: Plan, fileURL: URL?, effects: WorkoutEffects,
         health: HealthProvider? = nil, now: @escaping () -> Date = Date.init) {
        self.library = library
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
        }
        migrateLegacy()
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
        persist()
    }

    private func persist() {
        guard let fileURL else { return }
        do {
            let data = try JSONEncoder().encode(state)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // Ошибка записи не должна ломать тренировку; состояние остаётся в памяти.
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
        persist()
    }

    // MARK: - Program

    var plan: Plan { state.plan ?? defaultPlan }

    var program: Program { Program.build(plan, library: library) }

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
                for item in d.items {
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
    func setOverride(_ exerciseID: String, dayID: String? = nil, sets: Int? = nil, reps: String? = nil, rest: Int? = nil) {
        let target = dayID ?? (state.active.flatMap { contains(exerciseID, dayID: $0.dayID) ? $0.dayID : nil })
        editPlan { p in
            for di in p.days.indices where target == nil || p.days[di].id == target {
                for ii in p.days[di].items.indices where p.days[di].items[ii].exerciseID == exerciseID {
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
            change(&arr[index])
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
        guard let ex = exercise(exerciseID) else { return nil }
        return (0..<ex.sets).first { !log(exerciseID, $0).done }
    }

    /// Следующий невыполненный подход: сначала в текущем упражнении, затем по порядку.
    func nextUndone(preferring exerciseID: String?) -> SetRef? {
        guard let s = state.active else { return nil }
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
        return now().timeIntervalSince(start)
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
        if let a = state.active, a.dayID == dayID { return }
        let d = day(dayID)
        var s = Session(dayID: dayID)
        for e in d.exercises { s.logs[e.id] = Array(repeating: SetLog(), count: e.sets) }
        if let first = d.exercises.first { s.current = SetRef(exerciseID: first.id, index: 0) }
        restEndedAt = nil
        mutate { $0.active = s }
    }

    var canStartSet: Bool {
        guard state.active != nil else { return false }
        return !isWorking
    }

    func startSet(_ ref: SetRef? = nil) {
        guard var s = state.active else { return }
        if case .working = s.phase { return }
        if case .resting(let since, _) = s.phase {
            s.restTotal += max(0, now().timeIntervalSince(since))
            effects.cancelRestEnd()
        }
        guard let target = ref ?? s.current ?? nextUndone(preferring: nil) else { return }
        if s.startedAt == nil {
            s.startedAt = now()
            effects.requestPermissions()
        }
        s.current = target
        s.phase = .working(since: now())
        restEndedAt = nil
        mutate { $0.active = s }
        prefillWeight(target)
        effects.feedback(.start)
        syncActivity()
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

    func stopSet() {
        guard var s = state.active, case .working(let since) = s.phase, let cur = s.current else { return }
        var arr = s.logs[cur.exerciseID] ?? []
        while arr.count <= cur.index { arr.append(SetLog()) }
        arr[cur.index].duration = max(0, now().timeIntervalSince(since))
        arr[cur.index].done = true
        if arr[cur.index].reps.isEmpty {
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
        if next != nil, UserDefaults.standard.bool(forKey: "autoRest") {
            startRest()
        } else {
            syncActivity()
        }
    }

    func startRest() {
        guard var s = state.active, case .stopped(let target) = s.phase, s.current != nil else { return }
        let start = now()
        let end = start.addingTimeInterval(TimeInterval(target))
        s.phase = .resting(since: start, until: end)
        mutate { $0.active = s }
        lastTickSecond = nil
        effects.scheduleRestEnd(at: end, title: "Отдых окончен", body: nextSetText)
        effects.feedback(.restStart)
        syncActivity()
    }

    func adjustRest(_ delta: TimeInterval) {
        guard var s = state.active, case .resting(let since, let until) = s.phase else { return }
        let newEnd = max(now().addingTimeInterval(1), until.addingTimeInterval(delta))
        s.phase = .resting(since: since, until: newEnd)
        mutate { $0.active = s }
        lastTickSecond = nil
        effects.scheduleRestEnd(at: newEnd, title: "Отдых окончен", body: nextSetText)
        syncActivity()
    }

    func skipRest() {
        guard var s = state.active, case .resting(let since, _) = s.phase else { return }
        s.restTotal += max(0, now().timeIntervalSince(since))
        s.phase = .ready
        mutate { $0.active = s }
        effects.cancelRestEnd()
        restEndedAt = nil
        syncActivity()
    }

    /// Вызывается 4 раза в секунду: сигналы 3-2-1 и окончание отдыха.
    func tick() {
        guard let s = state.active, case .resting(let since, let until) = s.phase else { return }
        let left = until.timeIntervalSince(now())
        if left <= 0 {
            mutate { st in
                st.active?.restTotal += max(0, until.timeIntervalSince(since))
                st.active?.phase = .ready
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
        var text = "Подход \(ref.index + 1) из \(ex.sets): \(ex.name.lowercasedFirst)"
        let w = log(ref.exerciseID, ref.index).weight
        let fallback = lastLog(ref.exerciseID, ref.index)
        if !w.isEmpty { text += ", \(w) кг" } else if let fw = fallback?.weight, !fw.isEmpty { text += ", \(fw) кг" }
        return text
    }

    @discardableResult
    func finish() -> WorkoutRecord? {
        guard var s = state.active else { return nil }
        if case .resting(let since, _) = s.phase {
            s.restTotal += max(0, now().timeIntervalSince(since))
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
        let record = WorkoutRecord(dayID: s.dayID, date: start, duration: max(0, now().timeIntervalSince(start)),
                                   restTotal: s.restTotal, plannedSets: d.totalSets, logs: s.logs, prs: prs,
                                   dayTitle: d.title, dayLetter: d.letter)
        let hasAny = record.doneSets > 0
        mutate { st in
            if hasAny { st.history.append(record) }
            st.active = nil
        }
        restEndedAt = nil
        summary = hasAny ? record : nil
        effects.activity(nil)
        if hasAny, healthEnabled {
            let id = record.id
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
        return hasAny ? record : nil
    }

    // MARK: - Apple Watch / «Здоровье»

    var healthEnabled: Bool { UserDefaults.standard.bool(forKey: "healthOn") && health != nil }

    var healthAvailable: Bool { health?.isAvailable ?? false }

    /// Запрашивает доступ к пульсу, калориям и тренировкам. Возвращает true, если запрос прошёл.
    @discardableResult
    func enableHealth() async -> Bool {
        guard let health, health.isAvailable else { return false }
        let ok = await health.requestAuthorization()
        UserDefaults.standard.set(ok, forKey: "healthOn")
        if ok { await refreshPendingHealth() }
        return ok
    }

    func disableHealth() {
        UserDefaults.standard.set(false, forKey: "healthOn")
    }

    /// Ищет пульс и калории за время тренировки и сохраняет их в запись истории.
    func refreshHealth(_ id: UUID) async {
        guard healthEnabled, let health, let rec = record(id) else { return }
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
        guard healthEnabled else { return }
        let cutoff = now().addingTimeInterval(-3 * 86_400)
        let ids = state.history.filter { $0.date > cutoff && $0.health?.fromWatchWorkout != true }.map(\.id)
        for id in ids { await refreshHealth(id) }
    }

    func discardActive() {
        effects.cancelRestEnd()
        effects.activity(nil)
        restEndedAt = nil
        mutate { $0.active = nil }
    }

    // MARK: - Live Activity

    func resyncActivity() { syncActivity() }

    private func syncActivity() {
        guard let s = state.active else { effects.activity(nil); return }
        let d = day(s.dayID)
        var name = "Тренировка"
        var detail = "Все подходы выполнены"
        if let ref = s.current, let ex = exercise(ref.exerciseID) {
            name = ex.name
            detail = "Подход \(ref.index + 1) из \(ex.sets)"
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
            snap.detail = "Подход записан · далее " + detail.lowercasedFirst
        case .ready:
            break
        }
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
