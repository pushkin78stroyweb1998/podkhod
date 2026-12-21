import SwiftUI
import Charts

/// Отдельная вкладка аналитики. Ничего не меняет в программе или журнале тренировки.
struct TrendsView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var exerciseID = ""
    @State private var period: TrendPeriod = .week
    @State private var month = Date()

    private var sessions: [TrendSession] { store.history.map(TrendSession.init) }
    private var exercises: [LibraryExercise] { store.library.exercises.filter { !$0.isCardio }.sorted { $0.name < $1.name } }
    private var calendar: Calendar {
        var value = Calendar(identifier: .iso8601)
        value.locale = Locale(identifier: "ru_RU")
        return value
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Аналитика")
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.8)
                        .padding(.top, 30)

                    if sessions.isEmpty {
                        emptyState
                    } else {
                        exercisePicker
                        workingWeightSection
                        tonnageSection
                        attendanceSection
                        comparisonSection
                        muscleLoadSection
                        recommendationSection
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .themedTab()
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { selectFirstExerciseIfNeeded() }
            .onChange(of: store.history.count) { _, _ in selectFirstExerciseIfNeeded() }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "chart.xyaxis.line")
                .font(.system(size: 40))
                .foregroundStyle(theme.mut)
            Text("Пока нечего сравнивать")
                .font(.system(size: 17, weight: .semibold))
            Text("Завершите хотя бы одну тренировку — здесь появятся вес, тоннаж, посещения и нагрузка на мышцы.")
                .font(.system(size: 14))
                .foregroundStyle(theme.mut)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .card()
    }

    private var exercisePicker: some View {
        VStack(alignment: .leading, spacing: 7) {
            SectionTitle("Рабочий вес")
            Picker("Упражнение", selection: $exerciseID) {
                ForEach(exercises) { exercise in
                    Text(exercise.name).tag(exercise.id)
                }
            }
            .pickerStyle(.menu)
            .tint(theme.acc)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(theme.s1, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(theme.line, lineWidth: 1))
        }
    }

    private var workingWeightSection: some View {
        let points = TrendAnalytics.workingWeight(sessions: sessions, exerciseID: exerciseID)
        return VStack(alignment: .leading, spacing: 10) {
            if points.isEmpty {
                chartPlaceholder("Для этого упражнения ещё нет завершённых подходов.")
            } else {
                Chart(points) { point in
                    AreaMark(
                        x: .value("Дата", point.date),
                        y: .value("Вес", point.weight)
                    )
                    .foregroundStyle(theme.acc.opacity(0.14))
                    LineMark(
                        x: .value("Дата", point.date),
                        y: .value("Вес", point.weight)
                    )
                    .foregroundStyle(theme.acc)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    PointMark(
                        x: .value("Дата", point.date),
                        y: .value("Вес", point.weight)
                    )
                    .foregroundStyle(theme.acc)
                }
                .chartYAxis { AxisMarks(position: .leading) }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                .chartYScale(domain: chartWeightDomain(points))
                .chartLegend(.hidden)
                .frame(height: 180)
                .padding(12)
                .card()

                HStack {
                    Text("Последний рабочий вес")
                    Spacer()
                    Text("\(Fmt.weight(points.last?.weight ?? 0)) кг")
                        .fontWeight(.bold)
                        .foregroundStyle(theme.acc)
                }
                .font(.system(size: 14))
                .foregroundStyle(theme.mut)
                .padding(.horizontal, 4)
            }
        }
    }

    private var tonnageSection: some View {
        let buckets = TrendAnalytics.tonnage(sessions: sessions, period: period, calendar: calendar)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle("Тоннаж")
                Spacer()
                Picker("Период", selection: $period) {
                    Text("Недели").tag(TrendPeriod.week)
                    Text("Месяцы").tag(TrendPeriod.month)
                }
                .pickerStyle(.segmented)
                .frame(width: 174)
            }

            Chart(buckets) { bucket in
                BarMark(
                    x: .value("Период", bucket.start, unit: period.component),
                    y: .value("Тоннаж", bucket.tonnage)
                )
                .foregroundStyle(theme.acc.gradient)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            .chartYAxis { AxisMarks(position: .leading) }
            .chartLegend(.hidden)
            .frame(height: 180)
            .padding(12)
            .card()

            Text("Всего за историю: \(Fmt.tonnageFull(sessions.reduce(0) { $0 + $1.tonnage }))")
                .font(.system(size: 13))
                .foregroundStyle(theme.mut)
                .padding(.horizontal, 4)
        }
    }

    private var attendanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Посещения")
            HStack {
                Button { moveMonth(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.acc)
                Spacer()
                Text(Fmt.date(month, "LLLL yyyy").capitalizedFirst)
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Button { moveMonth(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.acc)
            }
            .padding(.horizontal, 4)

            AttendanceCalendar(month: month, attendance: TrendAnalytics.attendance(
                sessions: sessions,
                monthContaining: month,
                calendar: calendar
            ))
            .environment(\.theme, theme)
            .padding(12)
            .card()
        }
    }

    private var comparisonSection: some View {
        let latest = sessions.max { $0.date < $1.date }
        let comparison = latest.flatMap { TrendAnalytics.comparison(sessions: sessions, dayID: $0.dayID) }
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Последняя и предыдущая")
            if let comparison {
                VStack(alignment: .leading, spacing: 10) {
                    Text(title(of: comparison.current))
                        .font(.system(size: 17, weight: .bold))
                    HStack(spacing: 8) {
                        comparisonTile("Тоннаж", comparison.tonnageDelta, unit: "кг")
                        comparisonTile("Подходы", Double(comparison.doneSetsDelta), unit: "")
                        comparisonTile("Время", comparison.durationDelta / 60, unit: "мин")
                    }
                    Text("\(Fmt.date(comparison.previous.date, "d MMMM")) → \(Fmt.date(comparison.current.date, "d MMMM"))")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.mut)
                }
                .padding(14)
                .card()
            } else {
                chartPlaceholder("Нужны две завершённые тренировки с одним названием.")
            }
        }
    }

    private var muscleLoadSection: some View {
        let load = TrendAnalytics.muscleLoad(
            sessions: sessions,
            exercises: store.library.exercises.map(TrendExercise.init),
            weekContaining: Date(),
            calendar: calendar
        )
        let atlas = MuscleAtlas.bundled
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle("Нагрузка на мышцы за неделю")
            if load.isEmpty {
                chartPlaceholder("На этой неделе пока нет завершённых подходов.")
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 18) {
                        TrendsBodyMap(shapes: atlas.front, load: load)
                        TrendsBodyMap(shapes: atlas.back, load: load)
                    }
                    .frame(height: 210)
                    HStack {
                        Text("Спереди")
                        Spacer()
                        Text("Сзади")
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(theme.mut)
                    .padding(.horizontal, 22)
                }
                .padding(12)
                .card()

                let strongest = load.sorted { $0.effectiveSets > $1.effectiveSets }.prefix(3)
                Text(strongest.compactMap { item in
                    atlas.info(item.key).map { "\($0.name) · \(Fmt.weight(item.effectiveSets)) подх." }
                }.joined(separator: "  ·  "))
                .font(.system(size: 13))
                .foregroundStyle(theme.mut)
                .padding(.horizontal, 4)
            }
        }
    }

    private var recommendationSection: some View {
        let history = sessions
        let plans = Dictionary(grouping: store.plan.days.flatMap(\.items), by: \.exerciseID)
        let recommendations = exercises.compactMap { exercise -> (LibraryExercise, TrendWeightRecommendation)? in
            guard let target = plans[exercise.id]?.compactMap({ targetReps(in: $0.reps) }).max(),
                  let recommendation = TrendAnalytics.recommendation(
                    sessions: history,
                    exerciseID: exercise.id,
                    targetReps: target
                  ) else { return nil }
            return (exercise, recommendation)
        }
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Следующий вес")
            if recommendations.isEmpty {
                Text("Совет появится после двух одинаковых занятий с явно введёнными повторами на верхней границе диапазона.")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.mut)
                    .padding(14)
                    .card()
            } else {
                ForEach(recommendations.indices, id: \.self) { index in
                    let (exercise, recommendation) = recommendations[index]
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(exercise.name).font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Text("\(Fmt.weight(recommendation.suggestedWeight)) кг")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(theme.acc)
                        }
                        Text("Два занятия подряд: \(Fmt.weight(recommendation.currentWeight)) кг × не менее \(recommendation.targetReps) повторов.")
                            .font(.system(size: 13))
                            .foregroundStyle(theme.mut)
                        Text("Вес не меняется автоматически — внесите его вручную в следующем подходе.")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.mut)
                    }
                    .padding(14)
                    .card(border: theme.acc.opacity(0.5))
                }
            }
        }
    }

    private func selectFirstExerciseIfNeeded() {
        guard !exercises.isEmpty else { exerciseID = ""; return }
        if !exercises.contains(where: { $0.id == exerciseID }) {
            exerciseID = exercises.first(where: { exercise in
                sessions.contains { ($0.sets[exercise.id] ?? []).contains(where: \.isDone) }
            })?.id ?? exercises[0].id
        }
    }

    private func moveMonth(_ offset: Int) {
        month = calendar.date(byAdding: .month, value: offset, to: month) ?? month
    }

    private func chartWeightDomain(_ points: [TrendWeightPoint]) -> ClosedRange<Double> {
        let minimum = points.map(\.weight).min() ?? 0
        let maximum = points.map(\.weight).max() ?? 1
        let margin = max(2.5, (maximum - minimum) * 0.2)
        return max(0, minimum - margin)...(maximum + margin)
    }

    private func title(of session: TrendSession) -> String {
        guard let record = store.record(session.id) else { return "Тренировка" }
        return store.title(of: record)
    }

    private func targetReps(in text: String) -> Int? {
        let parts = text.components(separatedBy: CharacterSet(charactersIn: "–-"))
        let last = parts.last?.trimmingCharacters(in: .whitespaces) ?? text
        return Int(last)
    }

    private func comparisonTile(_ title: String, _ value: Double, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value > 0 ? "+\(Fmt.weight(value))\(unit.isEmpty ? "" : " \(unit)")" : "\(Fmt.weight(value))\(unit.isEmpty ? "" : " \(unit)")")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(value >= 0 ? theme.acc : theme.stop)
                .lineLimit(1)
            Text(title).font(.system(size: 12)).foregroundStyle(theme.mut)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(theme.s2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func chartPlaceholder(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(theme.mut)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .card()
    }
}

