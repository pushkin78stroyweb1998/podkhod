import SwiftUI
import UIKit

struct WorkoutView: View {
    let dayID: String
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage("keepAwake") private var keepAwake = true
    @State private var techExercise: Exercise?
    @State private var expanded: Set<String> = []
    @State private var confirmFinish = false
    @State private var confirmDiscard = false

    var body: some View {
        let day = store.day(dayID)
        ZStack {
            theme.bg.ignoresSafeArea()
            if let rec = store.summary {
                SummaryView(record: rec) {
                    store.summary = nil
                    dismiss()
                }
            } else {
                VStack(spacing: 0) {
                    topBar(day)
                    ProgressBar(value: store.progress)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                    if store.isPaused {
                        Spacer()
                        Image(systemName: "pause.circle.fill").font(.system(size: 66)).foregroundStyle(theme.acc)
                        Text("Тренировка на паузе").font(.title2.bold()).padding(.top)
                        Text(Fmt.long(store.elapsed)).font(.largeTitle.monospacedDigit()).padding(6)
                        Text(store.nextSetText).font(.subheadline).multilineTextAlignment(.center).foregroundStyle(theme.mut).padding()
                        Spacer()
                    } else if store.isResting {
                        RestPanel(onTech: { techExercise = $0 })
                            .transition(.opacity)
                    } else {
                        exerciseList(day)
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: store.isResting)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if store.isPaused {
                        Button { store.resumeWorkout() } label: { Label("Продолжить", systemImage: "play.fill") }
                            .buttonStyle(BigButtonStyle(bg: theme.acc, fg: theme.onAcc, height: 60, font: .headline)).padding()
                    } else {
                        ControlDock(onFinish: { confirmFinish = true })
                    }
                }
            }
        }
        .foregroundStyle(theme.fg)
        .onAppear {
            if store.summary == nil { store.begin(dayID: dayID) }
            UIApplication.shared.isIdleTimerDisabled = keepAwake
            if DemoSeed.screen == "tech" { techExercise = store.exercise("a1w") }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: store.active == nil) { _, ended in
            if ended && store.summary == nil { dismiss() }
        }
        .sheet(item: $techExercise) { ex in
            TechniqueSheet(exercise: ex)
                .environment(\.theme, theme)
                .preferredColorScheme(theme.isDark ? .dark : .light)
        }
        .alert("Завершить тренировку?", isPresented: $confirmFinish) {
            Button("Завершить") { store.finishFromControls() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Выполнено этапов: \(store.doneSetsCount) из \(day.totalSets). Сохранятся только завершённые подходы и интервалы.")
        }
        .alert("Сбросить тренировку?", isPresented: $confirmDiscard) {
            Button("Сбросить", role: .destructive) {
                store.discardActive()
                dismiss()
            }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Все результаты этой тренировки будут удалены.")
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Готово") { hideKeyboard() }
            }
        }
    }

    private func topBar(_ day: TrainingDay) -> some View {
        ZStack {
            Text(store.isPaused ? "Пауза" : store.isResting ? "Отдых" : day.title)
                .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 108)
                .font(.system(size: 17, weight: .bold))
            HStack {
                Button {
                    dismiss()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                        Text("Назад")
                    }
                }
                .foregroundStyle(theme.acc)
                Spacer()
                Menu {
                    if store.active?.startedAt != nil {
                        Button { if store.isPaused { store.resumeWorkout() } else { store.pauseWorkout() } } label: {
                            Label(store.isPaused ? "Продолжить" : "Пауза тренировки", systemImage: store.isPaused ? "play.fill" : "pause.fill")
                        }
                    }
                    if store.previousSession != nil {
                        Button { store.undoLast() } label: { Label("Отменить последнее действие", systemImage: "arrow.uturn.backward") }
                    }
                    if UserDefaults.standard.bool(forKey: "wristControls"), store.active?.startedAt != nil {
                        Button { store.resendControls() } label: { Label("Повторить уведомление", systemImage: "bell") }
                    }
                    Button {
                        confirmFinish = true
                    } label: { Label("Завершить тренировку", systemImage: "checkmark.circle") }
                    Button(role: .destructive) {
                        confirmDiscard = true
                    } label: { Label("Сбросить тренировку", systemImage: "trash") }
                } label: {
                    HStack(spacing: 6) {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            Text(Fmt.long(store.elapsed)).monospacedDigit()
                        }
                        Image(systemName: "ellipsis.circle")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(theme.mut)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    private func collapseAction(for ex: Exercise) -> (() -> Void)? {
        if store.currentExerciseID == ex.id { return nil }
        return {
            withAnimation(.spring(response: 0.35, dampingFraction: 1)) { _ = expanded.remove(ex.id) }
        }
    }

    private func exerciseList(_ day: TrainingDay) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(day.exercises) { ex in
                        Group {
                            if store.currentExerciseID == ex.id || expanded.contains(ex.id) {
                                ExerciseCard(
                                    exercise: ex,
                                    isCurrent: store.currentExerciseID == ex.id,
                                    onTech: { techExercise = ex },
                                    onCollapse: collapseAction(for: ex)
                                )
                            } else {
                                ExerciseRow(exercise: ex)
                                    .onTapGesture {
                                        withAnimation(.spring(response: 0.35, dampingFraction: 1)) { _ = expanded.insert(ex.id) }
                                    }
                            }
                        }
                        .id(ex.id)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.currentExerciseID) { _, newID in
                guard let newID else { return }
                withAnimation(.spring(response: 0.4, dampingFraction: 1)) { proxy.scrollTo(newID, anchor: .top) }
            }
            .onAppear {
                if let c = store.currentExerciseID {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { proxy.scrollTo(c, anchor: .top) }
                }
            }
        }
    }
}

