import SwiftUI

// MARK: - Мои тренировки

struct PlanEditorView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var confirmReset = false
    @State private var dayToDelete: TrainingDay?

    var body: some View {
        let days = store.program.days
        List {
            Section {
                ForEach(days) { d in
                    NavigationLink(value: SettingsRoute.day(d.id)) {
                        HStack(spacing: 12) {
                            Text(d.letter)
                                .font(.system(size: 18, weight: .heavy))
                                .frame(width: 40, height: 40)
                                .background(theme.s2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(theme.acc)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(d.title).font(.system(size: 16, weight: .semibold))
                                Text("\(d.exercises.count) упр. · \(d.totalSets) \(d.hasCardio ? "этап." : "подх.") · \(d.subtitle)")
                                    .font(.system(size: 13))
                                    .foregroundStyle(theme.mut)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowBackground(theme.s1)
                    .deleteDisabled(days.count <= 1 || store.active?.dayID == d.id)
                }
                .onMove { store.moveDays(from: $0, to: $1) }
                .onDelete { idx in
                    if let i = idx.first { dayToDelete = days[i] }
                }

                Button {
                    store.addDay()
                } label: {
                    Label("Добавить тренировочный день", systemImage: "plus.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.acc)
                }
                .listRowBackground(theme.s1)
            } footer: {
                Text("Дни идут по кругу: после последнего снова первый. Порядок меняется кнопкой «Изменить», удаление — свайпом влево.")
                    .foregroundStyle(theme.mut)
            }

            Section {
                NavigationLink(value: SettingsRoute.library(pickFor: nil)) {
                    Text("Библиотека упражнений · \(store.library.exercises.count)")
                }
                .listRowBackground(theme.s1)
                if store.isCustomPlan && store.active == nil {
                    Button(role: .destructive) { confirmReset = true } label: {
                        Text("Вернуть программу по умолчанию")
                    }
                    .listRowBackground(theme.s1)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.bg.ignoresSafeArea())
        .foregroundStyle(theme.fg)
        .tint(theme.acc)
        .navigationTitle("Мои тренировки")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { EditButton() }
        .alert("Вернуть программу по умолчанию?", isPresented: $confirmReset) {
            Button("Вернуть", role: .destructive) { store.resetProgram() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Дни А и Б вернутся к исходным упражнениям, подходам и отдыху. История тренировок сохранится.")
        }
        .alert("Удалить «\(dayToDelete?.title ?? "")»?", isPresented: Binding(get: { dayToDelete != nil }, set: { if !$0 { dayToDelete = nil } })) {
            Button("Удалить", role: .destructive) {
                if let d = dayToDelete { store.removeDay(d.id) }
                dayToDelete = nil
            }
            Button("Отмена", role: .cancel) { dayToDelete = nil }
        } message: {
            Text("История прошлых тренировок этого дня сохранится.")
        }
    }
}

// MARK: - Один день

struct DayEditorView: View {
    let dayID: String
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var title = ""
    @State private var expandedID: String?
    @State private var techExercise: Exercise?

    var body: some View {
        let day = store.day(dayID)
        List {
            Section {
                TextField("Название", text: $title)
                    .font(.system(size: 17, weight: .semibold))
                    .onSubmit { commitTitle() }
                    .listRowBackground(theme.s1)
            } header: {
                Text("Название дня")
            }

            if store.active?.dayID == dayID {
                Section { Text("Заверши текущую тренировку, чтобы изменить программу этого дня.") }
            } else if day.exercises.count > 1 {
                Section {
                    NavigationLink { RoundEditor(dayID: dayID) } label: {
                        Label("Суперсеты и круги", systemImage: "arrow.triangle.2.circlepath")
                    }.listRowBackground(theme.s1)
                }
            }
            Section {
                ForEach(day.exercises) { ex in
                    row(ex)
                        .listRowBackground(theme.s1)
                }
                .onMove { store.moveExercises(in: dayID, from: $0, to: $1) }
                .onDelete { idx in
                    for i in idx { store.removeExercise(day.exercises[i].id, from: dayID) }
                }

                NavigationLink(value: SettingsRoute.library(pickFor: dayID)) {
                    Label("Добавить упражнения", systemImage: "plus.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.acc)
                }
                .listRowBackground(theme.s1)
            } header: {
                Text("Упражнения · \(day.exercises.count)")
            } footer: {
                Text("Нажми на упражнение, чтобы изменить время кардио или параметры силовых подходов. Удаление — свайпом влево, порядок — «Изменить».")
                    .foregroundStyle(theme.mut)
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.bg.ignoresSafeArea())
        .foregroundStyle(theme.fg)
        .tint(theme.acc)
        .disabled(store.active?.dayID == dayID)
        .navigationTitle(day.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { EditButton() }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { title = day.title }
        .onDisappear { commitTitle() }
        .sheet(item: $techExercise) { ex in
            TechniqueSheet(exercise: ex)
                .environment(\.theme, theme)
                .preferredColorScheme(theme.isDark ? .dark : .light)
        }
    }

    private func commitTitle() {
        let t = title.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty, t != store.day(dayID).title { store.renameDay(dayID, t) }
    }

    @ViewBuilder
    private func row(_ ex: Exercise) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expandedID = expandedID == ex.id ? nil : ex.id }
            } label: {
                HStack(spacing: 10) {
                    NumBadge(text: ex.badge, active: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ex.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.fg)
                        Text(ex.isCardio ? ex.prescription : "\(ex.sets) × \(ex.reps) · отдых \(Fmt.clock(Double(ex.rest)))")
                            .font(.system(size: 13)).foregroundStyle(theme.mut)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: expandedID == ex.id ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.mut)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expandedID == ex.id {
                if ex.isCardio {
                    Stepper(value: Binding(get: { ex.targetMinutes }, set: {
                        store.setOverride(ex.id, dayID: dayID, cardioMinutes: $0)
                    }), in: 1...180) {
                        Text("Цель: \(ex.targetMinutes) мин").monospacedDigit()
                    }
                } else {
                    Stepper(value: Binding(get: { ex.sets }, set: { store.setOverride(ex.id, dayID: dayID, sets: $0) }), in: 1...10) {
                        Text("Подходы: \(ex.sets)").font(.system(size: 15))
                    }
                    Stepper(value: Binding(get: { ex.rest }, set: { store.setOverride(ex.id, dayID: dayID, rest: $0) }),
                            in: 15...600, step: 15) {
                        Text("Отдых: \(Fmt.clock(Double(ex.rest)))").font(.system(size: 15))
                    }
                    HStack {
                        Text("Повторы").font(.system(size: 15))
                        Spacer()
                        TextField("8–12", text: Binding(get: { ex.reps }, set: { store.setOverride(ex.id, dayID: dayID, reps: $0) }))
                            .multilineTextAlignment(.trailing)
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 110)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(theme.s2, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                Button {
                    techExercise = ex
                } label: {
                    Label("Техника выполнения", systemImage: "info.circle")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(theme.acc)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Библиотека

struct LibraryView: View {
    /// День, в который добавляем упражнения; nil — просто просмотр.
    let pickFor: String?
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var query = ""
    @State private var group: String?
    @State private var equip: String?
    @State private var techExercise: Exercise?

    private var items: [LibraryExercise] {
        let lib = store.library
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return lib.exercises
            .filter { group == nil || $0.group == group }
            .filter { equip == nil || $0.equip == equip }
            .filter { $0.matches(q) }
            .sorted {
                let a = lib.groups.firstIndex(of: $0.group) ?? 99, b = lib.groups.firstIndex(of: $1.group) ?? 99
                return a != b ? a < b : $0.name < $1.name
            }
    }

    var body: some View {
        let list = items
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8, pinnedViews: []) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(theme.mut)
                    TextField("Поиск: жим, бицепс, присед…", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(theme.mut) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(theme.s2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                chips(["Все"] + store.library.groups, selected: group ?? "Все") { group = $0 == "Все" ? nil : $0 }
                chips(["Любой снаряд"] + store.library.equip, selected: equip ?? "Любой снаряд") { equip = $0 == "Любой снаряд" ? nil : $0 }

                if let pickFor {
                    Text("Добавляем в «\(store.day(pickFor).title)» · \(store.day(pickFor).exercises.count) упр.")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(theme.mut)
                        .padding(.horizontal, 4)
                        .padding(.top, 4)
                }

                if list.isEmpty {
                    Text("Ничего не найдено").foregroundStyle(theme.mut).frame(maxWidth: .infinity).padding(30)
                }
                ForEach(list) { e in
                    row(e)
                }
                Text("Силовые упражнения: иллюстрации Everkinetic, CC BY-SA 3.0 (Wikimedia Commons)")
                    .font(.system(size: 11)).foregroundStyle(theme.mut).padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .foregroundStyle(theme.fg)
        .background(theme.bg.ignoresSafeArea())
        .navigationTitle(pickFor == nil ? "Библиотека" : "Добавить упражнения")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .scrollDismissesKeyboard(.immediately)
        .sheet(item: $techExercise) { ex in
            TechniqueSheet(exercise: ex)
                .environment(\.theme, theme)
                .preferredColorScheme(theme.isDark ? .dark : .light)
        }
    }

    private func chips(_ values: [String], selected: String, onTap: @escaping (String) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(values, id: \.self) { v in
                    let on = v == selected
                    Button { withAnimation(.easeInOut(duration: 0.15)) { onTap(v) } } label: {
                        Text(v)
                            .font(.system(size: 13, weight: on ? .bold : .medium))
                            .padding(.horizontal, 12)
                            .frame(height: 32)
                            .background(on ? theme.acc : theme.s1, in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? Color.clear : theme.line, lineWidth: 1))
                            .foregroundStyle(on ? theme.onAcc : theme.fg)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func row(_ e: LibraryExercise) -> some View {
        let added = pickFor.map { store.contains(e.id, dayID: $0) } ?? false
        return HStack(spacing: 12) {
            Button {
                techExercise = store.exercise(e.id) ?? Exercise(e)
            } label: {
                HStack(spacing: 12) {
                    ArtThumb(image: e.image)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(theme.fg)
                            .multilineTextAlignment(.leading)
                        Text("\(e.group) · \(e.equip) · \(Exercise(e).prescription)")
                            .font(.system(size: 12)).foregroundStyle(theme.mut)
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let pickFor {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        if added { store.removeExercise(e.id, from: pickFor) } else { store.addExercise(e.id, to: pickFor) }
                    }
                } label: {
                    Image(systemName: added ? "checkmark" : "plus")
                        .font(.system(size: 15, weight: .heavy))
                        .frame(width: 36, height: 36)
                        .background(added ? theme.acc : theme.s2, in: Circle())
                        .foregroundStyle(added ? theme.onAcc : theme.acc)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(added ? "Убрать из тренировки" : "Добавить в тренировку")
            } else {
                Image(systemName: "info.circle").foregroundStyle(theme.mut)
            }
        }
        .padding(10)
        .card(radius: 16)
    }
}