import SwiftUI
import UserNotifications

struct WristSettingsView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @AppStorage("wristControls") private var enabled = false
    @State private var testStatus = ""
    @State private var testing = false
    @State private var waitingPermission = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "applewatch.radiowaves.left.and.right").font(.largeTitle).foregroundStyle(theme.acc)
                Text("Телефон в кармане").font(.title.bold())
                Text("Отмечай подходы, управляй отдыхом и ставь занятие на паузу в уведомлениях. Отдельное приложение на часы не нужно.")
                    .foregroundStyle(theme.mut)
                Toggle("Управление уведомлениями", isOn: Binding(get: { enabled }, set: setEnabled))
                    .disabled(waitingPermission).padding().card(radius: 16)
                Text("Проверка связи").font(.headline)
                Text("1. В приложении Watch включи повтор уведомлений «Подхода». Надень и разблокируй часы.\n\n2. Нажми кнопку ниже и заблокируй iPhone.\n\n3. Раскрой уведомление и выбери «Проверить связь».")
                    .font(.subheadline).foregroundStyle(theme.mut)
                Button {
                    testing = true; store.probeResult = nil; store.notificationIssue = nil
                    Task { testStatus = await NotificationDelegate.shared.test(); testing = false }
                } label: { Label("Проверить через 10 секунд", systemImage: "bell.badge") }
                .buttonStyle(BigButtonStyle(bg: theme.acc, fg: theme.onAcc, height: 54, font: .headline))
                .disabled(testing || DemoSeed.screen != nil)
                if let issue = store.notificationIssue { Text(issue).font(.footnote).foregroundStyle(theme.stop) }
                if !testStatus.isEmpty || store.probeResult != nil {
                    Text(store.probeResult ?? testStatus).font(.subheadline).foregroundStyle(theme.acc)
                }
                Text("На тренировке").font(.headline)
                Text("После старта первого подхода заблокируй телефон. Карточка запланирована через 5 секунд. На каждом этапе приходит новая. Если пропустил её, выбери «Повторить уведомление» в меню тренировки. Кнопки меняют только занятие в «Подходе», не системную тренировку Apple. Название упражнения и вес могут быть видны на заблокированном экране.")
                    .font(.footnote).foregroundStyle(theme.mut)
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }.foregroundStyle(theme.fg).background(theme.bg.ignoresSafeArea()).tint(theme.acc)
            .navigationTitle("Уведомления на часах").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
    }

    private func setEnabled(_ on: Bool) {
        waitingPermission = true
        Task { @MainActor in
            defer { waitingPermission = false }
            store.notificationIssue = nil
            do {
                if on {
                    let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.sound,.alert,.badge])
                    if !allowed { store.notificationIssue = "Разреши уведомления в настройках iPhone."; return }
                }
                enabled = on
                store.resendControls()
                if !on, !store.isPaused, case .resting(_, let end) = store.phase {
                    store.effects.scheduleRestEnd(at: end, title: "Отдых окончен", body: store.nextSetText)
                }
            } catch { store.notificationIssue = error.localizedDescription }
        }
    }
}

struct SessionTools: View {
    let exercise: Exercise
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var picker = false
    @State private var search = ""

    var body: some View {
        HStack {
            if let key = store.currentItems.first(where: { $0.exerciseID == exercise.id })?.block {
                let size = store.currentItems.filter { $0.block == key }.count
                if size > 1 { Text(size == 2 ? "Суперсет" : "Круг · \(size)").foregroundStyle(theme.rest) }
            }
            Button { store.extraSet(exercise.id) } label: { Label("Подход", systemImage: "plus.circle") }
                .disabled(exercise.sets >= 30)
            Spacer()
            if !store.isWorking && !store.isResting && store.doneCount(exercise.id) == 0 {
                Button { search = ""; picker = true } label: { Label("Заменить", systemImage: "arrow.left.arrow.right") }
            }
        }.font(.subheadline.weight(.semibold)).foregroundStyle(theme.acc).buttonStyle(.plain)
            .sheet(isPresented: $picker) {
                NavigationStack {
                    List {
                        Section {
                            ForEach(store.library.exercises.filter { item in
                                !store.currentItems.contains { $0.exerciseID == item.id } &&
                                (search.isEmpty || item.name.localizedCaseInsensitiveContains(search))
                            }) { item in
                                Button {
                                    store.swapExercise(exercise.id, with: item.id); picker = false
                                } label: {
                                    HStack {
                                        ArtThumb(image: item.image)
                                        VStack(alignment: .leading) {
                                            Text(item.name).foregroundStyle(theme.fg)
                                            Text(item.group).font(.caption).foregroundStyle(theme.mut)
                                        }
                                    }
                                }.listRowBackground(theme.s1)
                            }
                        } header: { Text("Только сегодня · вместо «\(exercise.name)»") }
                    }.scrollContentBackground(.hidden).background(theme.bg).searchable(text: $search, prompt: "Упражнение")
                        .navigationTitle("Замена").navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { picker = false } } }
                }.tint(theme.acc)
            }
    }
}

struct RoundEditor: View {
    let dayID: String
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme
    @State private var selection: Set<String> = []
    var body: some View {
        let items = store.plan.days.first(where: { $0.id == dayID })?.items ?? []
        let keys = items.compactMap(\.block).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        List {
            Section {
                ForEach(items) { item in
                    Button {
                        if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
                    } label: {
                        HStack {
                            Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle").foregroundStyle(theme.acc)
                            Text(store.library.get(item.id)?.name ?? item.id).foregroundStyle(theme.fg)
                            Spacer()
                            if let key = item.block, let n = keys.firstIndex(of: key) {
                                Text("№\(n+1)").font(.caption.bold()).foregroundStyle(theme.rest)
                            }
                        }
                    }.listRowBackground(theme.s1)
                }
            } header: { Text("Выбери два упражнения для суперсета или больше для круга") }
            footer: { Text("Сначала по одному подходу каждого упражнения в порядке плана, затем следующий круг. Автоотдых — между кругами. Повторное объединение переносит выбранные упражнения в новую группу.") }
            Section {
                Button(selection.count > 2 ? "Объединить в круг" : "Создать суперсет") {
                    store.groupExercises(dayID: dayID, ids: Array(selection)); selection.removeAll()
                }.disabled(selection.count < 2).listRowBackground(theme.s1)
                if !keys.isEmpty {
                    Button("Разъединить все группы", role: .destructive) {
                        store.groupExercises(dayID: dayID, ids: []); selection.removeAll()
                    }.listRowBackground(theme.s1)
                }
            }
        }.scrollContentBackground(.hidden).background(theme.bg).tint(theme.acc)
            .navigationTitle("Суперсеты и круги").navigationBarTitleDisplayMode(.inline).toolbar(.visible, for: .navigationBar)
    }
}