// MARK: - Exercise card

struct ExerciseCard: View {
    let exercise: Exercise
    let isCurrent: Bool
    var onTech: () -> Void
    var onCollapse: (() -> Void)?
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                NumBadge(text: exercise.badge, active: isCurrent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(exercise.isCardio ? "Кардио" : exercise.shortEquipment) · \(exercise.prescription)")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.mut)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button(action: onTech) {
                    Image(systemName: "info.circle").font(.system(size: 22))
                }
                .foregroundStyle(theme.mut)
                if let onCollapse {
                    Button(action: onCollapse) {
                        Image(systemName: "chevron.up").font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(theme.mut)
                }
            }

            SessionTools(exercise: exercise)
            ExerciseArt(image: exercise.image, height: exercise.isCardio ? 154 : 104)

            VStack(spacing: 2) {
                ForEach(0..<exercise.sets, id: \.self) { i in
                    if let kind = exercise.cardio {
                        CardioRow(kind: kind, index: i)
                    } else {
                        SetRow(exercise: exercise, index: i)
                    }
                }
            }

            if let hint = store.lastTimeHint(exercise.id) {
                Text("Прошлый раз: " + hint)
                    .font(.system(size: 12))
                    .foregroundStyle(theme.mut)
                    .padding(.horizontal, 4)
            }

            if !exercise.isCardio {
                HStack(spacing: 8) {
                    Text("Отдых между подходами")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.mut)
                    Spacer()
                    stepButton("minus") { store.adjustRestTarget(exercise.id, -15) }
                    Text(Fmt.clock(Double(exercise.rest)))
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .frame(minWidth: 44)
                    stepButton("plus") { store.adjustRestTarget(exercise.id, 15) }
                }
                .padding(.horizontal, 4)
            }

            if !isCurrent, store.canStartSet, let i = store.firstUndoneIndex(exercise.id) {
                Button {
                    store.startSet(SetRef(exerciseID: exercise.id, index: i))
                } label: {
                    Label(exercise.isCardio ? "Начать кардио" : "Начать это упражнение · подход \(i + 1)", systemImage: "play.fill")
                }
                .buttonStyle(BigButtonStyle(bg: theme.s2, fg: theme.fg, height: 46, font: .system(size: 15, weight: .semibold)))
            }
        }
        .padding(12)
        .card(border: isCurrent ? theme.acc : nil, lineWidth: isCurrent ? 2 : 1)
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .frame(width: 36, height: 36)
                .background(theme.s2, in: Circle())
                .foregroundStyle(theme.fg)
        }
        .buttonStyle(.plain)
    }
}

struct SetRow: View {
    @AppStorage("styleID") private var styleID = "volt"
    private var layout: WorkoutStyle { WorkoutStyle(rawValue: styleID) ?? .volt }

