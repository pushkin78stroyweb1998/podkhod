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

                    hero(store.day(store.suggestedDayID))

                    ForEach(store.program.days.filter { $0.id != store.suggestedDayID }) { d in
                        dayRow(d)
                    }

                    SectionTitle("Эта неделя")
                    HStack(spacing: 8) {
                        StatTile(value: "\(store.weekCount) / \(store.program.days.count)", label: "тренировки")
                        StatTile(value: Fmt.long(store.weekDuration), label: "в зале")
                        StatTile(value: Fmt.tonnageShort(store.weekTonnage), label: "тоннаж")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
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
                    .background(theme.acc, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .foregroundStyle(theme.onAcc)
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.title).font(.system(size: 22, weight: .heavy)).tracking(-0.4)
                    Text(d.subtitle).font(.system(size: 14)).foregroundStyle(theme.mut)
                }
            }
            HStack(spacing: 8) {
                metaChip("\(d.exercises.count) " + Fmt.plural(d.exercises.count, "упражнение", "упражнения", "упражнений"))
                metaChip("\(d.totalSets) " + (d.hasCardio ? Fmt.plural(d.totalSets, "этап", "этапа", "этапов") : Fmt.plural(d.totalSets, "подход", "подхода", "подходов")))
                metaChip("≈ \(d.estimatedMinutes) мин")
            }
            Button {
                open(d.id)
            } label: {
                Label(d.exercises.isEmpty ? "Добавь упражнения в настройках"
                      : isActive ? "Продолжить · \(store.doneSetsCount)/\(d.totalSets)" : "Начать тренировку",
                      systemImage: d.exercises.isEmpty ? "plus" : "play.fill")
            }
            .buttonStyle(BigButtonStyle(bg: theme.acc, fg: theme.onAcc))
            .disabled(d.exercises.isEmpty)
            .opacity(d.exercises.isEmpty ? 0.5 : 1)
        }
        .padding(16)
        .card(radius: 24)
    }

    private func metaChip(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(theme.mut)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(theme.s2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .lineLimit(1)
    }

    private func dayRow(_ d: TrainingDay) -> some View {
        Button {
            open(d.id)
        } label: {
            HStack(spacing: 12) {
                Text(d.letter)
                    .font(.system(size: 20, weight: .heavy))
                    .frame(width: 44, height: 44)
                    .background(theme.s2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(theme.fg)
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.title).font(.system(size: 17, weight: .bold)).foregroundStyle(theme.fg)
                    Text(d.subtitle).font(.system(size: 13)).foregroundStyle(theme.mut).lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(theme.mut)
            }
            .padding(14)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}