private struct AttendanceCalendar: View {
    let month: Date
    let attendance: [TrendAttendanceDay]
    @Environment(\.theme) private var theme

    private var calendar: Calendar {
        var value = Calendar(identifier: .iso8601)
        value.locale = Locale(identifier: "ru_RU")
        return value
    }

    var body: some View {
        let days = calendar.range(of: .day, in: .month, for: month) ?? 1..<2
        let start = calendar.date(from: calendar.dateComponents([.year, .month], from: month)) ?? month
        let leading = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let visits = Dictionary(uniqueKeysWithValues: attendance.map { (calendar.startOfDay(for: $0.date), $0.visits) })
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        VStack(spacing: 7) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"], id: \.self) { weekday in
                    Text(weekday)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(theme.mut)
                }
                ForEach(0..<leading, id: \.self) { _ in Color.clear.frame(height: 32) }
                ForEach(Array(days), id: \.self) { day in
                    let date = calendar.date(byAdding: .day, value: day - 1, to: start) ?? start
                    let count = visits[calendar.startOfDay(for: date), default: 0]
                    Text("\(day)")
                        .font(.system(size: 13, weight: count > 0 ? .bold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(count == 0 ? Color.clear : theme.acc.opacity(count > 1 ? 1 : 0.55), in: Circle())
                        .foregroundStyle(count == 0 ? theme.fg : theme.onAcc)
                        .accessibilityLabel("\(day): \(count) \(Fmt.plural(count, "тренировка", "тренировки", "тренировок"))")
                }
            }
            HStack(spacing: 6) {
                Circle().fill(theme.acc.opacity(0.55)).frame(width: 10, height: 10)
                Text("тренировка")
                Circle().fill(theme.acc).frame(width: 10, height: 10).padding(.leading, 6)
                Text("две и больше")
            }
            .font(.system(size: 12))
            .foregroundStyle(theme.mut)
        }
    }
}

private struct TrendsBodyMap: View {
    let shapes: [BodyShape]
    let load: [TrendMuscleLoad]
    @Environment(\.theme) private var theme

    private var values: [String: Double] { Dictionary(uniqueKeysWithValues: load.map { ($0.key, $0.effectiveSets) }) }
    private var maximum: Double { max(values.values.max() ?? 1, 1) }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 100, geometry.size.height / 200)
            let dx = (geometry.size.width - 100 * scale) / 2
            let dy = (geometry.size.height - 200 * scale) / 2
            ZStack {
                ForEach(Array(shapes.enumerated()), id: \.offset) { _, shape in
                    let path = BodyMap.path(shape, scale: scale, dx: dx, dy: dy)
                    path.fill(color(for: shape.key))
                    path.stroke(theme.bg.opacity(0.9), lineWidth: 0.6)
                }
            }
        }
        .aspectRatio(0.5, contentMode: .fit)
    }

    private func color(for key: String?) -> Color {
        guard let key else { return theme.s2 }
        guard let value = values[key], value > 0 else { return theme.mut.opacity(theme.isDark ? 0.24 : 0.18) }
        return theme.acc.opacity(0.28 + 0.72 * min(1, value / maximum))
    }
}