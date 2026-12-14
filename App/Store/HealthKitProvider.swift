import Foundation
import HealthKit

/// Пульс, калории и тренировки Apple Watch из приложения «Здоровье».
/// Приложение только читает данные — ничего в «Здоровье» не записывает.
@MainActor
final class HealthKitProvider: HealthProvider {
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var readTypes: Set<HKObjectType> {
        [HKObjectType.workoutType(), HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned)]
    }

    /// Право на HealthKit есть в профиле подписи? С бесплатным Apple ID Apple его не выдаёт.
    /// В симуляторе профиля нет — считаем, что право есть.
    let isEntitled: Bool = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return true }
        return String(decoding: data, as: UTF8.self).contains("com.apple.developer.healthkit")
    }()

    func requestAuthorization() async -> String? {
        guard isAvailable else { return "«Здоровье» недоступно на этом устройстве" }
        do {
            try await store.requestAuthorization(toShare: [], read: readTypes)
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func stats(start: Date, end: Date) async -> HealthStats? {
        guard isAvailable else { return nil }
        let workout = await matchingWorkout(start: start, end: end)
        let from = workout?.startDate ?? start
        let to = workout?.endDate ?? end
        guard to > from else { return nil }

        let bpm = HKUnit.count().unitDivided(by: .minute())
        let hr = await statistics(.heartRate, from: from, to: to, options: [.discreteAverage, .discreteMax, .discreteMin])
        var calories: Double?
        if let workout, let sum = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity() {
            calories = sum.doubleValue(for: .kilocalorie())
        } else if let s = await statistics(.activeEnergyBurned, from: from, to: to, options: .cumulativeSum) {
            calories = s.sumQuantity()?.doubleValue(for: .kilocalorie())
        }
        let result = HealthStats(
            avgHeartRate: hr?.averageQuantity()?.doubleValue(for: bpm),
            maxHeartRate: hr?.maximumQuantity()?.doubleValue(for: bpm),
            minHeartRate: hr?.minimumQuantity()?.doubleValue(for: bpm),
            activeCalories: calories,
            watchDuration: workout?.duration,
            watchActivity: workout.map { Self.activityName($0.workoutActivityType) },
            fromWatchWorkout: workout != nil)
        return result.isEmpty ? nil : result
    }

    /// Тренировка в «Здоровье», которая больше всего пересекается с тренировкой в приложении.
    private func matchingWorkout(start: Date, end: Date) async -> HKWorkout? {
        let predicate = HKQuery.predicateForSamples(withStart: start.addingTimeInterval(-3_600),
                                                    end: end.addingTimeInterval(3_600))
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)],
                                                 sortDescriptors: [SortDescriptor(\.startDate)], limit: 30)
        guard let workouts = try? await descriptor.result(for: store) else { return nil }
        func overlap(_ w: HKWorkout) -> TimeInterval {
            max(0, min(w.endDate, end).timeIntervalSince(max(w.startDate, start)))
        }
        let mine = max(60, end.timeIntervalSince(start))
        return workouts
            .filter { overlap($0) >= min(mine, max(60, $0.duration)) * 0.3 }
            .max { overlap($0) < overlap($1) }
    }

    private func statistics(_ id: HKQuantityTypeIdentifier, from: Date, to: Date,
                            options: HKStatisticsOptions) async -> HKStatistics? {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: HKSamplePredicate.quantitySample(type: HKQuantityType(id), predicate: predicate),
            options: options)
        return try? await descriptor.result(for: store)
    }

    private static func activityName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .traditionalStrengthTraining: return "Силовая тренировка"
        case .functionalStrengthTraining: return "Функциональная тренировка"
        case .highIntensityIntervalTraining: return "Интервальная тренировка"
        case .crossTraining: return "Кросс-тренинг"
        case .coreTraining: return "Тренировка кора"
        case .flexibility: return "Растяжка"
        case .mixedCardio: return "Кардио"
        case .elliptical: return "Эллипс"
        case .rowing: return "Гребля"
        case .running: return "Бег"
        case .walking: return "Ходьба"
        case .cycling: return "Велосипед"
        default: return "Тренировка"
        }
    }
}
