import SwiftUI

/// Пульс и калории для одной тренировки: из «Здоровья», через «Команды» или вручную.
struct HealthCard: View {
    let record: WorkoutRecord
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @AppStorage("healthOn") private var healthOn = false
    @State private var manual = false

    private struct Tile: Identifiable {
        let value: String
        let label: String
        var id: String { label }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "applewatch").foregroundStyle(theme.stop)
                Text("Пульс и калории").font(.system(size: 15, weight: .bold))
                Spacer()
                if store.healthLoading {
                    ProgressView().controlSize(.small)
                } else if healthOn, store.healthKitActive, record.health?.fromWatchWorkout != true {
                    Button {
                        Task { await store.refreshHealth(record.id) }
                    } label: {
                        Label("Обновить", systemImage: "arrow.clockwise").font(.system(size: 13, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(theme.acc)
                }
            }

            if let h = record.health, !h.isEmpty {
                let tiles = tiles(h)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: tiles.count == 3 ? 3 : 2),
                          spacing: 8) {
                    ForEach(tiles) { t in StatTile(value: t.value, label: t.label) }
                }
                Text(sourceText(h))
                    .font(.system(size: 12))
                    .foregroundStyle(theme.mut)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(emptyText)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.mut)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let error = store.healthError {
                Text(error)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.stop)
                    .fixedSize(horizontal: false, vertical: true)
                    .onTapGesture { store.healthError = nil }
            }

            if store.healthViaShortcut || record.health?.source == "manual" {
                HStack(spacing: 8) {
                    if store.healthViaShortcut, healthOn, store.canUseShortcut(for: record),
                       let url = store.shortcutURL(for: record) {
                        Button {
                            store.healthError = nil
                            openURL(url)
                        } label: {
                            Label("Забрать", systemImage: "heart.text.square")
                                .font(.system(size: 15, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(theme.acc, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                .foregroundStyle(theme.onAcc)
                        }
                        .buttonStyle(.plain)
                    }
                    Button { manual = true } label: {
                        Label("Ввести вручную", systemImage: "square.and.pencil")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(theme.s2, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            .foregroundStyle(theme.fg)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .sheet(isPresented: $manual) {
            ManualHealthSheet(record: record)
        }
    }

    private func tiles(_ h: HealthStats) -> [Tile] {
        var t = [
            Tile(value: h.avgHeartRate.map { "\(Int($0.rounded()))" } ?? "—", label: "средний пульс"),
            Tile(value: h.maxHeartRate.map { "\(Int($0.rounded()))" } ?? "—", label: "макс. пульс"),
            Tile(value: h.activeCalories.map { "\(Int($0.rounded()))" } ?? "—", label: "ккал"),
        ]
        if let d = h.watchDuration { t.append(Tile(value: Fmt.long(d), label: "время на часах")) }
        return t
    }

    private func sourceText(_ h: HealthStats) -> String {
        switch h.source {
        case "shortcut": return "Через «Команды»: замеры пульса (уд/мин) и активной энергии с начала тренировки."
        case "manual": return "Введено вручную, пульс в уд/мин."
        default:
            return h.fromWatchWorkout
                ? "Из тренировки на часах: \(h.watchActivity ?? "тренировка"), пульс в уд/мин."
                : "Тренировка на часах не найдена — показаны замеры «Здоровья» за это время."
        }
    }

    private var emptyText: String {
        if store.healthViaShortcut {
            if !healthOn {
                return "Введи пульс и калории с итогов тренировки на часах или включи «Пульс и калории с часов» в настройках, чтобы забирать их через «Команды»."
            }
            if !store.canUseShortcut(for: record) {
                return "Замеры с начала тренировки уже не собрать командой — введи данные вручную с итогов тренировки на часах."
            }
            return "Заверши тренировку на часах и нажми «Забрать»: «Команды» прочитают пульс и калории и вернут их сюда."
        }
        if !store.healthAvailable { return "«Здоровье» недоступно на этом устройстве." }
        if !healthOn { return "Чтобы видеть пульс и калории, включи «Apple Watch и Здоровье» в настройках." }
        if record.healthCheckedAt == nil { return "Ищем тренировку часов в «Здоровье»…" }
        return "Данных с часов пока нет. Часы досылают тренировку в течение пары минут после завершения — нажми «Обновить»."
    }
}

/// Ручной ввод: значения с итогов тренировки на часах (приложение «Фитнес» → тренировка).
struct ManualHealthSheet: View {
    let record: WorkoutRecord
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State private var avg = ""
    @State private var maxHR = ""
    @State private var kcal = ""
    @State private var minutes = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Возьми цифры из итогов тренировки: на часах сразу после завершения или на iPhone в приложении «Фитнес» → «Тренировки».")
                        .font(.system(size: 14))
                        .foregroundStyle(theme.mut)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        field("Средний пульс", "уд/мин", $avg)
                        Rectangle().fill(theme.line).frame(height: 1)
                        field("Максимальный пульс", "уд/мин", $maxHR)
                        Rectangle().fill(theme.line).frame(height: 1)
                        field("Активные калории", "ккал", $kcal)
                        Rectangle().fill(theme.line).frame(height: 1)
                        field("Время на часах", "мин", $minutes)
                    }
                    .padding(.horizontal, 14)
                    .card(radius: 16)
                    Text("Пустое поле — значение не сохраняется.")
                        .font(.system(size: 12))
                        .foregroundStyle(theme.mut)
                }
                .padding(18)
            }
            .foregroundStyle(theme.fg)
            .background(theme.bg.ignoresSafeArea())
            .navigationTitle("Пульс и калории")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        store.setManualHealth(record.id, avg: num(avg), max: num(maxHR), kcal: num(kcal), minutes: num(minutes))
                        dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                let h = store.record(record.id)?.health ?? record.health
                avg = h?.avgHeartRate.map { "\(Int($0.rounded()))" } ?? ""
                maxHR = h?.maxHeartRate.map { "\(Int($0.rounded()))" } ?? ""
                kcal = h?.activeCalories.map { "\(Int($0.rounded()))" } ?? ""
                minutes = h?.watchDuration.map { "\(Int(($0 / 60).rounded()))" } ?? ""
            }
        }
        .presentationDetents([.medium, .large])
        .environment(\.theme, theme)
    }

    private func num(_ s: String) -> Double? {
        guard let v = Double(s.replacingOccurrences(of: ",", with: ".").filter { !$0.isWhitespace }), v > 0 else { return nil }
        return v
    }

    private func field(_ title: String, _ unit: String, _ value: Binding<String>) -> some View {
        HStack {
            Text(title).font(.system(size: 15))
            Spacer()
            TextField("—", text: value)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 80)
            Text(unit).font(.system(size: 13)).foregroundStyle(theme.mut).frame(width: 52, alignment: .leading)
        }
        .padding(.vertical, 11)
    }
}

