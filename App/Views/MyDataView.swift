import PhotosUI
import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers
import UIKit

private struct FriendPlan: Transferable {
    let plan: Plan
    let custom: [LibraryExercise]
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { (item: FriendPlan) in
            try ClubData.exportProgram(plan: item.plan, custom: item.custom, includePhotos: false)
        }.suggestedFileName("Подход-программа.json")
    }
}

struct MyDataView: View {
    @Environment(WorkoutStore.self) private var store
    @Environment(\.theme) private var theme

    @State private var showBodyEditor = false
    @State private var editingEntry: BodyEntry?
    @State private var showExerciseEditor = false
    @State private var pendingDeleteEntry: BodyEntry?
    @State private var pendingDeleteExercise: LibraryExercise?
    @State private var importKind: ImportKind?
    @State private var showingImporter = false
    @State private var pendingRestore: PersistedState?
    @State private var pendingProgram: PersistedState?
    @State private var showRestoreConfirmation = false
    @State private var showProgramConfirmation = false
    @State private var showProgramExportChoices = false
    @State private var fileToExport: ClubDataFile?
    @State private var exportFilename = "Подход"
    @State private var showExporter = false
    @State private var message: String?

    private enum ImportKind {
        case backup, program
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Вес и замеры")
                bodyDiary

                SectionTitle("Свои упражнения")
                customExercises

                SectionTitle("Резервная копия и обмен")
                transfer

