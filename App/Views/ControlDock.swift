import SwiftUI

struct ControlDock: View {
    var onFinish: () -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    private var cardioGoal: String? {
        guard let ex = store.currentExercise, ex.isCardio else { return nil }
        return "Кардио · цель " + ex.prescription
    }

    private var big: Font { .system(size: 19, weight: .bold) }

    var body: some View {
        VStack(spacing: 12) {
            switch store.phase {
            case .working(let since):
                HStack(alignment: .center) {
                    status(top: cardioGoal ?? "Подход \(setNumber) из \(setCount) · работа", title: exerciseName)
                    Spacer(minLength: 8)
                    TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                        Text(Fmt.clock(ctx.date.timeIntervalSince(since)))
                            .font(.system(size: 46, weight: .heavy))
                            .tracking(-1.2)
                            .monospacedDigit()
                            .foregroundStyle(theme.acc)
                    }
                }
                .padding(.horizontal, 8)
                Button {
                    store.stopSet()
                } label: {
                    Label("Стоп", systemImage: "stop.fill")
                }
                .buttonStyle(BigButtonStyle(bg: theme.stop, fg: .white, height: 62, font: big))

            case .stopped(let target):
                if store.currentRef == nil {
                    HStack {
                        status(top: (store.active?.skipped ?? []).isEmpty ? "Всё выполнено" : "Остались пропущенные упражнения", title: "Проверь результаты и заверши")
                        Spacer()
                    }
                    Button(action: onFinish) {
                        Label("Завершить тренировку", systemImage: "checkmark")
                    }
                    .buttonStyle(BigButtonStyle(bg: theme.acc, fg: theme.onAcc, height: 62, font: big))
                } else {
                    HStack {
                        status(top: "Записано · далее", title: cardioGoal == nil ? "\(exerciseName) · подход \(setNumber)" : exerciseName)
                        Spacer()
                    }
                    Button {
                        store.startRest()
                    } label: {
                        Label("Старт отдыха \(Fmt.clock(Double(target)))", systemImage: "timer")
                    }
                    .buttonStyle(BigButtonStyle(bg: theme.rest, fg: theme.onRest, height: 62, font: big))
                    Button {
                        store.startSet()
                    } label: {
                        Text(cardioGoal == nil ? "Без отдыха — сразу следующий подход" : "Без отдыха — начать кардио")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(theme.mut)
                    }
                    .buttonStyle(.plain)
                }

            case .resting:
                HStack(spacing: 10) {
                    Button {
                        store.skipRest()
                    } label: {
                        Text("Пропустить").lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .buttonStyle(BigButtonStyle(bg: theme.s2, fg: theme.fg, height: 62))
                    .frame(maxWidth: 120)
                    Button {
                        store.startSet()
                    } label: {
                        Label(cardioGoal == nil ? "Старт подхода" : "Старт кардио", systemImage: "play.fill")
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                    .buttonStyle(BigButtonStyle(bg: theme.acc, fg: theme.onAcc, height: 62, font: big))
                }

            case .ready:
                HStack(alignment: .center) {
                    status(top: store.restJustEnded ? "Отдых окончен!" : cardioGoal ?? "Далее · подход \(setNumber) из \(setCount)",
                           title: exerciseName,
                           highlight: store.restJustEnded)
                    Spacer(minLength: 8)
                    Text("0:00")
                        .font(.system(size: 46, weight: .heavy))
                        .tracking(-1.2)
                        .monospacedDigit()
                        .foregroundStyle(theme.mut.opacity(0.45))
                }
                .padding(.horizontal, 8)
                Button {
                    store.startSet()
                } label: {
                    Label(cardioGoal == nil ? "Старт подхода" : "Старт кардио", systemImage: "play.fill")
                }
                .buttonStyle(BigButtonStyle(bg: theme.acc, fg: theme.onAcc, height: 62, font: big))
            }
        }
        .padding(12)
        .background(LinearGradient(colors: [theme.s2.opacity(0.55), theme.s1], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 35, style: .continuous))
        .card(radius: 35, border: store.restJustEnded ? theme.rest : theme.line)
        .shadow(color: Color.black.opacity(theme.isDark ? 0.32 : 0.10), radius: 12, y: -3)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .animation(.easeInOut(duration: 0.3), value: store.restJustEnded)
    }

    private var setNumber: Int { (store.currentRef?.index ?? 0) + 1 }
    private var setCount: Int { store.currentExercise?.sets ?? 0 }
    private var exerciseName: String { store.currentExercise?.name ?? "Тренировка" }

    private func status(top: String, title: String, highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(top)
                .font(.system(size: 13, weight: highlight ? .bold : .regular))
                .foregroundStyle(highlight ? theme.rest : theme.mut)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.fg)
                .lineLimit(2)
        }
    }
}

