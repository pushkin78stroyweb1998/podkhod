import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Одна запись дневника тела. Все измерения привязаны к началу календарного дня,
/// поэтому повторное сохранение за ту же дату безопасно заменяет существующую запись.
struct BodyEntry: Codable, Identifiable, Hashable {
    var id: UUID
    var date: Date
    var weight: Double?
    var waist: Double?
    var chest: Double?
    var hips: Double?
    var arm: Double?
    var thigh: Double?
    var bodyFat: Double?
    var note: String

    init(id: UUID = UUID(), date: Date, weight: Double?, waist: Double?, chest: Double?, hips: Double?,
         arm: Double?, thigh: Double?, bodyFat: Double?, note: String) throws {
        self.id = id
        self.date = Calendar.current.startOfDay(for: date)
        self.weight = weight
        self.waist = waist
        self.chest = chest
        self.hips = hips
        self.arm = arm
        self.thigh = thigh
        self.bodyFat = bodyFat
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        try validate()
    }

    var hasMeasurements: Bool {
        [weight, waist, chest, hips, arm, thigh, bodyFat].contains { $0 != nil }
    }

    func validate() throws {
        guard hasMeasurements else { throw ClubData.ValidationError.emptyBodyEntry }
        try ClubData.validate(weight, named: "Вес", range: 20...500)
        try ClubData.validate(waist, named: "Талия", range: 20...300)
        try ClubData.validate(chest, named: "Грудь", range: 20...300)
        try ClubData.validate(hips, named: "Бёдра", range: 20...300)
        try ClubData.validate(arm, named: "Рука", range: 10...150)
        try ClubData.validate(thigh, named: "Бедро", range: 15...200)
        try ClubData.validate(bodyFat, named: "Жир", range: 1...80)
        guard note.count <= ClubData.maxNoteLength else { throw ClubData.ValidationError.noteTooLong }
    }
}

/// Контракты резервного копирования, обмена программой и пользовательских упражнений.
enum ClubData {
    static let photoPrefix = "photo:"
    static let maxPhotoBytes = 1_000_000
    static let maxPhotoInputBytes = 25_000_000
    static let maxBackupBytes = 50_000_000
    static let maxProgramBytes = 25_000_000
    static let maxImageSide = 1_600.0
    static let maxNoteLength = 500
    private static let formatVersion = 1

    enum ValidationError: LocalizedError, Equatable {
        case emptyBodyEntry
        case invalidMeasurement(String)
        case noteTooLong
        case invalidExerciseName
        case invalidExerciseParameters
        case unknownMuscle
        case invalidCustomExerciseID
        case invalidPhoto
        case photoTooLarge
        case unsupportedFile
        case unsupportedVersion
        case fileTooLarge
        case activeWorkout
        case invalidProgram
        case duplicatePlanDay
        case duplicateExerciseInDay
        case unknownExercise(String)

        var errorDescription: String? {
            switch self {
            case .emptyBodyEntry: return "Укажи хотя бы одно измерение."
            case .invalidMeasurement(let name): return "Проверь значение «\(name)»."
            case .noteTooLong: return "Заметка не должна быть длиннее \(ClubData.maxNoteLength) символов."
            case .invalidExerciseName: return "Название упражнения должно содержать от 2 до 80 символов."
            case .invalidExerciseParameters: return "Проверь подходы, повторы или отдых упражнения."
            case .unknownMuscle: return "Выбери мышцу из атласа."
            case .invalidCustomExerciseID: return "Идентификатор пользовательского упражнения повреждён."
            case .invalidPhoto: return "Файл не является корректной фотографией JPEG."
            case .photoTooLarge: return "Фотография слишком большая даже после сжатия."
            case .unsupportedFile: return "Это не файл резервной копии или программы «Подхода»."
            case .unsupportedVersion: return "Этот файл создан более новой версией приложения."
            case .fileTooLarge: return "Файл слишком большой для безопасного импорта."
            case .activeWorkout: return "Сначала заверши или сбрось текущую тренировку."
            case .invalidProgram: return "В программе нет корректных тренировочных дней."
            case .duplicatePlanDay: return "В программе повторяются идентификаторы тренировочных дней."
            case .duplicateExerciseInDay: return "В одном тренировочном дне упражнение повторяется."
            case .unknownExercise(let id): return "В программе используется неизвестное упражнение: \(id)."
            }
        }
    }

