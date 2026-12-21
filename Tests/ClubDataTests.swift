import XCTest
@testable import Podkhod

final class ClubDataTests: XCTestCase {
    private let atlas = MuscleAtlas.bundled
    private let baseLibrary = ExerciseLibrary.bundled
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    func testBodyEntryNormalizesCalendarDayAndRejectsImpossibleValues() throws {
        let source = Date(timeIntervalSince1970: 1_800_043_210)
        let entry = try BodyEntry(date: source, weight: 82.4, waist: 79, chest: 103, hips: nil,
                                  arm: nil, thigh: nil, bodyFat: 17.2, note: "После сна")

        XCTAssertEqual(entry.weight, 82.4)
        XCTAssertEqual(entry.waist, 79)
        XCTAssertEqual(entry.note, "После сна")
        XCTAssertEqual(Calendar.current.component(.hour, from: entry.date), 0)
        XCTAssertThrowsError(try BodyEntry(date: source, weight: 9, waist: nil, chest: nil, hips: nil,
                                           arm: nil, thigh: nil, bodyFat: nil, note: ""))
    }

    func testCustomExerciseUsesUserIDAtlasPrimaryAndPhotoJPEG() throws {
        let jpeg = try JPEGFixture.makeOnePixelJPEG()
        let exercise = try ClubData.makeCustomExercise(name: "Тяга в наклоне", group: "Спина", equip: "Гантели",
                                                       primary: "lats", secondary: ["biceps"], sets: 4, reps: "8–12",
                                                       rest: 90, photoData: jpeg, atlas: atlas)

        XCTAssertTrue(exercise.id.hasPrefix("user-"))
        XCTAssertEqual(UUID(uuidString: String(exercise.id.dropFirst("user-".count))) != nil, true)
        XCTAssertEqual(exercise.primary, ["lats"])
        XCTAssertEqual(exercise.secondary, ["biceps"])
        XCTAssertTrue(exercise.image.hasPrefix(ClubData.photoPrefix))
        let storedPhoto = try ClubData.photoData(from: exercise.image)
        XCTAssertTrue(storedPhoto.starts(with: [0xFF, 0xD8]))
        XCTAssertLessThanOrEqual(storedPhoto.count, ClubData.maxPhotoBytes)
    }

    func testBackupExcludesActiveSessionAndRejectsAnActiveRestore() throws {
        var state = PersistedState()
        state.active = Session(dayID: "A")
        state.measurements = [try BodyEntry(date: date, weight: 80, waist: nil, chest: nil, hips: nil,
                                            arm: nil, thigh: nil, bodyFat: nil, note: "")]

        let backup = try ClubData.exportBackup(from: state, now: date)
        let restored = try ClubData.importBackup(backup)
        XCTAssertNil(restored.active)
        XCTAssertEqual(restored.measurements.count, 1)

        let invalid = ClubData.DataBackup(exportedAt: date, state: state)
        let invalidData = try JSONEncoder().encode(invalid)
        XCTAssertThrowsError(try ClubData.importBackup(invalidData))
    }

    func testProgramExportOmitsPrivateHistoryHealthAndMeasurementsAndStripsPhotosByDefault() throws {
        let custom = try ClubData.makeCustomExercise(name: "Мой жим", group: "Грудь", equip: "Штанга",
                                                     primary: "chest", secondary: [], sets: 3, reps: "8", rest: 90,
                                                     photoData: try JPEGFixture.makeOnePixelJPEG(), atlas: atlas)
        var state = PersistedState()
        state.custom = [custom]
        state.measurements = [try BodyEntry(date: date, weight: 80, waist: nil, chest: nil, hips: nil,
                                            arm: nil, thigh: nil, bodyFat: nil, note: "")]
        state.history = [WorkoutRecord(dayID: "A", date: date, duration: 30, restTotal: 0, plannedSets: 1,
                                       logs: [:], prs: [], health: HealthStats(avgHeartRate: 120, fromWatchWorkout: true))]
        state.plan = Plan(days: [PlanDay(id: "mine", title: "Моя программа", items: [PlanItem(custom)])])

        let data = try ClubData.exportProgram(plan: state.plan!, custom: state.custom, includePhotos: false, now: date)
        let package = try ClubData.decodeProgram(data, baseLibrary: baseLibrary)

        XCTAssertEqual(package.plan.days.count, 1)
        XCTAssertEqual(package.custom.count, 1)
        XCTAssertEqual(package.custom[0].image, "")
        XCTAssertNoThrow(try ClubData.exportProgram(plan: package.plan, custom: package.custom, includePhotos: false))
        XCTAssertFalse(String(data: data, encoding: .utf8)!.contains("avgHeartRate"))
        XCTAssertFalse(String(data: data, encoding: .utf8)!.contains("measurements"))
    }

    func testDiaryDateChangeDoesNotDuplicateEntry() throws {
        let original = try BodyEntry(date: date, weight: 80, waist: nil, chest: nil, hips: nil,
                                     arm: nil, thigh: nil, bodyFat: nil, note: "")
        var moved = original; moved.date = date.addingTimeInterval(86400)
        XCTAssertEqual(ClubData.upserting(moved, into: [original]), [moved])
    }

    func testProgramImportPreservesPersonalDataAndOwnExercises() throws {
        let mine = try ClubData.makeCustomExercise(name: "Моё упражнение", group: "Ноги", equip: "Свой вес",
                                                   primary: "quads", secondary: [], sets: 3, reps: "10", rest: 60,
                                                   photoData: try JPEGFixture.makeOnePixelJPEG(), atlas: atlas)
        let friend = try ClubData.makeCustomExercise(name: "Упражнение друга", group: "Спина", equip: "Гантели",
                                                     primary: "lats", secondary: [], sets: 4, reps: "10", rest: 90,
                                                     photoData: try JPEGFixture.makeOnePixelJPEG(), atlas: atlas)
        var current = PersistedState()
        current.custom = [mine]
        current.measurements = [try BodyEntry(date: date, weight: 78, waist: nil, chest: nil, hips: nil,
                                              arm: nil, thigh: nil, bodyFat: nil, note: "")]
        current.history = [WorkoutRecord(dayID: "A", date: date, duration: 30, restTotal: 0, plannedSets: 1,
                                         logs: [:], prs: [])]

        let friendPlan = Plan(days: [PlanDay(id: "friend", title: "От друга", items: [PlanItem(friend)])])
        let incoming = try ClubData.exportProgram(plan: friendPlan, custom: [friend], includePhotos: false, now: date)
        let merged = try ClubData.importProgram(incoming, into: current, baseLibrary: baseLibrary)

        XCTAssertEqual(merged.plan, friendPlan)
        XCTAssertEqual(merged.history, current.history)
        XCTAssertEqual(merged.measurements, current.measurements)
        XCTAssertEqual(Set(merged.custom.map(\.id)), Set([mine.id, friend.id]))
        XCTAssertNil(merged.active)
    }
}

private enum JPEGFixture {
    static func makeOnePixelJPEG() throws -> Data {
        let base64 = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAUDBAQEAwUEBAQFBQUGBwwIBwcHBw8LCwkMEQ8SEhEPERETFhwXExQaFRERGCEYGh0dHx8fExciJCIeJBweHx7/2wBDAQUFBQcGBw4ICA4eFBEUHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh4eHh7/wAARCAABAAEDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD7LooooA//2Q=="
        guard let data = Data(base64Encoded: base64) else { throw ClubData.ValidationError.invalidPhoto }
        return data
    }
}