struct RestPanel: View {
    @AppStorage("styleID") private var styleID = "volt"
    private var layout: WorkoutStyle { WorkoutStyle(rawValue: styleID) ?? .volt }

    var onTech: (Exercise) -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if case .resting(let since, let until) = store.phase {
                    TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
                        let total = max(1, until.timeIntervalSince(since))
                        let left = max(0, until.timeIntervalSince(ctx.date))
                        ZStack {
                            StyleTimer(style: layout, fraction: left / total)
                            VStack(spacing: 2) {
                                Text("ОТДЫХ")
                                    .font(.system(size: 11, weight: .bold))
                                    .tracking(1)
                                    .foregroundStyle(theme.mut)
                                Text(Fmt.countdown(left))
                                    .font(.system(size: 66, weight: .heavy))
                                    .tracking(-2)
                                    .monospacedDigit()
                                    .foregroundStyle(theme.rest)
                                Text("из \(Fmt.clock(total))")
                                    .font(.system(size: 13))
                                    .foregroundStyle(theme.mut)
                            }
                        }
                        .frame(width: 240, height: 240)
                    }
                    .padding(.top, 8)

                    HStack(spacing: 10) {
                        Button("−15 с") { store.adjustRest(-15) }
                            .buttonStyle(BigButtonStyle(bg: theme.s2, fg: theme.fg, height: 44, font: .system(size: 15, weight: .semibold)))
                            .frame(width: 110)
                        Button("+15 с") { store.adjustRest(15) }
                            .buttonStyle(BigButtonStyle(bg: theme.s2, fg: theme.fg, height: 44, font: .system(size: 15, weight: .semibold)))
                            .frame(width: 110)
                    }
                }

                if layout == .journal, let active = store.active {
                    let volume = active.logs.filter { CardioKind(rawValue: $0.key) == nil }.values.flatMap { $0 }.filter(\.done).reduce(0.0) { $0 + $1.volume }
                    HStack {
                        Text("Тоннаж тренировки").foregroundStyle(theme.mut)
                        Spacer()
                        Text(Fmt.tonnageShort(volume)).font(.headline).foregroundStyle(theme.acc)
                    }.padding(15).card()
                }
                if let ex = store.currentExercise, let ref = store.currentRef {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ДАЛЕЕ").font(.system(size: 11, weight: .bold)).tracking(1).foregroundStyle(theme.mut)
                        HStack(spacing: 12) {
                            ArtThumb(image: ex.image)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ex.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.fg)
                                Text(targetText(ex, ref)).font(.system(size: 13)).foregroundStyle(theme.mut)
                            }
                            Spacer(minLength: 4)
                            Button { onTech(ex) } label: {
                                Image(systemName: "info.circle").font(.system(size: 20))
                            }
                            .foregroundStyle(theme.mut)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("ПОДХОДЫ УПРАЖНЕНИЯ").font(.system(size: 11, weight: .bold)).tracking(1).foregroundStyle(theme.mut)
                        HStack(spacing: 6) {
                            ForEach(0..<ex.sets, id: \.self) { i in
                                setPill(ex, i, isNext: i == ref.index)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
    }

    private func targetText(_ ex: Exercise, _ ref: SetRef) -> String {
        if ex.isCardio { return "Кардио · " + ex.prescription }
        var t = "Подход \(ref.index + 1) из \(ex.sets)"
        let current = store.log(ex.id, ref.index)
        let previous = store.lastLog(ex.id, ref.index)
        let w = current.weight.nonEmpty ?? previous?.weight.nonEmpty
        let r = previous?.reps.nonEmpty ?? ex.repsUpper
        if let w { t += " · цель \(w) кг × \(r)" }
        return t
    }

    @ViewBuilder
    private func setPill(_ ex: Exercise, _ i: Int, isNext: Bool) -> some View {
        let l = store.log(ex.id, i)
        if l.done {
            Text(ex.isCardio ? Fmt.clock(l.duration ?? 0) : "\(l.weight.isEmpty ? "—" : l.weight)×\(l.reps.isEmpty ? "—" : l.reps)")
                .font(.system(size: 12, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(theme.acc.opacity(0.16), in: Capsule())
                .foregroundStyle(theme.acc)
        } else {
            Text("\(i + 1)")
                .font(.system(size: 12, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 34)
                .overlay(
                    Capsule()
                        .strokeBorder(isNext ? theme.rest : theme.line, style: StrokeStyle(lineWidth: 2, dash: isNext ? [5, 3] : []))
                )
                .foregroundStyle(isNext ? theme.rest : theme.mut)
        }
    }
}