    struct DataBackup: Codable {
        let kind: String
        let version: Int
        let exportedAt: Date
        let state: PersistedState

        init(exportedAt: Date = Date(), state: PersistedState) {
            kind = "podkhod.data-backup"
            version = ClubData.formatVersion
            self.exportedAt = exportedAt
            self.state = state
        }
    }

    struct ProgramPackage: Codable {
        let kind: String
        let version: Int
        let exportedAt: Date
        let plan: Plan
        let custom: [LibraryExercise]

        init(exportedAt: Date = Date(), plan: Plan, custom: [LibraryExercise]) {
            kind = "podkhod.program"
            version = ClubData.formatVersion
            self.exportedAt = exportedAt
            self.plan = plan
            self.custom = custom
        }
    }

    // MARK: - Body diary

    static func upserting(_ entry: BodyEntry, into entries: [BodyEntry]) -> [BodyEntry] {
        let day = Calendar.current.startOfDay(for: entry.date)
        var result = entries.filter { $0.id != entry.id && !Calendar.current.isDate($0.date, inSameDayAs: day) }
        result.append(entry)
        return result.sorted { $0.date > $1.date }
    }

    // MARK: - Custom exercise photos

    static func makeCustomExercise(name: String, group: String, equip: String, primary: String, secondary: [String],
                                   sets: Int, reps: String, rest: Int, photoData: Data,
                                   atlas: MuscleAtlas) throws -> LibraryExercise {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReps = reps.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (2...80).contains(trimmedName.count) else { throw ValidationError.invalidExerciseName }
        guard !group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !equip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (1...10).contains(sets), !trimmedReps.isEmpty, trimmedReps.count <= 40,
              (15...600).contains(rest) else { throw ValidationError.invalidExerciseParameters }
        guard atlas.info(primary) != nil else { throw ValidationError.unknownMuscle }

        let uniqueSecondary = Array(Set(secondary.filter { $0 != primary })).sorted()
        guard uniqueSecondary.allSatisfy({ atlas.info($0) != nil }) else { throw ValidationError.unknownMuscle }
        let muscles = ([primary] + uniqueSecondary).compactMap { atlas.info($0)?.name }.joined(separator: ", ")

        return LibraryExercise(
            id: "user-" + UUID().uuidString.lowercased(),
            name: trimmedName,
            group: group,
            equip: equip,
            muscles: muscles,
            equipment: equip,
            sets: sets,
            reps: trimmedReps,
            rest: rest,
            technique: [
                "Подбери вес, при котором техника остаётся устойчивой.",
                "Двигайся плавно, без рывков и боли.",
                "Остановись, если появляется острая боль или головокружение."
            ],
            note: "Пользовательское упражнение",
            image: try makePhotoImage(from: photoData),
            primary: [primary],
            secondary: uniqueSecondary
        )
    }

