import SwiftUI

struct TechniqueSheet: View {
    let exercise: Exercise
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    NumBadge(text: exercise.badge)
                    Text(exercise.name)
                        .font(.system(size: 21, weight: .heavy))
                        .tracking(-0.4)
                        .foregroundStyle(theme.fg)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 30, height: 30)
                            .background(theme.s2, in: Circle())
                            .foregroundStyle(theme.mut)
                    }
                    .buttonStyle(.plain)
                }

                ExerciseArt(image: exercise.image, height: 170)
                BodyPair(primary: exercise.primary, secondary: exercise.secondary, height: 130)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(exercise.muscleList, id: \.self) { m in
                            Pill(text: m, color: theme.acc)
                        }
                    }
                }

                VStack(spacing: 0) {
                    kv("Инвентарь", exercise.equipment)
                    Divider().overlay(theme.line)
                    kv(exercise.isCardio ? "Цель" : "Подходы", exercise.isCardio ? exercise.prescription : "\(exercise.sets) × \(exercise.reps) · отдых \(Fmt.clock(Double(exercise.rest)))")
                }

                SectionTitle("Техника")
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(exercise.technique.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(i + 1)")
                                .font(.system(size: 12, weight: .heavy))
                                .foregroundStyle(theme.acc)
                                .frame(width: 22, height: 22)
                                .background(theme.s2, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            Text(step)
                                .font(.system(size: 15))
                                .foregroundStyle(theme.fg)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                if !exercise.note.isEmpty {
                    Text(exercise.note)
                        .font(.system(size: 13))
                        .foregroundStyle(theme.fg)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(theme.rest.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                Text(exercise.isCardio ? "Кардио · Анимация движения" : "Иллюстрации: Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.mut)
                    .padding(.top, 6)
            }
            .padding(18)
        }
        .background(theme.s1.ignoresSafeArea())
        .presentationDragIndicator(.visible)
    }

    private func kv(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).foregroundStyle(theme.mut)
            Spacer(minLength: 16)
            Text(v).multilineTextAlignment(.trailing).foregroundStyle(theme.fg)
        }
        .font(.system(size: 14))
        .padding(.vertical, 9)
    }
}

struct SummaryView: View {
    let record: WorkoutRecord
    var onDone: () -> Void
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ZStack {
                    Circle().fill(theme.acc.opacity(0.18)).frame(width: 106, height: 106)
                    Circle().fill(theme.acc).frame(width: 84, height: 84)
                    Image(systemName: "checkmark").font(.system(size: 38, weight: .heavy)).foregroundStyle(theme.onAcc)
                }
                .padding(.top, 36)
                Text("Готово!").font(.system(size: 34, weight: .heavy)).tracking(-0.8)
                Text("\(store.title(of: record)) · \(Fmt.date(record.date, "d MMMM"))")
                    .foregroundStyle(theme.mut)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    StatTile(value: Fmt.long(record.duration), label: "длительность")
                    StatTile(value: "\(record.doneSets) / \(record.plannedSets)", label: record.hasCardio ? "этапов" : "подходов")
                    if record.hasCardio && record.tonnage == 0 {
                        StatTile(value: Fmt.long(record.cardioDuration), label: "кардио")
                    } else {
                        StatTile(value: Fmt.tonnageFull(record.tonnage), label: "тоннаж")
                    }
                    StatTile(value: Fmt.long(record.restTotal), label: "отдых")
                }
                .padding(.top, 10)

                if record.hasCardio && record.tonnage > 0 {
                    Label("Кардио · " + Fmt.long(record.cardioDuration), systemImage: "timer")
                        .font(.subheadline.bold()).foregroundStyle(theme.acc)
                }
                HealthCard(record: store.record(record.id) ?? record)

                if !record.prs.isEmpty {
                    SectionTitle("Рекорды")
                    ForEach(record.prs) { pr in
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 15, weight: .heavy))
                                .frame(width: 34, height: 34)
                                .background(theme.acc.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .foregroundStyle(theme.acc)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pr.name).font(.system(size: 15, weight: .semibold))
                                Text("\(Fmt.weight(pr.weight)) кг × \(pr.reps)" + (pr.previous.map { " · было \(Fmt.weight($0)) кг" } ?? ""))
                                    .font(.system(size: 13))
                                    .foregroundStyle(theme.mut)
                            }
                            Spacer()
                        }
                        .padding(14)
                        .card()
                    }
                }

                Button("Готово", action: onDone)
                    .buttonStyle(BigButtonStyle(bg: theme.acc, fg: theme.onAcc))
                    .padding(.top, 10)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 30)
        }
        .foregroundStyle(theme.fg)
    }
}