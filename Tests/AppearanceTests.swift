import XCTest
@testable import Podkhod

final class AppearanceTests: XCTestCase {
    func testStylePaletteMemoryAndMigration() {
        let prefs = UserDefaults(suiteName: "appearance-test-" + UUID().uuidString)!
        prefs.set("sand", forKey: "themeID")
        XCTAssertEqual(WorkoutStyle.selected(in: prefs), .volt)
        XCTAssertEqual(WorkoutStyle.allCases.map(\.title), ["Разряд", "Фокус", "Журнал"])
        WorkoutStyle.focus.activate(in: prefs)
        XCTAssertEqual(prefs.string(forKey: "themeID"), "indigo")
        prefs.set("mint", forKey: "themeID")
        WorkoutStyle.journal.activate(in: prefs)
        prefs.set("neon", forKey: "themeID")
        WorkoutStyle.volt.activate(in: prefs)
        XCTAssertEqual(prefs.string(forKey: "themeID"), "sand")
        WorkoutStyle.focus.activate(in: prefs)
        XCTAssertEqual(prefs.string(forKey: "themeID"), "mint")
        WorkoutStyle.journal.activate(in: prefs)
        XCTAssertEqual(prefs.string(forKey: "themeID"), "neon")
        XCTAssertEqual(WorkoutStyle.selected(in: prefs), .journal)
    }
    func testControlsAndJournal() {
        XCTAssertEqual(WorkoutStyle.step("62,5", delta: 2.5), "65")
        XCTAssertEqual(WorkoutStyle.step("0", delta: -2.5), "0")
        XCTAssertEqual(WorkoutStyle.step("8", delta: -1), "7")
        let logs = [SetLog(weight: "60", reps: "8", done: true), SetLog(weight: "80", reps: "4")]
        XCTAssertEqual(WorkoutStyle.best(logs), 60)
        XCTAssertNil(WorkoutStyle.previous(logs, 1))
        XCTAssertNil(WorkoutStyle.previous(logs, 2))
        XCTAssertEqual(WorkoutStyle.previous(logs, 0)?.reps, "8")
    }
}