    /// Сжимает изображение до JPEG с ограничением по стороне и размеру JSON-хранилища.
    static func makePhotoImage(from data: Data) throws -> String {
#if canImport(UIKit)
        guard !data.isEmpty, data.count <= maxPhotoInputBytes, let source = UIImage(data: data) else {
            throw data.count > maxPhotoInputBytes ? ValidationError.photoTooLarge : ValidationError.invalidPhoto
        }

        let sourceSize = source.size
        guard sourceSize.width > 0, sourceSize.height > 0 else { throw ValidationError.invalidPhoto }
        let scale = min(1, CGFloat(maxImageSide) / max(sourceSize.width, sourceSize.height))
        let target = CGSize(width: max(1, (sourceSize.width * scale).rounded()),
                            height: max(1, (sourceSize.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        let image = renderer.image { _ in source.draw(in: CGRect(origin: .zero, size: target)) }

        for quality in stride(from: CGFloat(0.82), through: CGFloat(0.25), by: -0.08) {
            guard let jpeg = image.jpegData(compressionQuality: quality) else { continue }
            if jpeg.count <= maxPhotoBytes {
                return photoPrefix + jpeg.base64EncodedString()
            }
        }
        throw ValidationError.photoTooLarge
#else
        guard !data.isEmpty, data.count <= maxPhotoBytes, isJPEG(data) else {
            throw data.count > maxPhotoBytes ? ValidationError.photoTooLarge : ValidationError.invalidPhoto
        }
        return photoPrefix + data.base64EncodedString()
#endif
    }

    static func photoData(from image: String) throws -> Data {
        guard image.hasPrefix(photoPrefix) else { throw ValidationError.invalidPhoto }
        let encoded = String(image.dropFirst(photoPrefix.count))
        guard !encoded.isEmpty, encoded.utf8.count <= maxPhotoBytes * 2,
              let data = Data(base64Encoded: encoded), data.count <= maxPhotoBytes,
              isJPEG(data) else { throw ValidationError.invalidPhoto }
        return data
    }

    // MARK: - Full data backup

    /// Active session is deliberately omitted: an unfinished workout is not a portable backup.
    static func exportBackup(from state: PersistedState, now: Date = Date()) throws -> Data {
        var copy = state
        copy.active = nil
        try validate(state: copy, baseLibrary: nil)
        let bytes = try encode(DataBackup(exportedAt: now, state: copy))
        try validateInputSize(bytes, maximum: maxBackupBytes)
        return bytes
    }

    static func importBackup(_ data: Data, baseLibrary: ExerciseLibrary? = nil) throws -> PersistedState {
        try validateInputSize(data, maximum: maxBackupBytes)
        let backup = try decode(DataBackup.self, from: data)
        guard backup.kind == "podkhod.data-backup" else { throw ValidationError.unsupportedFile }
        guard backup.version <= formatVersion else { throw ValidationError.unsupportedVersion }
        guard backup.version == formatVersion else { throw ValidationError.unsupportedFile }
        guard backup.state.active == nil else { throw ValidationError.activeWorkout }
        try validate(state: backup.state, baseLibrary: baseLibrary)
        return backup.state
    }

    // MARK: - Program exchange

    /// Program exports never contain history, HealthKit values, measurements or an active session.
    /// User photographs are omitted unless the caller has collected explicit consent.
    static func exportProgram(plan: Plan, custom: [LibraryExercise], includePhotos: Bool, now: Date = Date()) throws -> Data {
        try validate(plan: plan, library: nil)
        let referenced = Set(plan.days.flatMap(\.items).map(\.exerciseID))
        let selected = try custom.filter { referenced.contains($0.id) }.map { exercise -> LibraryExercise in
            try validate(customExercise: exercise, allowsMissingPhoto: true)
            return includePhotos ? exercise : exerciseWithoutPhoto(exercise)
        }
        let bytes = try encode(ProgramPackage(exportedAt: now, plan: plan, custom: selected))
        try validateInputSize(bytes, maximum: maxProgramBytes)
        return bytes
    }

    static func decodeProgram(_ data: Data, baseLibrary: ExerciseLibrary) throws -> ProgramPackage {
        try validateInputSize(data, maximum: maxProgramBytes)
        let package = try decode(ProgramPackage.self, from: data)
        guard package.kind == "podkhod.program" else { throw ValidationError.unsupportedFile }
        guard package.version <= formatVersion else { throw ValidationError.unsupportedVersion }
        guard package.version == formatVersion else { throw ValidationError.unsupportedFile }
        let referenced = Set(package.plan.days.flatMap(\.items).map(\.exerciseID))
        guard package.custom.count <= 200, package.custom.allSatisfy({ referenced.contains($0.id) }),
              Set(package.custom.map(\.id)).count == package.custom.count else { throw ValidationError.invalidProgram }
        try package.custom.forEach { try validate(customExercise: $0, allowsMissingPhoto: true) }
        try validate(plan: package.plan, library: combinedLibrary(baseLibrary: baseLibrary, custom: package.custom))
        return package
    }

    /// Replaces only the program and adds friend exercises. Personal history, body diary and existing
    /// exercises are retained. The screen must call this only when no workout is active.
    static func importProgram(_ data: Data, into current: PersistedState, baseLibrary: ExerciseLibrary) throws -> PersistedState {
        guard current.active == nil else { throw ValidationError.activeWorkout }
        let package = try decodeProgram(data, baseLibrary: baseLibrary)
        var result = current
        var allCustom = current.custom
        var remap: [String: String] = [:]

        for incoming in package.custom {
            if let existing = allCustom.first(where: { $0.id == incoming.id }) {
                if existing != incoming {
                    let replacement = exerciseCopy(incoming, id: "user-" + UUID().uuidString.lowercased())
                    remap[incoming.id] = replacement.id
                    allCustom.append(replacement)
                }
            } else {
                allCustom.append(incoming)
            }
        }

        var importedPlan = package.plan
        for dayIndex in importedPlan.days.indices {
            for itemIndex in importedPlan.days[dayIndex].items.indices {
                let oldID = importedPlan.days[dayIndex].items[itemIndex].exerciseID
                if let newID = remap[oldID] { importedPlan.days[dayIndex].items[itemIndex].exerciseID = newID }
            }
        }
        try validate(plan: importedPlan, library: combinedLibrary(baseLibrary: baseLibrary, custom: allCustom))
        result.plan = importedPlan
        result.custom = allCustom
        try validate(state: result, baseLibrary: baseLibrary)
        return result
    }

    // MARK: - Validation

    static func validate(state: PersistedState, baseLibrary: ExerciseLibrary?) throws {
        guard state.custom.count <= 200, state.measurements.count <= 10_000, state.history.count <= 10_000 else {
            throw ValidationError.invalidProgram
        }
        guard Set(state.custom.map(\.id)).count == state.custom.count,
              Set(state.measurements.map(\.id)).count == state.measurements.count,
              Set(state.history.map(\.id)).count == state.history.count else { throw ValidationError.invalidProgram }
        for record in state.history {
            for (id, rows) in record.logs {
                if let kind = CardioKind(rawValue: id) {
                    guard rows.allSatisfy({ $0.weight.isEmpty && $0.reps.isEmpty && $0.cardio?.valid(for: kind) != false }) else {
                        throw ValidationError.invalidProgram
                    }
                } else if rows.contains(where: { $0.cardio != nil }) { throw ValidationError.invalidProgram }
            }
            let health = record.health
            let metrics = [health?.avgHeartRate, health?.minHeartRate, health?.maxHeartRate, health?.activeCalories, health?.watchDuration]
            guard (0...31536000).contains(record.duration), (0...31536000).contains(record.restTotal),
                  (0...100000).contains(record.plannedSets), abs(record.date.timeIntervalSince1970) < 1e11,
                  abs(record.end.timeIntervalSince1970) < 1e11,
                  metrics.compactMap({ $0 }).allSatisfy({ (0...1e9).contains($0) }),
                  record.prs.allSatisfy({ (0...10000).contains($0.weight) && (0...10000).contains($0.previous ?? 0) }),
                  record.logs.values.allSatisfy({ rows in rows.allSatisfy { (0...31536000).contains($0.duration ?? 0) } })
            else { throw ValidationError.invalidProgram }
        }
        try state.measurements.forEach { try $0.validate() }
        try state.custom.forEach { try validate(customExercise: $0, allowsMissingPhoto: true) }
        if let plan = state.plan {
            let library = baseLibrary.map { combinedLibrary(baseLibrary: $0, custom: state.custom) }
            try validate(plan: plan, library: library)
        }
    }

    static func validate(plan: Plan, library: ExerciseLibrary?) throws {
        guard !plan.days.isEmpty, plan.days.count <= 50 else { throw ValidationError.invalidProgram }
        guard Set(plan.days.map(\.id)).count == plan.days.count else { throw ValidationError.duplicatePlanDay }
        for day in plan.days {
            let title = day.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.count <= 80, day.items.count <= 100 else { throw ValidationError.invalidProgram }
            guard Set(day.items.map(\.exerciseID)).count == day.items.count else { throw ValidationError.duplicateExerciseInDay }
            for item in day.items {
                if let minutes = item.cardioMinutes, CardioKind(rawValue: item.exerciseID) == nil || !(1...180).contains(minutes) {
                    throw ValidationError.invalidExerciseParameters
                }
                guard (1...10).contains(item.sets), !item.reps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      item.reps.count <= 40, (15...600).contains(item.rest), (item.block?.count ?? 0) <= 40 else {
                    throw ValidationError.invalidExerciseParameters
                }
                if let library, library.get(item.exerciseID) == nil { throw ValidationError.unknownExercise(item.exerciseID) }
            }
        }
    }

    static func validate(_ value: Double?, named: String, range: ClosedRange<Double>) throws {
        guard value == nil || (value!.isFinite && range.contains(value!)) else {
            throw ValidationError.invalidMeasurement(named)
        }
    }

    private static func validate(customExercise exercise: LibraryExercise, allowsMissingPhoto: Bool) throws {
        guard exercise.id.hasPrefix("user-"),
              UUID(uuidString: String(exercise.id.dropFirst("user-".count))) != nil else {
            throw ValidationError.invalidCustomExerciseID
        }
        guard (2...80).contains(exercise.name.trimmingCharacters(in: .whitespacesAndNewlines).count),
              !exercise.group.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !exercise.equip.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (1...10).contains(exercise.sets), !exercise.reps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              exercise.reps.count <= 40, (15...600).contains(exercise.rest), !exercise.primary.isEmpty else {
            throw ValidationError.invalidExerciseParameters
        }
        guard Set(exercise.primary + exercise.secondary).count == exercise.primary.count + exercise.secondary.count else {
            throw ValidationError.unknownMuscle
        }
        if exercise.image.isEmpty {
            guard allowsMissingPhoto else { throw ValidationError.invalidPhoto }
        } else {
            _ = try photoData(from: exercise.image)
        }
    }

    private static func combinedLibrary(baseLibrary: ExerciseLibrary, custom: [LibraryExercise]) -> ExerciseLibrary {
        ExerciseLibrary(groups: baseLibrary.groups, equip: baseLibrary.equip, legacyIDs: baseLibrary.legacyIDs,
                        exercises: baseLibrary.exercises + custom)
    }

    private static func exerciseWithoutPhoto(_ exercise: LibraryExercise) -> LibraryExercise {
        exerciseCopy(exercise, image: "")
    }

    private static func exerciseCopy(_ exercise: LibraryExercise, id: String? = nil, image: String? = nil) -> LibraryExercise {
        LibraryExercise(id: id ?? exercise.id, name: exercise.name, group: exercise.group, equip: exercise.equip,
                        muscles: exercise.muscles, equipment: exercise.equipment, sets: exercise.sets, reps: exercise.reps,
                        rest: exercise.rest, technique: exercise.technique, note: exercise.note, image: image ?? exercise.image,
                        primary: exercise.primary, secondary: exercise.secondary)
    }

    private static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(value)
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ValidationError.unsupportedFile
        }
    }

    private static func validateInputSize(_ data: Data, maximum: Int) throws {
        guard !data.isEmpty, data.count <= maximum else {
            throw data.count > maximum ? ValidationError.fileTooLarge : ValidationError.unsupportedFile
        }
    }

    private static func isJPEG(_ data: Data) -> Bool {
        guard data.count >= 4, data.starts(with: [0xFF, 0xD8]), data.suffix(2) == Data([0xFF, 0xD9]) else { return false }
#if canImport(UIKit)
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0,
              max(image.size.width, image.size.height) <= CGFloat(maxImageSide) else { return false }
#endif
        return true
    }
}