                Text("Резервная копия содержит программу, историю, дневник замеров и свои упражнения. Незавершённая тренировка в неё намеренно не входит. При обмене программой история, «Здоровье» и замеры не передаются.")
                    .font(.system(size: 12))
                    .foregroundStyle(theme.mut)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 28)
        }
        .background(theme.bg.ignoresSafeArea())
        .foregroundStyle(theme.fg)
        .navigationTitle("Мои данные")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .sheet(isPresented: $showBodyEditor) {
            BodyEntryEditor(entry: editingEntry) { entry in
                store.mutate { state in
                    state.measurements = ClubData.upserting(entry, into: state.measurements)
                }
                editingEntry = nil
            }
            .environment(\.theme, theme)
            .preferredColorScheme(theme.isDark ? .dark : .light)
        }
        .sheet(isPresented: $showExerciseEditor) {
            CustomExerciseEditor(library: store.baseLibrary, atlas: .bundled) { exercise in
                store.mutate { $0.custom.append(exercise) }
            }
            .environment(\.theme, theme)
            .preferredColorScheme(theme.isDark ? .dark : .light)
        }
        .fileImporter(isPresented: $showingImporter,
                      allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            defer { importKind = nil }
            switch result {
            case .success(let urls):
                guard let url = urls.first, let kind = importKind else { return }
                importFile(url, as: kind)
            case .failure(let error):
                show(error)
            }
        }
        .fileExporter(isPresented: $showExporter, document: fileToExport, contentType: .json,
                      defaultFilename: exportFilename) { result in
            if case .failure(let error) = result { show(error) }
            fileToExport = nil
        }
        .alert("Восстановить резервную копию?", isPresented: $showRestoreConfirmation) {
            Button("Восстановить", role: .destructive) { restorePendingBackup() }
            Button("Отмена", role: .cancel) { pendingRestore = nil }
        } message: {
            Text("Текущие программу, историю, замеры и свои упражнения заменят данные из файла. Незавершённая тренировка не восстанавливается.")
        }
        .alert("Заменить программу?", isPresented: $showProgramConfirmation) {
            Button("Заменить", role: .destructive) { restorePendingProgram() }
            Button("Отмена", role: .cancel) { pendingProgram = nil }
        } message: {
            Text("Заменится только программа. История, «Здоровье», замеры и свои упражнения сохранятся; новые упражнения из файла будут добавлены.")
        }
        .alert("Экспорт программы", isPresented: $showProgramExportChoices) {
            Button("Без фото упражнений") { exportProgram(includePhotos: false) }
            Button("Включить фото упражнений") { exportProgram(includePhotos: true) }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("История, данные «Здоровья» и замеры в этот файл не попадут. Личные фотографии упражнений по умолчанию исключены; включай их только с явного согласия людей на фото.")
        }
        .alert("Не удалось выполнить действие", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: {
            Text(message ?? "")
        }
        .confirmationDialog("Удалить запись?", isPresented: Binding(get: { pendingDeleteEntry != nil }, set: { if !$0 { pendingDeleteEntry = nil } }), titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                guard let entry = pendingDeleteEntry else { return }
                store.mutate { $0.measurements.removeAll { $0.id == entry.id } }
                pendingDeleteEntry = nil
            }
        }
        .confirmationDialog("Удалить своё упражнение?", isPresented: Binding(get: { pendingDeleteExercise != nil }, set: { if !$0 { pendingDeleteExercise = nil } }), titleVisibility: .visible) {
            Button("Удалить", role: .destructive) {
                guard let exercise = pendingDeleteExercise, !isUsedInPlan(exercise) else { return }
                store.mutate { $0.custom.removeAll { $0.id == exercise.id } }
                pendingDeleteExercise = nil
            }
        } message: {
            Text("Его нельзя будет вернуть из приложения без резервной копии.")
        }
    }

    private var bodyDiary: some View {
        let entries = store.state.measurements.sorted { $0.date > $1.date }
        return VStack(spacing: 0) {
            if entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "scalemass")
                        .font(.system(size: 30))
                        .foregroundStyle(theme.mut)
                    Text("Пока нет записей")
                        .font(.system(size: 16, weight: .semibold))
                    Text("Добавляй вес и обхваты по датам, чтобы видеть динамику.")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.mut)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(22)
            } else {
                ForEach(entries) { entry in
                    Button {
                        editingEntry = entry
                        showBodyEditor = true
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(Fmt.date(entry.date, "d MMMM yyyy"))
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(theme.fg)
                                Text(measurementSummary(entry))
                                    .font(.system(size: 13))
                                    .foregroundStyle(theme.mut)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Button {
                                pendingDeleteEntry = entry
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(theme.mut)
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.plain)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(theme.mut)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if entry.id != entries.last?.id { divider }
                }
            }
            divider
            Button {
                editingEntry = nil
                showBodyEditor = true
            } label: {
                Label("Добавить запись", systemImage: "plus.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.acc)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
            }
            .buttonStyle(.plain)
        }
        .card(radius: 16)
    }

    private var customExercises: some View {
        let exercises = store.state.custom.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return VStack(spacing: 0) {
            if exercises.isEmpty {
                Text("Создай упражнение и добавь фотографию из медиатеки. Его основная мышца выбирается из атласа.")
                    .font(.system(size: 13))
                    .foregroundStyle(theme.mut)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            } else {
                ForEach(exercises) { exercise in
                    HStack(spacing: 10) {
                        StoredPhotoThumb(image: exercise.image)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exercise.name)
                                .font(.system(size: 15, weight: .semibold))
                                .lineLimit(1)
                            Text("\(exercise.group) · \(exercise.sets) × \(exercise.reps)")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.mut)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        if isUsedInPlan(exercise) {
                            Text("используется")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(theme.mut)
                        } else {
                            Button {
                                pendingDeleteExercise = exercise
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(theme.mut)
                                    .frame(width: 34, height: 34)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    if exercise.id != exercises.last?.id { divider }
                }
            }
            divider
            Button { showExerciseEditor = true } label: {
                Label("Создать упражнение", systemImage: "plus.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.acc)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 13)
            }
            .buttonStyle(.plain)
        }
        .card(radius: 16)
    }

    private var transfer: some View {
        VStack(spacing: 0) {
            transferRow("Экспортировать все данные", detail: "Резервная копия", image: "externaldrive.badge.plus") {
                exportBackup()
            }
            divider
            transferRow("Восстановить все данные", detail: "Заменяет текущие", image: "externaldrive.badge.person.crop") {
                beginImport(.backup)
            }
            divider
            ShareLink(item: FriendPlan(plan: store.plan, custom: store.state.custom),
                      preview: SharePreview("Программа тренировок")) {
                Label("Поделиться программой без фото", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14).foregroundStyle(theme.acc)
            }
            divider
            transferRow("Экспортировать программу", detail: "Сохранить в Файлы", image: "doc.badge.plus") {
                showProgramExportChoices = true
            }
            divider
            transferRow("Импортировать программу", detail: "История сохранится", image: "square.and.arrow.down") {
                beginImport(.program)
            }
        }
        .card(radius: 16)
    }

    private var divider: some View {
        Rectangle().fill(theme.line).frame(height: 1).padding(.leading, 14)
    }

    private func transferRow(_ title: String, detail: String, image: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: image)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(theme.acc)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(theme.fg)
                    Text(detail).font(.system(size: 12)).foregroundStyle(theme.mut)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.mut)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func measurementSummary(_ entry: BodyEntry) -> String {
        var parts: [String] = []
        if let value = entry.weight { parts.append("\(Fmt.weight(value)) кг") }
        if let value = entry.waist { parts.append("талия \(Fmt.weight(value))") }
        if let value = entry.chest { parts.append("грудь \(Fmt.weight(value))") }
        if let value = entry.hips { parts.append("бёдра \(Fmt.weight(value))") }
        if let value = entry.arm { parts.append("рука \(Fmt.weight(value))") }
        if let value = entry.thigh { parts.append("бедро \(Fmt.weight(value))") }
        if let value = entry.bodyFat { parts.append("жир \(Fmt.weight(value))%") }
        if !entry.note.isEmpty { parts.append(entry.note) }
        return parts.isEmpty ? "Без измерений" : parts.joined(separator: " · ")
    }

    private func isUsedInPlan(_ exercise: LibraryExercise) -> Bool {
        store.plan.days.contains { $0.items.contains { $0.exerciseID == exercise.id } }
            || store.currentItems.contains { $0.exerciseID == exercise.id }
            || store.history.contains { $0.logs[exercise.id] != nil }
    }

    private func guardNoActiveWorkout(_ action: () -> Void) {
        guard store.active == nil else {
            message = ClubData.ValidationError.activeWorkout.localizedDescription
            return
        }
        action()
    }

    private func beginImport(_ kind: ImportKind) {
        guardNoActiveWorkout { importKind = kind; showingImporter = true }
    }

    private func exportBackup() {
        do {
            let data = try ClubData.exportBackup(from: store.state)
            fileToExport = ClubDataFile(data: data)
            exportFilename = "Подход-резервная-копия"
            showExporter = true
        } catch {
            show(error)
        }
    }

    private func exportProgram(includePhotos: Bool) {
        do {
            let data = try ClubData.exportProgram(plan: store.plan, custom: store.state.custom, includePhotos: includePhotos)
            fileToExport = ClubDataFile(data: data)
            exportFilename = "Подход-программа"
            showExporter = true
        } catch {
            show(error)
        }
    }

    private func importFile(_ url: URL, as kind: ImportKind) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let limit = kind == .backup ? ClubData.maxBackupBytes : ClubData.maxProgramBytes
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: limit + 1) ?? Data()
            switch kind {
            case .backup:
                pendingRestore = try ClubData.importBackup(data, baseLibrary: store.baseLibrary)
                showRestoreConfirmation = true
            case .program:
                pendingProgram = try ClubData.importProgram(data, into: store.state, baseLibrary: store.baseLibrary)
                showProgramConfirmation = true
            }
        } catch {
            show(error)
        }
    }

    private func restorePendingBackup() {
        guard store.active == nil, let data = pendingRestore else { return }
        do {
            try store.replaceData(data)
            pendingRestore = nil
        } catch {
            show(error)
        }
    }

    private func restorePendingProgram() {
        guard store.active == nil, let data = pendingProgram else { return }
        do {
            try store.replaceData(data)
            pendingProgram = nil
        } catch {
            show(error)
        }
    }

    private func show(_ error: Error) {
        message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

private struct BodyEntryEditor: View {
    let entry: BodyEntry?
    let onSave: (BodyEntry) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    @State private var date = Date()
    @State private var weight = ""
    @State private var waist = ""
    @State private var chest = ""
    @State private var hips = ""
    @State private var arm = ""
    @State private var thigh = ""
    @State private var bodyFat = ""
    @State private var note = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Дата") {
                    DatePicker("День измерения", selection: $date, displayedComponents: .date)
                }
                Section("Измерения") {
                    numberField("Вес", value: $weight, unit: "кг")
                    numberField("Талия", value: $waist, unit: "см")
                    numberField("Грудь", value: $chest, unit: "см")
                    numberField("Бёдра", value: $hips, unit: "см")
                    numberField("Рука", value: $arm, unit: "см")
                    numberField("Бедро", value: $thigh, unit: "см")
                    numberField("Процент жира", value: $bodyFat, unit: "%")
                }
                Section("Заметка") {
                    TextField("Например: после сна", text: $note, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg.ignoresSafeArea())
            .foregroundStyle(theme.fg)
            .tint(theme.acc)
            .navigationTitle(entry == nil ? "Новая запись" : "Измерения")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Сохранить") { save() }.fontWeight(.semibold) }
            }
            .onAppear(perform: load)
            .alert("Проверь запись", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
    }

    private func numberField(_ title: String, value: Binding<String>, unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("—", text: value)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 88)
            Text(unit).foregroundStyle(theme.mut)
        }
    }

    private func load() {
        guard let entry else { return }
        date = entry.date
        weight = entry.weight.map(Fmt.weight) ?? ""
        waist = entry.waist.map(Fmt.weight) ?? ""
        chest = entry.chest.map(Fmt.weight) ?? ""
        hips = entry.hips.map(Fmt.weight) ?? ""
        arm = entry.arm.map(Fmt.weight) ?? ""
        thigh = entry.thigh.map(Fmt.weight) ?? ""
        bodyFat = entry.bodyFat.map(Fmt.weight) ?? ""
        note = entry.note
    }

    private func value(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Double(trimmed.replacingOccurrences(of: ",", with: ".")) ?? .nan
    }

    private func save() {
        do {
            let saved = try BodyEntry(id: entry?.id ?? UUID(), date: date, weight: value(weight), waist: value(waist),
                                      chest: value(chest), hips: value(hips), arm: value(arm), thigh: value(thigh),
                                      bodyFat: value(bodyFat), note: note)
            onSave(saved)
            dismiss()
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct CustomExerciseEditor: View {
    let library: ExerciseLibrary
    let atlas: MuscleAtlas
    let onSave: (LibraryExercise) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme

    @State private var name = ""
    @State private var group = ""
    @State private var equip = ""
    @State private var primary = ""
    @State private var sets = 3
    @State private var reps = "8–12"
    @State private var rest = 90
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var isLoadingPhoto = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Упражнение") {
                    TextField("Название", text: $name)
                    Picker("Группа", selection: $group) {
                        ForEach(library.groups.filter { $0 != "Кардио" }, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Снаряд", selection: $equip) {
                        ForEach(library.equip, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("Основная мышца", selection: $primary) {
                        ForEach(atlas.muscles) { muscle in
                            Text(muscle.name).tag(muscle.key)
                        }
                    }
                }
                Section("Нагрузка") {
                    Stepper("Подходы: \(sets)", value: $sets, in: 1...10)
                    TextField("Повторы", text: $reps)
                    Stepper("Отдых: \(Fmt.clock(Double(rest)))", value: $rest, in: 15...600, step: 15)
                }
                Section("Фотография") {
                    PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
                        HStack {
                            Label(photoData == nil ? "Выбрать фото" : "Заменить фото", systemImage: "photo.on.rectangle")
                            Spacer()
                            if isLoadingPhoto { ProgressView() }
                        }
                    }
                    if let photoData {
                        VStack(alignment: .leading, spacing: 8) {
                            ImportedPhotoPreview(data: photoData)
                                .frame(height: 180)
                            Text("Фото будет уменьшено и сохранено как JPEG до 1 МБ.")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.mut)
                        }
                    } else {
                        Text("Фотография обязательна для нового упражнения.")
                            .font(.system(size: 12))
                            .foregroundStyle(theme.mut)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(theme.bg.ignoresSafeArea())
            .foregroundStyle(theme.fg)
            .tint(theme.acc)
            .navigationTitle("Своё упражнение")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Создать") { save() }.fontWeight(.semibold).disabled(isLoadingPhoto) }
            }
            .onAppear {
                if group.isEmpty { group = library.groups.first ?? "" }
                if equip.isEmpty { equip = library.equip.first ?? "" }
                if primary.isEmpty { primary = atlas.muscles.first?.key ?? "" }
            }
            .onChange(of: selectedPhoto) { _, item in
                loadPhoto(item)
            }
            .alert("Не удалось создать упражнение", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        photoData = nil
        isLoadingPhoto = true
        Task {
            defer { if selectedPhoto == item { isLoadingPhoto = false } }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw ClubData.ValidationError.invalidPhoto
                }
                guard selectedPhoto == item else { return }
                guard data.count <= ClubData.maxPhotoInputBytes else { throw ClubData.ValidationError.photoTooLarge }
                photoData = data
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
        }
    }

    private func save() {
        do {
            guard let photoData else { throw ClubData.ValidationError.invalidPhoto }
            let exercise = try ClubData.makeCustomExercise(name: name, group: group, equip: equip, primary: primary,
                                                           secondary: [], sets: sets, reps: reps, rest: rest,
                                                           photoData: photoData, atlas: atlas)
            onSave(exercise)
            dismiss()
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

private struct StoredPhotoThumb: View {
    let image: String
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if let data = try? ClubData.photoData(from: image), let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(theme.mut)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 54, height: 48)
        .background(theme.s2, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct ImportedPhotoPreview: View {
    let data: Data
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                ContentUnavailableView("Фото не читается", systemImage: "exclamationmark.triangle")
            }
        }
        .frame(maxWidth: .infinity)
        .background(theme.s2, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ClubDataFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw ClubData.ValidationError.unsupportedFile }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
