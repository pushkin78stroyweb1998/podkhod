import XCTest
@testable import Podkhod

final class TrendsTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .iso8601)
        value.locale = Locale(identifier: "ru_RU")
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func session(_ date: Date, sets: [String: [TrendSet]]) -> TrendSession {
        session("A", date, sets: sets)
    }

    private func session(_ dayID: String, _ date: Date, sets: [String: [TrendSet]]) -> TrendSession {
        TrendSession(dayID: dayID, date: date, duration: 3_600, sets: sets)
    }

    private func set(_ weight: Double, _ reps: Int, explicit: Bool = true) -> TrendSet {
        TrendSet(weight: weight, reps: reps, isDone: true, repsWereEntered: explicit)
    }

    func testWorkingWeightUsesHeaviestCompletedSetAndSortsByDate() {
        let early = session(date(2026, 3, 2), sets: ["bench": [set(60, 10), set(70, 5)]])
        let late = session(date(2026, 3, 9), sets: ["bench": [set(72.5, 6), TrendSet()]])

        let points = TrendAnalytics.workingWeight(sessions: [late, early], exerciseID: "bench")

        XCTAssertEqual(points.map(\.weight), [70, 72.5])
        XCTAssertEqual(points.map(\.date), [early.date, late.date])
    }

    func testTonnageGroupsCompletedSetsIntoWeeksAndMonths() {
        let first = session(date(2026, 3, 2), sets: ["bench": [set(60, 10)]])
        let second = session(date(2026, 3, 4), sets: ["row": [set(50, 8)]])
        let third = session(date(2026, 4, 2), sets: ["bench": [set(70, 5)]])

        let weeks = TrendAnalytics.tonnage(sessions: [first, second, third], period: .week, calendar: calendar)
        let months = TrendAnalytics.tonnage(sessions: [first, second, third], period: .month, calendar: calendar)

        XCTAssertEqual(weeks.map(\.tonnage), [1_000, 350])
        XCTAssertEqual(months.map(\.tonnage), [1_000, 350])
    }

    func testAttendanceCalendarCountsMultipleVisitsOnOneDay() {
        let day = date(2026, 3, 10)
        let sessions = [
            session(day, sets: [:]),
            session(day.addingTimeInterval(3_600), sets: [:]),
            session(date(2026, 3, 12), sets: [:])
        ]

        let attendance = TrendAnalytics.attendance(sessions: sessions, monthContaining: day, calendar: calendar)

        XCTAssertEqual(attendance.first { calendar.isDate($0.date, inSameDayAs: day) }?.visits, 2)
        XCTAssertEqual(attendance.first { calendar.isDate($0.date, inSameDayAs: date(2026, 3, 12)) }?.visits, 1)
        XCTAssertTrue(attendance.allSatisfy { calendar.component(.month, from: $0.date) == 3 })
    }

    func testComparisonUsesTwoLatestRecordsOfSameWorkout() throws {
        let old = session("A", date(2026, 3, 1), sets: ["bench": [set(60, 10)]])
        let other = session("B", date(2026, 3, 3), sets: ["row": [set(50, 10)]])
        let latest = session("A", date(2026, 3, 8), sets: ["bench": [set(65, 10), set(65, 8)]])

        let comparison = try XCTUnwrap(TrendAnalytics.comparison(sessions: [old, other, latest], dayID: "A"))

        XCTAssertEqual(comparison.current.id, latest.id)
        XCTAssertEqual(comparison.previous.id, old.id)
        XCTAssertEqual(comparison.tonnageDelta, 570, accuracy: 0.001)
        XCTAssertEqual(comparison.doneSetsDelta, 1)
    }

    func testWeeklyMuscleLoadSplitsPrimaryAndSecondarySets() {
        let bench = TrendExercise(id: "bench", name: "Жим", primary: ["chest"], secondary: ["triceps"])
        let session = session(date(2026, 3, 10), sets: ["bench": [set(60, 10), set(60, 8)]])

        let load = TrendAnalytics.muscleLoad(
            sessions: [session],
            exercises: [bench],
            weekContaining: date(2026, 3, 10),
            calendar: calendar
        )

        XCTAssertEqual(load.first { $0.key == "chest" }?.effectiveSets ?? 0, 2, accuracy: 0.001)
        XCTAssertEqual(load.first { $0.key == "triceps" }?.effectiveSets ?? 0, 1, accuracy: 0.001)
    }

    func testRecommendationNeedsTwoConsecutiveSessionsWithExplicitTargetReps() throws {
        let first = session(date(2026, 3, 1), sets: ["bench": [set(60, 10)]])
        let second = session(date(2026, 3, 8), sets: ["bench": [set(60, 11)]])

        let recommendation = try XCTUnwrap(
            TrendAnalytics.recommendation(sessions: [first, second], exerciseID: "bench", targetReps: 10)
        )

        XCTAssertEqual(recommendation.currentWeight, 60)
        XCTAssertEqual(recommendation.suggestedWeight, 62.5)
    }

    func testDoNotRecommendBasedOnlyOnWarmups() {
        let sets = [set(20, 12), set(50, 10, explicit: false)]
        let visits = [1, 8].map { session(date(2026, 3, $0), sets: ["bench": sets]) }
        XCTAssertNil(TrendAnalytics.recommendation(sessions: visits, exerciseID: "bench", targetReps: 10))
    }

    func testRecommendationRejectsSuggestedRepsAndChangedWeight() {
        let auto = session(date(2026, 3, 1), sets: ["bench": [set(60, 10, explicit: false)]])
        let entered = session(date(2026, 3, 8), sets: ["bench": [set(60, 10)]])
        XCTAssertNil(TrendAnalytics.recommendation(sessions: [auto, entered], exerciseID: "bench", targetReps: 10))

        let lighter = session(date(2026, 3, 1), sets: ["bench": [set(57.5, 10)]])
        XCTAssertNil(TrendAnalytics.recommendation(sessions: [lighter, entered], exerciseID: "bench", targetReps: 10))
    }
}
