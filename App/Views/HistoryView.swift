import SwiftUI

struct HistoryView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("История")
                        .font(.system(size: 34, weight: .heavy))
                        .tracking(-0.8)
                        .padding(.top, 30)
                        .padding(.bottom, 4)

                    if store.history.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "calendar.badge.clock").font(.system(size: 40)).foregroundStyle(theme.mut)
                            Text("Пока нет тренировок").font(.system(size: 17, weight: .semibold))
                            Text("Завершённые тренировки появятся здесь — с весами, повторами и временем.")
                                .font(.system(size: 14))
                                .foregroundStyle(theme.mut)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(28)
                        .card()
                    }

                    ForEach(store.history.reversed()) { rec in
                        NavigationLink(value: rec.id) {
                            HistoryRow(record: rec)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                store.deleteRecord(rec.id)
                            } label: { Label("Удалить", systemImage: "trash") }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .themedTab()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                if let rec = store.record(id) {
                    HistoryDetail(record: rec)
                }
            }
        }
    }
}

struct HistoryRow: View {
    let record: WorkoutRecord
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 12) {
            Text(store.letter(of: record))
                .font(.system(size: 20, weight: .heavy))
                .frame(width: 44, height: 44)
                .background(theme.s2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(theme.acc)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(store.title(of: record)) · \(Fmt.date(record.date, "EE, d MMMM"))")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.fg)
                Text(record.hasCardio ? "\(Fmt.long(record.duration)) · кардио \(Fmt.long(record.cardioDuration))" :
                        "\(Fmt.long(record.duration)) · \(record.doneSets)/\(record.plannedSets) подходов · \(Fmt.tonnageShort(record.tonnage))")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.mut)
                HealthInline(health: record.health)
            }
            Spacer()
            if !record.prs.isEmpty {
                Pill(text: "↑ \(record.prs.count)", color: theme.acc)
            }
            Image(systemName: "chevron.right").foregroundStyle(theme.mut)
        }
        .padding(14)
        .card()
        .contentShape(Rectangle())
    }
}

struct HistoryDetail: View {
    let record: WorkoutRecord
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    StatTile(value: Fmt.long(record.duration), label: "время")
                    StatTile(value: "\(record.doneSets)/\(record.plannedSets)", label: record.hasCardio ? "этапы" : "подходы")
                    if record.hasCardio && record.tonnage == 0 {
                        StatTile(value: Fmt.long(record.cardioDuration), label: "кардио")
                    } else {
                        StatTile(value: Fmt.tonnageShort(record.tonnage), label: "тоннаж")
                    }
                }
                HealthCard(record: store.record(record.id) ?? record)
                ForEach(store.exercises(of: record)) { ex in
                    let sets = (record.logs[ex.id] ?? []).filter(\.done)
                    if !sets.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                NumBadge(text: ex.badge, active: false)
                                Text(ex.name).font(.system(size: 15, weight: .semibold))
                                if record.prs.contains(where: { $0.exerciseID == ex.id }) {
                                    Pill(text: "рекорд", color: theme.acc)
                                }
                            }
                            ForEach(Array(sets.enumerated()), id: \.offset) { i, s in
                                HStack {
                                    Text("\(i + 1).").foregroundStyle(theme.mut).frame(width: 22, alignment: .leading)
                                    if let kind = ex.cardio {
                                        Text(s.cardio?.description(for: kind).nonEmpty ?? "Кардио")
                                    } else {
                                        Text("\(s.weight.isEmpty ? "—" : s.weight) кг × \(s.reps.isEmpty ? "—" : s.reps)")
                                    }
                                    Spacer()
                                    Text(s.duration.map { Fmt.clock($0) } ?? "").foregroundStyle(theme.mut).monospacedDigit()
                                }
                                .font(.system(size: 14))
                            }
                        }
                        .padding(14)
                        .card()
                    }
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .foregroundStyle(theme.fg)
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle("\(store.title(of: record)) · \(Fmt.date(record.date, "d MMMM"))")
        .task { if record.health?.fromWatchWorkout != true { await store.refreshHealth(record.id) } }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}