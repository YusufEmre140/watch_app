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
        .walkingHeartRateAverage, .environmentalAudioExposure, .timeInDaylight,
    ]

    /// This watch's model identifier, such as "Watch7,9".
    private let model: String = {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: system.machine) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
    }()

    func requestAccess() async throws {
        var types: Set<HKObjectType> = [
            .activitySummaryType(), .workoutType(), HKCategoryType(.sleepAnalysis),
            .electrocardiogramType(),
        ]
        types.formUnion(Self.quantityTypes.map { HKQuantityType($0) })
        try await store.requestAuthorization(toShare: [], read: types)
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
        result.walkingHeartRate = try await latest(.walkingHeartRateAverage, Self.bpm)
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
        let decibels = HKUnit.decibelAWeightedSoundPressureLevel()
        result.noise = try await latest(.environmentalAudioExposure, decibels)
        let noise = try await quantities(.environmentalAudioExposure, since: today)
        result.noiseToday = HealthMath.hourlyRanges(
            noise.map { ($0.startDate, $0.quantity.doubleValue(for: decibels)) })
        result.daylight = try await total(.timeInDaylight, .minute(), since: today)
        result.ecg = try await latestECG()
        result.steps = try await total(.stepCount, .count(), since: today)
        result.distance = try await total(
            .distanceWalkingRunning, .meterUnit(with: .kilo), since: today)
        result.flights = try await total(.flightsClimbed, .count(), since: today)

        try await addSleep(to: &result, calendar: calendar)
        result.history = try await history(until: today, calendar: calendar)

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

    /// Adds last night's sleep. A night without the watch has none, rather than an older one.
    private func addSleep(to result: inout HealthSummary, calendar: Calendar) async throws {
        var sleep: [HKCategorySample] = []
        for night in HealthMath.nightsToShow(at: Date(), calendar: calendar) where sleep.isEmpty {
            let recorded = try await samples(HKCategoryType(.sleepAnalysis), in: night)
                .compactMap { $0 as? HKCategorySample }
            if !intervals(in: HKCategoryValueSleepAnalysis.allAsleepValues, of: recorded).isEmpty {
                sleep = recorded
            }
        }
        let asleep = intervals(in: HKCategoryValueSleepAnalysis.allAsleepValues, of: sleep)
        guard let start = asleep.map(\.start).min(), let end = asleep.map(\.end).max()
        else { return }
        result.sleepStart = start
        result.sleepEnd = end
        result.sleep = HealthMath.coveredTime(asleep)
        let deep = intervals(in: [.asleepDeep], of: sleep)
        result.deepSleep = deep.isEmpty ? nil : HealthMath.coveredTime(deep)
        let rem = intervals(in: [.asleepREM], of: sleep)
        result.remSleep = rem.isEmpty ? nil : HealthMath.coveredTime(rem)
        let awake = intervals(in: [.awake], of: sleep)
            .compactMap { $0.intersection(with: DateInterval(start: start, end: end)) }
        result.awake = awake.isEmpty ? nil : HealthMath.coveredTime(awake)

        let heartRates = try await samples(
            HKQuantityType(.heartRate), in: DateInterval(start: start, end: end))
            .compactMap { $0 as? HKQuantitySample }
            .filter { sample in asleep.contains { $0.contains(sample.startDate) } }
        result.sleepHeartRate = HealthMath.hourlyRanges(
            heartRates.map { ($0.startDate, $0.quantity.doubleValue(for: Self.bpm)) })
    }

    /// The last seven days, today included.
    private func history(until today: Date, calendar: Calendar) async throws -> [HealthDay] {
        let dates = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        guard let first = dates.first else { return [] }
        let steps = HealthMath.dailyTotals(
            try await quantities(.stepCount, since: first).filter { $0.startDate >= first }
                .map { ($0.startDate, $0.quantity.doubleValue(for: .count())) }, calendar: calendar)
        let sleep = try await samples(
            HKCategoryType(.sleepAnalysis), in: DateInterval(start: first - 6 * 3600, end: Date()))
            .compactMap { $0 as? HKCategorySample }
        let asleep = intervals(in: HKCategoryValueSleepAnalysis.allAsleepValues, of: sleep)
        let nights = HealthMath.sleepPerNight(asleep, calendar: calendar)
        let mainSleep = HealthMath.mainSleepPerNight(asleep, calendar: calendar)
        // Newest first, so the first one of a day is its final value.
        let resting = Dictionary(
            try await quantities(.restingHeartRate, since: first)
                .map { (calendar.startOfDay(for: $0.startDate), $0.quantity.doubleValue(for: Self.bpm)) },
            uniquingKeysWith: { newest, _ in newest })
        return dates.map {
            HealthDay(
                date: $0, steps: steps[$0], sleep: nights[$0], restingHeartRate: resting[$0],
                bedtime: mainSleep[$0]?.start, wakeTime: mainSleep[$0]?.end)
        }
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

    /// The last recording made with the ECG app on this watch.
    private func latestECG() async throws -> HealthSummary.ECG? {
        let year = DateInterval(start: Date() - 365 * 86400, end: Date())
        guard let ecg = try await samples(.electrocardiogramType(), in: year, limit: 20)
            .first as? HKElectrocardiogram else { return nil }
        var values: [Double] = []
        for try await measurement in HKElectrocardiogramQueryDescriptor(ecg).results(for: store) {
            if let voltage = measurement.quantity(for: .appleWatchSimilarToLeadI) {
                values.append(voltage.doubleValue(for: .voltUnit(with: .micro)))
            }
        }
        let rate = ecg.samplingFrequency?.doubleValue(for: .hertz()) ?? 512
        return .init(
            date: ecg.startDate, result: ecg.classification.label,
            heartRate: ecg.averageHeartRate?.doubleValue(for: Self.bpm),
            microvolts: HealthMath.averaged(
                values, groupSize: Int(rate) / HealthSummary.ECG.samplesPerSecond))
    }

    private func total(
        _ id: HKQuantityTypeIdentifier, _ unit: HKUnit, since start: Date
    ) async throws -> Double? {
        let values = try await quantities(id, since: start)
            .filter { $0.startDate >= start }
            .map { $0.quantity.doubleValue(for: unit) }
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    private func intervals(
        in stages: Set<HKCategoryValueSleepAnalysis>, of samples: [HKCategorySample]
    ) -> [DateInterval] {
        let wanted = Set(stages.map(\.rawValue))
        return samples.filter { wanted.contains($0.value) }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
    }

    private func activitySummary(calendar: Calendar) async throws -> HKActivitySummary? {
        var day = calendar.dateComponents([.era, .year, .month, .day], from: Date())
        day.calendar = calendar
        let query = HKActivitySummaryQueryDescriptor(
            predicate: HKQuery.predicateForActivitySummary(with: day))
        return try await query.result(for: store).first
    }
}

private extension HKElectrocardiogram.Classification {
    var label: String {
        switch self {
        case .sinusRhythm: "Sinus rhythm"
        case .atrialFibrillation: "Atrial fibrillation"
        case .inconclusiveLowHeartRate: "Inconclusive, low heart rate"
        case .inconclusiveHighHeartRate: "Inconclusive, high heart rate"
        case .inconclusivePoorReading: "Inconclusive, poor recording"
        default: "Inconclusive"
        }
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
