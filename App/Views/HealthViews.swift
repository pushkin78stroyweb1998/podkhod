import SwiftUI

/// Пульс и калории с Apple Watch для одной тренировки.
struct HealthCard: View {
    let record: WorkoutRecord
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @AppStorage("healthOn") private var healthOn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "applewatch").foregroundStyle(theme.stop)
                Text("Apple Watch").font(.system(size: 15, weight: .bold))
                Spacer()
                if store.healthLoading {
                    ProgressView().controlSize(.small)
                } else if healthOn, store.healthAvailable, record.health?.fromWatchWorkout != true {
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
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    StatTile(value: h.avgHeartRate.map { "\(Int($0.rounded())) уд/мин" } ?? "—", label: "средний пульс")
                    StatTile(value: h.maxHeartRate.map { "\(Int($0.rounded())) уд/мин" } ?? "—", label: "максимальный пульс")
                    StatTile(value: h.activeCalories.map { "\(Int($0.rounded())) ккал" } ?? "—", label: "активные калории")
                    StatTile(value: h.watchDuration.map { Fmt.long($0) } ?? "—", label: "время на часах")
                }
                Text(h.fromWatchWorkout
                     ? "Из тренировки на часах: \(h.watchActivity ?? "тренировка")."
                     : "Тренировка на часах не найдена — показаны замеры «Здоровья» за это время.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.mut)
            } else {
                Text(emptyText)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.mut)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var emptyText: String {
        if !store.healthAvailable { return "«Здоровье» недоступно на этом устройстве." }
        if !healthOn { return "Чтобы видеть пульс и калории, включи «Apple Watch и Здоровье» в настройках." }
        if record.healthCheckedAt == nil { return "Ищем тренировку часов в «Здоровье»…" }
        return "Данных с часов пока нет. Часы досылают тренировку в течение пары минут после завершения — нажми «Обновить»."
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
