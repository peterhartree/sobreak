import Foundation

/// Immutable inputs used to decide whether a due break may offer exercise and
/// to snapshot the prescription for an active session.
struct ExerciseConfiguration: Equatable {
    static let defaultAllowedSSIDs = ["EXAMPLEWIFI"]
    static let defaultDailyQuota = 4
    static let defaultTargetBPM = 100
    static let defaultQualifyingSeconds = 60

    static let dailyQuotaRange = 1...24
    static let targetBPMRange = 40...220
    static let qualifyingSecondsRange = 10...600

    var isEnabled: Bool
    var allowedSSIDs: [String]
    var dailyQuota: Int
    var targetBPM: Int
    var qualifyingDuration: TimeInterval

    init(
        isEnabled: Bool = false,
        allowedSSIDs: [String] = defaultAllowedSSIDs,
        dailyQuota: Int = defaultDailyQuota,
        targetBPM: Int = defaultTargetBPM,
        qualifyingDuration: TimeInterval = TimeInterval(defaultQualifyingSeconds)
    ) {
        self.isEnabled = isEnabled
        self.allowedSSIDs = Self.sanitisedAllowedSSIDs(allowedSSIDs)
        self.dailyQuota = Self.clamp(dailyQuota, to: Self.dailyQuotaRange)
        self.targetBPM = Self.clamp(targetBPM, to: Self.targetBPMRange)
        let duration: Int
        if !qualifyingDuration.isFinite {
            duration = Self.defaultQualifyingSeconds
        } else if qualifyingDuration <= TimeInterval(Self.qualifyingSecondsRange.lowerBound) {
            duration = Self.qualifyingSecondsRange.lowerBound
        } else if qualifyingDuration >= TimeInterval(Self.qualifyingSecondsRange.upperBound) {
            duration = Self.qualifyingSecondsRange.upperBound
        } else {
            duration = Int(qualifyingDuration.rounded())
        }
        self.qualifyingDuration = TimeInterval(Self.clamp(duration, to: Self.qualifyingSecondsRange))
    }

    static func sanitisedAllowedSSIDs(_ entries: [String]) -> [String] {
        var seen = Set<String>()
        return entries.compactMap { entry in
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return nil }
            return trimmed
        }
    }

    private static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

enum ExerciseEligibility {
    static func isEligible(
        configuration: ExerciseConfiguration,
        currentSSID: String?,
        completedBouts: Int
    ) -> Bool {
        guard configuration.isEnabled,
              let currentSSID,
              configuration.allowedSSIDs.contains(currentSSID),
              completedBouts < configuration.dailyQuota else {
            return false
        }
        return true
    }
}

/// Daily exercise credit is deliberately separate from work-cycle persistence.
/// Reading the count lazily normalises it to the injected calendar's local day.
final class ExerciseDailyLedger {
    #if DEBUG
    private static let keyPrefix = "debug."
    #else
    private static let keyPrefix = ""
    #endif

    static let localDayKey = keyPrefix + "exercise.ledger.localDay"
    static let completedCountKey = keyPrefix + "exercise.ledger.completedCount"
    static let maximumCompletedCount = 10_000

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
    }

    var completedCount: Int {
        count(on: now())
    }

    @discardableResult
    func recordCompletedBout(at completionDate: Date? = nil) -> Int {
        let date = completionDate ?? now()
        let current = count(on: date)
        let updated = min(current + 1, Self.maximumCompletedCount)
        defaults.set(updated, forKey: Self.completedCountKey)
        return updated
    }

    private func count(on date: Date) -> Int {
        let localDay = Self.localDayIdentifier(for: date, calendar: calendar)
        guard defaults.string(forKey: Self.localDayKey) == localDay else {
            defaults.set(localDay, forKey: Self.localDayKey)
            defaults.set(0, forKey: Self.completedCountKey)
            return 0
        }

        let rawCount = defaults.object(forKey: Self.completedCountKey) as? NSNumber
        let count = min(max(rawCount?.intValue ?? 0, 0), Self.maximumCompletedCount)
        if rawCount?.intValue != count {
            defaults.set(count, forKey: Self.completedCountKey)
        }
        return count
    }

    private static func localDayIdentifier(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.era, .year, .month, .day], from: date)
        return "\(calendar.identifier)-\(components.era ?? 0)-\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }
}

struct ExerciseProgressUpdate: Equatable {
    let qualifyingDuration: TimeInterval
    let isComplete: Bool
    let didComplete: Bool
}

/// Accumulates time only across successive fresh qualifying samples. The
/// caller supplies monotonic timestamps so wall-clock changes cannot add time.
struct ExerciseProgressAccumulator {
    static let maximumSampleGap: TimeInterval = 2

    let targetBPM: Int
    let requiredDuration: TimeInterval

    private(set) var qualifyingDuration: TimeInterval = 0
    private(set) var isComplete = false
    private var lastSampleAt: TimeInterval?
    private var lastQualifyingSampleAt: TimeInterval?

    init(targetBPM: Int, requiredDuration: TimeInterval) {
        self.targetBPM = max(1, targetBPM)
        self.requiredDuration = max(0, requiredDuration.isFinite ? requiredDuration : 0)
    }

    mutating func record(bpm: Int, at monotonicTime: TimeInterval) -> ExerciseProgressUpdate {
        guard !isComplete,
              monotonicTime.isFinite,
              lastSampleAt.map({ monotonicTime > $0 }) ?? true else {
            return update(didComplete: false)
        }

        lastSampleAt = monotonicTime
        guard bpm >= targetBPM else {
            lastQualifyingSampleAt = nil
            return update(didComplete: false)
        }

        if let previous = lastQualifyingSampleAt {
            let gap = monotonicTime - previous
            if gap <= Self.maximumSampleGap {
                qualifyingDuration = min(requiredDuration, qualifyingDuration + gap)
            }
        }
        lastQualifyingSampleAt = monotonicTime

        if qualifyingDuration >= requiredDuration {
            isComplete = true
            return update(didComplete: true)
        }
        return update(didComplete: false)
    }

    static func isSampleFresh(sampledAt: TimeInterval, now: TimeInterval) -> Bool {
        guard sampledAt.isFinite, now.isFinite, now >= sampledAt else { return false }
        return now - sampledAt <= maximumSampleGap
    }

    private func update(didComplete: Bool) -> ExerciseProgressUpdate {
        ExerciseProgressUpdate(
            qualifyingDuration: qualifyingDuration,
            isComplete: isComplete,
            didComplete: didComplete
        )
    }
}
