import HealthKit
import WatchCore

/// Reads the measurements this watch made. Data the iPhone copied to the watch is left out.
@MainActor
final class HealthStore {
    let store = HKHealthStore()
    nonisolated static let bpm = HKUnit.count().unitDivided(by: .minute())

    private static let quantityTypes: [HKQuantityTypeIdentifier] = [
        .heartRate, .restingHeartRate, .heartRateVariabilitySDNN, .oxygenSaturation,
        .respiratoryRate, .appleSleepingWristTemperature, .vo2Max, .stepCount,
        .distanceWalkingRunning, .flightsClimbed, .activeEnergyBurned,
    ]

    /// This watch's model identifier, such as "Watch7,9".
    private let model: String = {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: system.machine) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
    }()

    /// Sharing the workout type is what allows live mode; no workout is ever saved.
    func requestAccess() async throws {
        var types: Set<HKObjectType> = [
            .activitySummaryType(), .workoutType(), HKCategoryType(.sleepAnalysis),
        ]
        types.formUnion(Self.quantityTypes.map { HKQuantityType($0) })
        try await store.requestAuthorization(toShare: [.workoutType()], read: types)
    }

    func load() async throws -> HealthSummary {
        var result = HealthSummary()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        if let activity = try await activitySummary(calendar: calendar) {
            let calories = HKUnit.kilocalorie()
            result.move = .init(
                value: activity.activeEnergyBurned.doubleValue(for: calories),
                goal: activity.activeEnergyBurnedGoal.doubleValue(for: calories))
            result.exercise = .init(
                value: activity.appleExerciseTime.doubleValue(for: .minute()),
                goal: activity.exerciseTimeGoal?.doubleValue(for: .minute()) ?? 30)
            result.stand = .init(
                value: activity.appleStandHours.doubleValue(for: .count()),
                goal: activity.standHoursGoal?.doubleValue(for: .count()) ?? 12)
        }

        result.heartRate = try await latest(.heartRate, Self.bpm)
        result.restingHeartRate = try await latest(.restingHeartRate, Self.bpm)
        result.heartRateVariability = try await latest(
            .heartRateVariabilitySDNN, .secondUnit(with: .milli))
        result.bloodOxygen = try await latest(.oxygenSaturation, .percent())
        result.respiratoryRate = try await latest(.respiratoryRate, Self.bpm)
        result.wristTemperature = try await latest(
            .appleSleepingWristTemperature, .degreeCelsius())
        result.cardioFitness = try await latest(.vo2Max, HKUnit(from: "ml/kg*min"))

        let heartRates = try await quantities(.heartRate, since: today)
        result.heartRateToday = HealthMath.hourlyRanges(
            heartRates.map { ($0.startDate, $0.quantity.doubleValue(for: Self.bpm)) })
        result.steps = try await total(.stepCount, .count(), since: today)
        result.distance = try await total(
            .distanceWalkingRunning, .meterUnit(with: .kilo), since: today)
        result.flights = try await total(.flightsClimbed, .count(), since: today)

        // A night runs from 6 pm yesterday to 6 pm today.
        let night = DateInterval(start: today - 6 * 3600, duration: 24 * 3600)
        let sleep = try await samples(HKCategoryType(.sleepAnalysis), in: night)
            .compactMap { $0 as? HKCategorySample }
        result.sleep = time(in: HKCategoryValueSleepAnalysis.allAsleepValues, of: sleep)
        result.deepSleep = time(in: [.asleepDeep], of: sleep)
        result.remSleep = time(in: [.asleepREM], of: sleep)

        let recent = DateInterval(start: today - 30 * 86400, end: Date())
        result.workouts = try await samples(.workoutType(), in: recent)
            .compactMap { $0 as? HKWorkout }
            .prefix(10)
            .map {
                .init(id: $0.uuid, name: $0.workoutActivityType.label, start: $0.startDate,
                      duration: $0.duration,
                      calories: $0.statistics(for: HKQuantityType(.activeEnergyBurned))?
                          .sumQuantity()?.doubleValue(for: .kilocalorie()))
            }
        return result
    }

    // MARK: - Queries

    /// Newest first, and only what this watch recorded.
    private func samples(
        _ type: HKSampleType, in interval: DateInterval, limit: Int? = nil
    ) async throws -> [HKSample] {
        let predicate = HKQuery.predicateForSamples(withStart: interval.start, end: interval.end)
        let query = HKSampleQueryDescriptor(
            predicates: [.sample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: limit)
        return try await query.result(for: store).filter {
            HealthMath.recorded(
                by: model, sourceModel: $0.sourceRevision.productType, deviceModel: $0.device?.hardwareVersion)
        }
    }

    private func quantities(
        _ id: HKQuantityTypeIdentifier, since start: Date, limit: Int? = nil
    ) async throws -> [HKQuantitySample] {
        try await samples(
            HKQuantityType(id), in: DateInterval(start: start, end: Date()), limit: limit
        ).compactMap { $0 as? HKQuantitySample }
    }

    private func latest(
        _ id: HKQuantityTypeIdentifier, _ unit: HKUnit
    ) async throws -> HealthSummary.Reading? {
        try await quantities(id, since: Date() - 14 * 86400, limit: 500).first
            .map { .init(value: $0.quantity.doubleValue(for: unit), date: $0.endDate) }
    }

    private func total(
        _ id: HKQuantityTypeIdentifier, _ unit: HKUnit, since start: Date
    ) async throws -> Double? {
        let values = try await quantities(id, since: start)
            .filter { $0.startDate >= start }
            .map { $0.quantity.doubleValue(for: unit) }
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    private func time(
        in stages: Set<HKCategoryValueSleepAnalysis>, of samples: [HKCategorySample]
    ) -> TimeInterval? {
        let wanted = Set(stages.map(\.rawValue))
        let intervals = samples.filter { wanted.contains($0.value) }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
        return intervals.isEmpty ? nil : HealthMath.coveredTime(intervals)
    }

    private func activitySummary(calendar: Calendar) async throws -> HKActivitySummary? {
        var day = calendar.dateComponents([.era, .year, .month, .day], from: Date())
        day.calendar = calendar
        let query = HKActivitySummaryQueryDescriptor(
            predicate: HKQuery.predicateForActivitySummary(with: day))
        return try await query.result(for: store).first
    }
}

private extension HKWorkoutActivityType {
    var label: String {
        switch self {
        case .walking: "Walking"
        case .running: "Running"
        case .cycling: "Cycling"
        case .swimming: "Swimming"
        case .hiking: "Hiking"
        case .yoga: "Yoga"
        case .soccer: "Football"
        case .basketball: "Basketball"
        case .tennis: "Tennis"
        case .elliptical: "Elliptical"
        case .rowing: "Rowing"
        case .functionalStrengthTraining, .traditionalStrengthTraining: "Strength Training"
        case .highIntensityIntervalTraining: "Interval Training"
        default: "Workout"
        }
    }
}