    let exercise: Exercise
    let index: Int
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let log = store.log(exercise.id, index)
        let isCur = store.isCurrent(exercise.id, index)
        let last = store.lastLog(exercise.id, index)
        if layout == .journal {
            let records = store.history.last { $0.logs[exercise.id]?.contains(where: \.done) == true }
            let old = WorkoutStyle.previous(records?.logs[exercise.id] ?? [], index)
            let prior = old.map { ($0.weight.isEmpty ? "" : $0.weight + " кг × ") + ($0.reps.nonEmpty ?? "—") + " повт." } ?? "—"
            Text("№ \(index + 1) · Прошлый раз: " + prior)
                .font(.caption).foregroundStyle(theme.mut).padding(.top, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if layout == .focus && isCur && !log.done {
            Text("Подход \(index + 1) из \(exercise.sets)").font(.caption.bold()).foregroundStyle(theme.mut)
            HStack(spacing: 8) {
                largeField("Вес, кг", binding(\.weight), hint: last?.weight.nonEmpty ?? "—", delta: 2.5)
                largeField("Повторы", binding(\.reps), hint: last?.reps.nonEmpty ?? exercise.repsUpper, delta: 1)
            }.padding(.vertical, 6)
        } else {
        HStack(spacing: 6) {
            marker(done: log.done, current: isCur)
            field(binding(\.weight), placeholder: last?.weight.nonEmpty ?? "—", unit: "кг", keyboard: .decimalPad)
            field(binding(\.reps), placeholder: last?.reps.nonEmpty ?? exercise.repsUpper, unit: "повт.", keyboard: .numberPad)
            Text(log.duration.map { Fmt.clock($0) } ?? "")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(theme.mut)
                .frame(width: 38, alignment: .trailing)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(isCur ? theme.acc.opacity(0.12) : Color.clear,
                    in: Capsule())
        }
    }

    private func largeField(_ label: String, _ text: Binding<String>, hint: String, delta: Double) -> some View {
        VStack(spacing: 6) {
            Text(label).font(.subheadline).foregroundStyle(theme.mut)
            TextField(hint, text: text).font(.system(size: 33, weight: .bold)).multilineTextAlignment(.center)
                .keyboardType(delta == 1 ? .numberPad : .decimalPad).accessibilityLabel(label)
            HStack(spacing: 6) {
                ForEach([-1, 1], id: \.self) { sign in
                    Button {
                        text.wrappedValue = WorkoutStyle.step(text.wrappedValue.isEmpty ? hint : text.wrappedValue, delta: Double(sign) * delta)
                    } label: {
                        Image(systemName: sign < 0 ? "minus" : "plus").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(theme.acc).background(theme.s1, in: Capsule())
                    }.buttonStyle(.plain).accessibilityLabel((sign < 0 ? "Уменьшить: " : "Увеличить: ") + label)
                }
            }
        }.padding(9).background(theme.s2, in: RoundedRectangle(cornerRadius: 23))
    }

    @ViewBuilder
    private func marker(done: Bool, current: Bool) -> some View {
        ZStack {
            if done {
                Circle().fill(theme.acc)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(theme.onAcc)
            } else if current {
                Circle().strokeBorder(theme.acc, lineWidth: 2)
                if store.isWorking { Circle().fill(theme.acc).frame(width: 8, height: 8) }
            } else {
                Circle().fill(theme.s2)
                Text("\(index + 1)").font(.system(size: 12, weight: .bold)).foregroundStyle(theme.mut)
            }
        }
        .frame(width: 26, height: 26)
    }

    private func binding(_ kp: WritableKeyPath<SetLog, String>) -> Binding<String> {
        Binding(
            get: { store.log(exercise.id, index)[keyPath: kp] },
            set: { value in store.updateLog(exercise.id, index) { $0[keyPath: kp] = value; if kp == \SetLog.reps { $0.repsSuggested = false } } }
        )
    }

    private func field(_ text: Binding<String>, placeholder: String, unit: String, keyboard: UIKeyboardType) -> some View {
        HStack(spacing: 3) {
            TextField("", text: text, prompt: Text(placeholder).foregroundColor(theme.mut.opacity(0.6)))
                .keyboardType(keyboard)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(theme.fg)
                .frame(minWidth: 28)
            Text(unit).font(.system(size: 12)).foregroundStyle(theme.mut)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(theme.s2, in: Capsule())
    }
}

struct ExerciseRow: View {
    let exercise: Exercise
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        let done = store.doneCount(exercise.id)
        let complete = done >= exercise.sets
        HStack(spacing: 10) {
            NumBadge(text: exercise.badge, active: false)
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(complete ? theme.mut : theme.fg)
                    .lineLimit(1)
                Text(exercise.isCardio ? exercise.prescription : "\(exercise.sets) × \(exercise.reps) · отдых \(Fmt.clock(Double(exercise.rest)))")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.mut)
            }
            Spacer()
            if complete {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(theme.acc)
            } else if done > 0 {
                Text("\(done)/\(exercise.sets)").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.acc)
            }
            Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.mut)
        }
        .padding(12)
        .card()
        .contentShape(Rectangle())
    }
}