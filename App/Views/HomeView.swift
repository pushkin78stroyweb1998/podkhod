import SwiftUI

struct HomeView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var openDayID: String?
    @State private var pendingDayID: String?
    @AppStorage("styleID") private var styleID = "volt"
    private var layout: WorkoutStyle { WorkoutStyle(rawValue: styleID) ?? .volt }
    @State private var demoOpened = false
    @State private var preview: Exercise?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(Fmt.date(store.now(), "EEEE, d MMMM").capitalizedFirst)
                        .font(.system(size: 13, weight: .semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(theme.mut)
                        .padding(.top, 6)
                    Text(layout == .focus ? "Сегодня" : layout == .journal ? "Моя неделя" : "Тренировки")
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.8)
                        .padding(.bottom, 4)

                    let featured = store.day(store.homeAction.dayID)
                    if layout == .journal { JournalWeek() }
                    hero(featured)
                    if layout == .focus && !featured.exercises.isEmpty {
                        SectionTitle("План тренировки")
                        VStack(spacing: 0) {
                            ForEach(featured.exercises) { ex in
                                Button { preview = ex } label: {
                                    HStack(spacing: 12) {
                                        Text(ex.code).font(.subheadline.bold()).foregroundStyle(theme.acc)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(ex.name).font(.subheadline.bold()).foregroundStyle(theme.fg)
                                            Text(ex.prescription).font(.caption).foregroundStyle(theme.mut)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").foregroundStyle(theme.mut)
                                    }.padding(14).contentShape(Rectangle())
                                }.buttonStyle(.plain).multilineTextAlignment(.leading)
                            }
                        }.card()
                    } else if layout == .journal { JournalTrend(day: featured) }

                    ForEach(store.program.days.filter { $0.id != featured.id }) { d in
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
        .sheet(item: $preview) { ex in
            TechniqueSheet(exercise: ex).environment(\.theme, theme)
                .preferredColorScheme(theme.isDark ? .dark : .light)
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
                if layout == .journal {
                Text(d.letter)
                    .font(.system(size: 28, weight: .heavy))
                    .frame(width: 58, height: 58)
                    .background(theme.acc.opacity(0.06), in: Circle())
                    .overlay(Circle().strokeBorder(theme.acc.opacity(0.85), lineWidth: 1.4))
                    .foregroundStyle(theme.acc)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.title).font(.system(size: layout == .volt ? 34 : 24, weight: .heavy)).tracking(-0.4)
                    Text(d.subtitle).font(.system(size: 14)).foregroundStyle(theme.mut)
                }
                Spacer(minLength: 0)
                if layout == .volt {
                    ZStack {
                        Image(systemName: "dumbbell.fill").font(.system(size: 64, weight: .black)).foregroundStyle(theme.acc)
                        Image(systemName: "bolt.fill").font(.system(size: 31, weight: .bold)).foregroundStyle(theme.acc).background(theme.s1, in: Circle())
                    }.rotationEffect(.degrees(-32)).frame(width: 96, height: 82).accessibilityHidden(true)
                } else if layout == .focus, let ex = d.exercises.first, !ex.isCardio {
                    ArtImage(name: ex.image + "_1").frame(width: 114, height: 106)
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
            Text(verbatim: "\(first)   •   \(detail)   •   \(time)")
                .fixedSize(horizontal: true, vertical: false)
            Text(verbatim: "\(first) · \(detail) · \(time)")
                .minimumScaleFactor(0.82)
                .allowsTightening(true)
        }
        .lineLimit(1)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(theme.fg.opacity(0.84))
        .padding(.horizontal, 16)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, minHeight: 38)
        .background(theme.s2, in: Capsule())
        .overlay(Capsule().strokeBorder(theme.line, lineWidth: 1))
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
            HStack(spacing: 10) {
                if layout != .volt { Image(systemName: action.enabled ? "play.fill" : "plus") }
                Text(action.label).font(.system(size: 18, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8)
                if layout == .volt {
                    Spacer(minLength: 0)
                    Image(systemName: action.enabled ? "play.fill" : "plus")
                        .frame(width: 46, height: 46).foregroundStyle(theme.acc).background(theme.onAcc, in: Circle())
                }
            }
            .foregroundStyle(theme.onAcc).padding(.leading, layout == .volt ? 22 : 10).padding(.trailing, 9)
            .frame(maxWidth: .infinity, minHeight: 62).background(theme.acc, in: Capsule())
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