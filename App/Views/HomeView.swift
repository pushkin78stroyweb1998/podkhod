import SwiftUI

struct HomeView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var openDayID: String?
    @State private var pendingDayID: String?
    @State private var demoOpened = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(Fmt.date(store.now(), "EEEE, d MMMM").capitalizedFirst)
                        .font(.system(size: 13, weight: .semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(theme.mut)
                        .padding(.top, 6)
                    Text("Тренировки")
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.8)
                        .padding(.bottom, 4)

                    hero(store.day(store.homeAction.dayID))

                    ForEach(store.program.days.filter { $0.id != store.suggestedDayID }) { d in
                        dayRow(d)
                    }

                    SectionTitle("Эта неделя")
                    VStack(spacing: 8) {
                        metric("Тренировки", "\(store.weekCount) / \(store.program.days.count)", icon: nil)
                        metric("Время в зале", Fmt.long(store.weekDuration), icon: "stopwatch")
                        metric("Тоннаж", Fmt.tonnageShort(store.weekTonnage), icon: "dumbbell.fill")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                launchButton(store.homeAction)
                    .padding(.horizontal, 21)
                    .padding(.vertical, 10)
                    .background(theme.bg)
            }
            .themedTab()
            .toolbar(.hidden, for: .navigationBar)
        }
        .fullScreenCover(isPresented: Binding(get: { openDayID != nil }, set: { if !$0 { openDayID = nil } })) {
            if let id = openDayID {
                WorkoutView(dayID: id)
                    .environment(store)
                    .environment(\.theme, theme)
                    .preferredColorScheme(theme.isDark ? .dark : .light)
            }
        }
        .confirmationDialog(pendingTitle,
                            isPresented: Binding(get: { pendingDayID != nil }, set: { if !$0 { pendingDayID = nil } }),
                            titleVisibility: .visible) {
            Button("Сохранить её и начать новую") {
                store.finishFromControls()
                store.summary = nil
                openDayID = pendingDayID
            }
            Button("Удалить её и начать новую", role: .destructive) {
                store.discardActive()
                openDayID = pendingDayID
            }
            Button("Отмена", role: .cancel) {}
        }
        .onAppear {
            if DemoSeed.opensWorkout, !demoOpened {
                demoOpened = true
                openDayID = "A"
            }
        }
    }

    private var pendingTitle: String {
        guard let a = store.active else { return "" }
        return "Есть незавершённая тренировка «\(store.day(a.dayID).title)»"
    }

    private func open(_ id: String) {
        if let a = store.active, a.dayID != id {
            pendingDayID = id
        } else {
            openDayID = id
        }
    }

    private func hero(_ d: TrainingDay) -> some View {
        let isActive = store.active?.dayID == d.id
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Pill(text: isActive ? (store.isPaused ? "Пауза" : "В процессе") : "Следующая", color: isActive ? theme.rest : theme.acc)
                Spacer()
                if let last = store.lastDate(dayID: d.id) {
                    Text("прошлая — " + Fmt.date(last, "EE, d MMM"))
                        .font(.system(size: 13))
                        .foregroundStyle(theme.mut)
                }
            }
            HStack(spacing: 14) {
                Text(d.letter)
                    .font(.system(size: 28, weight: .heavy))
                    .frame(width: 58, height: 58)
                    .background(theme.acc.opacity(0.06), in: Circle())
                    .overlay(Circle().strokeBorder(theme.acc.opacity(0.85), lineWidth: 1.4))
                    .foregroundStyle(theme.acc)
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.title).font(.system(size: 22, weight: .heavy)).tracking(-0.4)
                    Text(d.subtitle).font(.system(size: 14)).foregroundStyle(theme.mut)
                }
            }
            metadata(d)
        }
        .padding(17)
        .background(
            LinearGradient(colors: [theme.acc.opacity(0.055), theme.s1.opacity(0)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 34, style: .continuous)
        )
        .card(radius: 34)
    }

    private func metadata(_ day: TrainingDay) -> some View {
        let count = day.exercises.count
        let sets = day.totalSets
        let unit = day.hasCardio ? Fmt.plural(sets, "этап", "этапа", "этапов") : Fmt.plural(sets, "подход", "подхода", "подходов")
        let first = "\(count) " + Fmt.plural(count, "упражнение", "упражнения", "упражнений")
        let detail = "\(sets) \(unit)"
        let time = "≈ \(day.estimatedMinutes) мин"
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                Text(first)
                dividerDot
                Text(detail)
                dividerDot
                Text(time)
            }
            Text("\(first) · \(detail) · \(time)")
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(theme.fg.opacity(0.84))
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 38)
        .background(theme.s2, in: Capsule())
        .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
    }

    private var dividerDot: some View {
        Circle().fill(theme.mut.opacity(0.7)).frame(width: 3, height: 3)
            .padding(.horizontal, 8).frame(maxWidth: .infinity)
    }

    private func metric(_ label: String, _ value: String, icon: String?) -> some View {
        HStack(spacing: 11) {
            ZStack {
                Circle().fill(theme.s2)
                if let icon {
                    Image(systemName: icon).font(.system(size: 17, weight: .medium))
                } else {
                    let ratio = Double(store.weekCount) / Double(max(1, store.program.days.count))
                    Circle().strokeBorder(theme.mut.opacity(0.28), lineWidth: 3).padding(8)
                    Circle().trim(from: 0, to: CGFloat(min(1, max(0, ratio))))
                        .stroke(theme.acc, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .padding(9.5).rotationEffect(.degrees(-90))
                }
            }
            .frame(width: 38, height: 38).accessibilityHidden(true)
            Text(label).font(.system(size: 15)).foregroundStyle(theme.fg.opacity(0.82))
            Spacer(minLength: 0)
            Text(value).font(.system(size: 17, weight: .bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
        }
        .padding(8).padding(.trailing, 10)
        .background(theme.s1, in: Capsule())
        .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func launchButton(_ action: HomeWorkoutAction) -> some View {
        Button { open(action.dayID) } label: {
            HStack(spacing: 14) {
                Image(systemName: action.enabled ? "play.fill" : "plus")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(theme.onAcc)
                    .offset(x: action.enabled ? 1 : 0)
                    .frame(width: 50, height: 50)
                    .background(theme.acc, in: Circle())
                    .accessibilityHidden(true)
                Text(action.label)
                    .font(.system(size: 18, weight: .bold))
                    .minimumScaleFactor(0.78).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if action.enabled {
                    Image(systemName: "arrow.right").font(.system(size: 18, weight: .medium)).accessibilityHidden(true)
                }
            }
            .foregroundStyle(theme.isDark ? theme.acc : theme.fg)
            .padding(7).padding(.trailing, 13)
            .background(LinearGradient(colors: [theme.acc.opacity(0.14), theme.acc.opacity(0.05)],
                                       startPoint: .top, endPoint: .bottom), in: Capsule())
            .background(theme.s1, in: Capsule())
            .overlay(Capsule().strokeBorder(theme.acc.opacity(0.32), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!action.enabled)
        .opacity(action.enabled ? 1 : 0.6)
        .accessibilityIdentifier("home.workoutAction")
    }

    private func dayRow(_ d: TrainingDay) -> some View {
        Button {
            open(d.id)
        } label: {
            HStack(spacing: 12) {
                Text(d.letter)
                    .font(.system(size: 20, weight: .heavy))
                    .frame(width: 44, height: 44)
                    .background(theme.s2, in: Circle())
                    .foregroundStyle(theme.fg)
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.title).font(.system(size: 17, weight: .bold)).foregroundStyle(theme.fg)
                    Text(d.subtitle).font(.system(size: 13)).foregroundStyle(theme.mut).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(theme.mut)
            }
            .padding(11).padding(.trailing, 8)
            .background(theme.s1, in: Capsule())
            .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}