/// Пошаговая настройка команды «Подход пульс» и проверка.
struct ShortcutSetupView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL

    private let steps: [String] = [
        "Открой «Команды» → «+» и назови команду точно: «\(WorkoutStore.shortcutName)».",
        "Действие «Скорректировать дату»: «Вычесть» → число — переменная «Входные данные команды» → единица «минуты» → дата — «Текущая дата».",
        "Действие «Найти образцы данных Здоровья»: тип «Пульс», добавь фильтр «Дата начала» → «после» → «Скорректированная дата».",
        "«Вычислить статистику»: «Среднее» для найденных образцов. Затем «Задать переменную» с именем avg.",
        "Ещё раз «Вычислить статистику»: «Максимум» для тех же образцов пульса. «Задать переменную» — mx.",
        "Ещё раз «Найти образцы данных Здоровья»: тип «Активная энергия», тот же фильтр по дате.",
        "«Вычислить статистику»: «Сумма» для образцов энергии. «Задать переменную» — kcal.",
        "Действие «Текст»: pulse=[avg] max=[mx] kcal=[kcal] — вместо скобок вставь переменные.",
        "Последнее действие — «Остановить и вывести»: «Текст».",
        "Если вверху команды есть «Получать … входные данные», разреши тип «Текст».",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Бесплатный Apple ID не даёт приложениям прямой доступ к «Здоровью» — это ограничение Apple. Системное приложение «Команды» такой доступ имеет: один раз создай команду, и «Подход» будет получать через неё пульс и калории за тренировку.")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.mut)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    if let url = URL(string: "shortcuts://create-shortcut") { openURL(url) }
                } label: {
                    Label("Открыть «Команды»", systemImage: "square.stack.3d.up.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(theme.s2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(theme.fg)
                }
                .buttonStyle(.plain)

                SectionTitle("Шаги")
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(steps.indices, id: \.self) { i in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(i + 1)")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(theme.acc)
                                .frame(width: 24, height: 22)
                                .background(theme.s2, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            Text(steps[i]).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Text("Названия действий в твоей версии iOS могут немного отличаться — ищи их в поиске действий по словам «дату», «образцы», «статистик», «переменн», «вывести». При первом запуске «Команды» спросят доступ к «Здоровью» — разреши.")
                    .font(.system(size: 13))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.rest.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .fixedSize(horizontal: false, vertical: true)

                SectionTitle("Проверка")
                Text("Нажми — команда соберёт замеры за последний час и вернёт результат сюда. Перед проверкой часы должны быть на руке хотя бы полчаса.")
                    .font(.system(size: 14)).foregroundStyle(theme.mut)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    store.healthError = nil
                    store.shortcutTestResult = nil
                    if let url = store.shortcutURL(for: nil) { openURL(url) }
                } label: {
                    Label("Проверить команду", systemImage: "play.fill")
                        .font(.system(size: 17, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(theme.acc, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(theme.onAcc)
                }
                .buttonStyle(.plain)
                if let ok = store.shortcutTestResult {
                    Label(ok, systemImage: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.acc)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let error = store.healthError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(theme.stop)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .foregroundStyle(theme.fg)
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle("Команда для пульса")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

/// Краткая строка для списка истории: «♥ 118 · 320 ккал».
struct HealthInline: View {
    let health: HealthStats?
    @Environment(\.theme) private var theme

    var body: some View {
        if let h = health, !h.isEmpty {
            HStack(spacing: 8) {
                if let hr = h.avgHeartRate {
                    Label("\(Int(hr.rounded()))", systemImage: "heart.fill").foregroundStyle(theme.stop)
                }
                if let kcal = h.activeCalories {
                    Label("\(Int(kcal.rounded())) ккал", systemImage: "flame.fill").foregroundStyle(theme.rest)
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .labelStyle(.titleAndIcon)
        }
    }
}
