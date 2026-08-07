import Foundation
import Combine
import CoreBluetooth
import CoreLocation
import CoreWLAN

/// Immutable inputs used to decide whether a due break may offer exercise and
/// to snapshot the prescription for an active session.
struct ExerciseConfiguration: Equatable {
    static let defaultIsEnabled = true
    static let defaultForceAtHome = false
    static let defaultAllowedSSIDs = ["EXAMPLEWIFI"]
    static let defaultDailyQuota = 3
    static let defaultTargetBPM = 100
    static let defaultQualifyingSeconds = 60
    static let defaultLightTargetBPM = 75
    static let defaultLightQualifyingSeconds = 180
    static let sessionDurationLimit: TimeInterval = 15 * 60

    static let dailyQuotaRange = 1...24
    static let targetBPMRange = 40...220
    static let qualifyingSecondsRange = 10...600
    static let lightQualifyingSecondsRange = 10...1800

    var isEnabled: Bool
    var forceAtHome: Bool
    var allowedSSIDs: [String]
    var dailyQuota: Int
    var targetBPM: Int
    var qualifyingDuration: TimeInterval
    var lightTargetBPM: Int
    var lightQualifyingDuration: TimeInterval

    init(
        isEnabled: Bool = defaultIsEnabled,
        forceAtHome: Bool = defaultForceAtHome,
        allowedSSIDs: [String] = defaultAllowedSSIDs,
        dailyQuota: Int = defaultDailyQuota,
        targetBPM: Int = defaultTargetBPM,
        qualifyingDuration: TimeInterval = TimeInterval(defaultQualifyingSeconds),
        lightTargetBPM: Int = defaultLightTargetBPM,
        lightQualifyingDuration: TimeInterval = TimeInterval(defaultLightQualifyingSeconds)
    ) {
        self.isEnabled = isEnabled
        self.forceAtHome = forceAtHome
        self.allowedSSIDs = Self.sanitisedAllowedSSIDs(allowedSSIDs)
        self.dailyQuota = Self.clamp(dailyQuota, to: Self.dailyQuotaRange)
        self.targetBPM = Self.clamp(targetBPM, to: Self.targetBPMRange)
        self.qualifyingDuration = Self.sanitisedDuration(
            qualifyingDuration,
            fallbackSeconds: Self.defaultQualifyingSeconds,
            range: Self.qualifyingSecondsRange
        )
        // The light tier must sit at or below the main target and require at
        // least as much time, or it would silently replace the main tier.
        self.lightTargetBPM = min(
            Self.clamp(lightTargetBPM, to: Self.targetBPMRange),
            self.targetBPM
        )
        self.lightQualifyingDuration = max(
            Self.sanitisedDuration(
                lightQualifyingDuration,
                fallbackSeconds: Self.defaultLightQualifyingSeconds,
                range: Self.lightQualifyingSecondsRange
            ),
            self.qualifyingDuration
        )
    }

    private static func sanitisedDuration(
        _ value: TimeInterval,
        fallbackSeconds: Int,
        range: ClosedRange<Int>
    ) -> TimeInterval {
        let seconds: Int
        if !value.isFinite {
            seconds = fallbackSeconds
        } else if value <= TimeInterval(range.lowerBound) {
            seconds = range.lowerBound
        } else if value >= TimeInterval(range.upperBound) {
            seconds = range.upperBound
        } else {
            seconds = Int(value.rounded())
        }
        return TimeInterval(clamp(seconds, to: range))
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
    /// Exercise breaks are offered anywhere; the Wi-Fi allow-list gates only
    /// the forcing mode below.
    static func isEligible(
        configuration: ExerciseConfiguration,
        completedBouts: Int
    ) -> Bool {
        configuration.isEnabled && completedBouts < configuration.dailyQuota
    }

    /// Forcing replaces the ordinary break with an exercise-only prompt, so
    /// it fails open: an unknown or unlisted network never forces.
    static func shouldForce(
        configuration: ExerciseConfiguration,
        currentSSID: String?
    ) -> Bool {
        guard configuration.forceAtHome, let currentSSID else { return false }
        return configuration.allowedSSIDs.contains(currentSSID)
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
    static let recordKey = keyPrefix + "exercise.ledger.record"
    static let maximumCompletedCount = 10_000

    private struct Record: Codable, Equatable {
        var localDay: String
        var completedCount: Int
        var lastAppliedBoutID: UUID?
        var appliedBoutIDs: [UUID]?
    }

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
        return ensureCompletedBout(
            id: UUID(),
            completionDay: Self.localDayIdentifier(for: date, calendar: calendar)
        )
    }

    /// Idempotently applies a completion journal entry. The day, count and
    /// applied bout identifier are encoded in one defaults value so a crash
    /// cannot leave a count without its deduplication marker.
    @discardableResult
    func ensureCompletedBout(id: UUID, completionDay: String) -> Int {
        var record = loadRecord(for: completionDay)
        var appliedBoutIDs = record.appliedBoutIDs
            ?? record.lastAppliedBoutID.map { [$0] }
            ?? []
        guard !appliedBoutIDs.contains(id) else { return record.completedCount }
        record.completedCount = min(record.completedCount + 1, Self.maximumCompletedCount)
        record.lastAppliedBoutID = id
        appliedBoutIDs.append(id)
        record.appliedBoutIDs = appliedBoutIDs
        save(record)
        return record.completedCount
    }

    /// Recovery outbox entries from earlier days belong in long-term history,
    /// but must not replace the single current-day quota record.
    @discardableResult
    func ensureCompletedBoutIfCurrent(id: UUID, completionDay: String) -> Int? {
        let currentDay = Self.localDayIdentifier(for: now(), calendar: calendar)
        guard completionDay == currentDay else { return nil }
        return ensureCompletedBout(id: id, completionDay: completionDay)
    }

    func hasAppliedBout(id: UUID, completionDay: String) -> Bool {
        let record = loadRecord(for: completionDay)
        return record.appliedBoutIDs?.contains(id)
            ?? (record.lastAppliedBoutID == id)
    }

    private func count(on date: Date) -> Int {
        let localDay = Self.localDayIdentifier(for: date, calendar: calendar)
        return loadRecord(for: localDay).completedCount
    }

    private func loadRecord(for localDay: String) -> Record {
        if let data = defaults.data(forKey: Self.recordKey),
           var record = try? JSONDecoder().decode(Record.self, from: data) {
            guard record.localDay == localDay else {
                let fresh = Record(
                    localDay: localDay,
                    completedCount: 0,
                    lastAppliedBoutID: nil,
                    appliedBoutIDs: []
                )
                save(fresh)
                return fresh
            }
            let clamped = min(max(record.completedCount, 0), Self.maximumCompletedCount)
            if clamped != record.completedCount {
                record.completedCount = clamped
                save(record)
            }
            return record
        }

        // One-time migration from the original two-key ledger.
        let legacyDay = defaults.string(forKey: Self.localDayKey)
        let legacyCount = (defaults.object(forKey: Self.completedCountKey) as? NSNumber)?.intValue ?? 0
        let migrated = Record(
            localDay: localDay,
            completedCount: legacyDay == localDay
                ? min(max(legacyCount, 0), Self.maximumCompletedCount)
                : 0,
            lastAppliedBoutID: nil,
            appliedBoutIDs: []
        )
        save(migrated)
        return migrated
    }

    private func save(_ record: Record) {
        guard let data = try? JSONEncoder().encode(record) else { return }
        defaults.set(data, forKey: Self.recordKey)
        defaults.removeObject(forKey: Self.localDayKey)
        defaults.removeObject(forKey: Self.completedCountKey)
    }

    static func localDayIdentifier(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.era, .year, .month, .day], from: date)
        return "\(calendar.identifier)-\(components.era ?? 0)-\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }
}

enum ExerciseCompletionTier: String, Codable, Equatable {
    case fast
    case steady
}

/// One durable, import-friendly summary per completed exercise. Raw heart-rate
/// samples remain in memory and are discarded when the session ends.
struct CompletedExerciseRecord: Codable, Equatable, Identifiable {
    let id: UUID
    let startedAt: Date
    let completedAt: Date
    let durationSeconds: TimeInterval
    let averageBPM: Double?
    let heartRateSampleCount: Int
    let heartRateCoveredDurationSeconds: TimeInterval
    let completionTier: ExerciseCompletionTier
    let fastTargetBPM: Int
    let fastRequiredDurationSeconds: TimeInterval
    let fastQualifyingDurationSeconds: TimeInterval
    let steadyTargetBPM: Int
    let steadyRequiredDurationSeconds: TimeInterval
    let steadyQualifyingDurationSeconds: TimeInterval
}

/// Versioned JSON history intended to remain easy for a future workout tracker
/// to import. Writes are atomic and deduplicated by the stable bout identifier.
final class ExerciseHistoryStore {
    static let schemaVersion = 1

    private struct Archive: Codable, Equatable {
        var version: Int
        var records: [CompletedExerciseRecord]
    }

    private enum StoreError: LocalizedError {
        case unsupportedVersion(Int)

        var errorDescription: String? {
            switch self {
            case .unsupportedVersion(let version):
                return "unsupported exercise history version \(version)"
            }
        }
    }

    let fileURL: URL
    private let fileManager: FileManager

    init(fileURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let fileURL {
            self.fileURL = fileURL
            return
        }

        let applicationSupport = fileManager.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!
        #if DEBUG
        let filename = "exercise-history-debug.json"
        #else
        let filename = "exercise-history.json"
        #endif
        self.fileURL = applicationSupport
            .appendingPathComponent("SoBreak", isDirectory: true)
            .appendingPathComponent(filename, isDirectory: false)
    }

    var records: [CompletedExerciseRecord] {
        (try? loadArchive().records) ?? []
    }

    func contains(id: UUID) -> Bool {
        records.contains(where: { $0.id == id })
    }

    /// Returns true once the record is durably present, including when a
    /// completion journal replays an already-written record after a crash.
    @discardableResult
    func ensureRecorded(_ record: CompletedExerciseRecord) -> Bool {
        do {
            var archive = try loadArchive()
            guard !archive.records.contains(where: { $0.id == record.id }) else {
                return true
            }
            archive.records.append(record)
            archive.records.sort { $0.completedAt < $1.completedAt }
            try save(archive)
            return true
        } catch {
            NSLog("[SoBreak] Could not persist exercise history: \(error.localizedDescription)")
            return false
        }
    }

    private func loadArchive() throws -> Archive {
        guard fileManager.fileExists(atPath: fileURL.path) else {
            return Archive(version: Self.schemaVersion, records: [])
        }
        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let archive = try decoder.decode(Archive.self, from: data)
        guard archive.version == Self.schemaVersion else {
            throw StoreError.unsupportedVersion(archive.version)
        }
        return archive
    }

    private func save(_ archive: Archive) throws {
        try fileManager.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(archive).write(to: fileURL, options: .atomic)
    }
}

struct ExerciseCompletionJournalEntry: Codable, Equatable {
    let boutID: UUID
    let completionDate: Date
    let completionDay: String
    let freshWorkTimestamp: Date
    let acknowledgedAt: Date?
    let exerciseRecord: CompletedExerciseRecord?

    init(
        boutID: UUID,
        completionDate: Date,
        completionDay: String,
        freshWorkTimestamp: Date,
        acknowledgedAt: Date? = nil,
        exerciseRecord: CompletedExerciseRecord? = nil
    ) {
        self.boutID = boutID
        self.completionDate = completionDate
        self.completionDay = completionDay
        self.freshWorkTimestamp = freshWorkTimestamp
        self.acknowledgedAt = acknowledgedAt
        self.exerciseRecord = exerciseRecord
    }

    func acknowledging(at date: Date) -> ExerciseCompletionJournalEntry {
        ExerciseCompletionJournalEntry(
            boutID: boutID,
            completionDate: completionDate,
            completionDay: completionDay,
            freshWorkTimestamp: date,
            acknowledgedAt: date,
            exerciseRecord: exerciseRecord
        )
    }
}

/// A recovery outbox spanning exercise history, the daily ledger and the
/// existing work-cycle store. It contains summaries but no raw HR samples.
final class ExerciseCompletionJournalStore {
    #if DEBUG
    private static let key = "debug.exercise.completionJournal"
    #else
    private static let key = "exercise.completionJournal"
    #endif
    private static let corruptBackupsKey = key + ".corruptBackups"

    private enum LoadResult {
        case decoded([ExerciseCompletionJournalEntry])
        case corrupt(Data)
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var entries: [ExerciseCompletionJournalEntry] {
        switch loadResult() {
        case .decoded(let entries): return entries
        case .corrupt: return []
        }
    }

    private func loadResult() -> LoadResult {
        guard let data = defaults.data(forKey: Self.key) else { return .decoded([]) }
        if let entries = try? JSONDecoder().decode([ExerciseCompletionJournalEntry].self, from: data) {
            return .decoded(entries)
        }
        // One-time compatibility with the original single-entry journal.
        if let legacyEntry = try? JSONDecoder().decode(ExerciseCompletionJournalEntry.self, from: data) {
            return .decoded([legacyEntry])
        }
        NSLog("[SoBreak] Could not decode exercise completion journal; preserving it for inspection")
        return .corrupt(data)
    }

    func load() -> ExerciseCompletionJournalEntry? {
        entries.last
    }

    func save(_ entry: ExerciseCompletionJournalEntry) {
        var updated: [ExerciseCompletionJournalEntry]
        switch loadResult() {
        case .decoded(let entries):
            updated = entries
        case .corrupt(let data):
            var backups = defaults.array(forKey: Self.corruptBackupsKey) as? [Data] ?? []
            if !backups.contains(data) {
                backups.append(data)
                defaults.set(backups, forKey: Self.corruptBackupsKey)
            }
            updated = []
            NSLog("[SoBreak] Archived corrupt exercise completion journal before starting a fresh outbox")
        }
        if let index = updated.firstIndex(where: { $0.boutID == entry.boutID }) {
            updated[index] = entry
        } else {
            updated.append(entry)
        }
        updated.sort { $0.completionDate < $1.completionDate }
        guard let data = try? JSONEncoder().encode(updated) else { return }
        defaults.set(data, forKey: Self.key)
    }

    func clear(matching boutID: UUID) {
        guard case .decoded(let entries) = loadResult() else { return }
        let remaining = entries.filter { $0.boutID != boutID }
        guard remaining.count != entries.count else { return }
        if remaining.isEmpty {
            defaults.removeObject(forKey: Self.key)
        } else if let data = try? JSONEncoder().encode(remaining) {
            defaults.set(data, forKey: Self.key)
        }
    }
}

struct ExerciseProgressUpdate: Equatable {
    let qualifyingDuration: TimeInterval
    let lightQualifyingDuration: TimeInterval
    let averageBPM: Double?
    let heartRateSampleCount: Int
    let heartRateCoveredDuration: TimeInterval
    let isComplete: Bool
    let didComplete: Bool
}

/// Accumulates time only across successive fresh qualifying samples. The
/// caller supplies monotonic timestamps so wall-clock changes cannot add time.
///
/// Two tiers run in parallel: a short requirement above `targetBPM` and a
/// longer one above `lightTargetBPM`. Samples at or above the main target
/// credit both tiers, so effort oscillating around the main target still
/// fills the light bar. Either tier completing completes the bout.
struct ExerciseProgressAccumulator {
    static let maximumSampleGap: TimeInterval = 2

    let targetBPM: Int
    let requiredDuration: TimeInterval
    let lightTargetBPM: Int
    let lightRequiredDuration: TimeInterval

    private(set) var qualifyingDuration: TimeInterval = 0
    private(set) var lightQualifyingDuration: TimeInterval = 0
    private(set) var isComplete = false
    private var lastSampleAt: TimeInterval?
    private var lastSampleBPM: Int?
    private var lastQualifyingSampleAt: TimeInterval?
    private var lastLightQualifyingSampleAt: TimeInterval?
    private var weightedBPMSeconds: Double = 0
    private var heartRateCoveredDuration: TimeInterval = 0
    private var heartRateSampleCount = 0

    /// Omitting the light tier reproduces single-tier behaviour: the light
    /// requirement is infinite, so only the main tier can complete.
    init(
        targetBPM: Int,
        requiredDuration: TimeInterval,
        lightTargetBPM: Int = Int.max,
        lightRequiredDuration: TimeInterval = .infinity
    ) {
        self.targetBPM = max(1, targetBPM)
        self.requiredDuration = max(0, requiredDuration.isFinite ? requiredDuration : 0)
        self.lightTargetBPM = min(max(1, lightTargetBPM), self.targetBPM)
        self.lightRequiredDuration = lightRequiredDuration.isFinite
            ? max(self.requiredDuration, lightRequiredDuration)
            : .infinity
    }

    mutating func record(bpm: Int, at monotonicTime: TimeInterval) -> ExerciseProgressUpdate {
        guard !isComplete,
              monotonicTime.isFinite,
              lastSampleAt.map({ monotonicTime > $0 }) ?? true else {
            return update(didComplete: false)
        }

        if let previousAt = lastSampleAt,
           let previousBPM = lastSampleBPM {
            let gap = monotonicTime - previousAt
            if gap <= Self.maximumSampleGap {
                weightedBPMSeconds += (Double(previousBPM) + Double(bpm)) / 2 * gap
                heartRateCoveredDuration += gap
            }
        }
        heartRateSampleCount += 1
        lastSampleAt = monotonicTime
        lastSampleBPM = bpm

        if bpm >= targetBPM {
            if let previous = lastQualifyingSampleAt {
                let gap = monotonicTime - previous
                if gap <= Self.maximumSampleGap {
                    qualifyingDuration = min(requiredDuration, qualifyingDuration + gap)
                }
            }
            lastQualifyingSampleAt = monotonicTime
        } else {
            lastQualifyingSampleAt = nil
        }

        if bpm >= lightTargetBPM {
            if let previous = lastLightQualifyingSampleAt {
                let gap = monotonicTime - previous
                if gap <= Self.maximumSampleGap, lightRequiredDuration.isFinite {
                    lightQualifyingDuration = min(lightRequiredDuration, lightQualifyingDuration + gap)
                }
            }
            lastLightQualifyingSampleAt = monotonicTime
        } else {
            lastLightQualifyingSampleAt = nil
        }

        if qualifyingDuration >= requiredDuration
            || (lightRequiredDuration.isFinite && lightQualifyingDuration >= lightRequiredDuration) {
            isComplete = true
            return update(didComplete: true)
        }
        return update(didComplete: false)
    }

    /// Break the sample chains without discarding earned cumulative progress.
    /// The first sample after resuming establishes a new baseline, so time
    /// spent on the paused modal can never count towards either tier.
    mutating func pause() {
        lastSampleAt = nil
        lastSampleBPM = nil
        lastQualifyingSampleAt = nil
        lastLightQualifyingSampleAt = nil
    }

    static func isSampleFresh(sampledAt: TimeInterval, now: TimeInterval) -> Bool {
        guard sampledAt.isFinite, now.isFinite, now >= sampledAt else { return false }
        return now - sampledAt <= maximumSampleGap
    }

    private func update(didComplete: Bool) -> ExerciseProgressUpdate {
        ExerciseProgressUpdate(
            qualifyingDuration: qualifyingDuration,
            lightQualifyingDuration: lightQualifyingDuration,
            averageBPM: heartRateCoveredDuration > 0
                ? weightedBPMSeconds / heartRateCoveredDuration
                : lastSampleBPM.map(Double.init),
            heartRateSampleCount: heartRateSampleCount,
            heartRateCoveredDuration: heartRateCoveredDuration,
            isComplete: isComplete,
            didComplete: didComplete
        )
    }
}

enum ExerciseSessionState: Equatable {
    case idle
    case preflighting
    case ready(bpm: Int)
    case exercising(bpm: Int, qualifyingDuration: TimeInterval, lightQualifyingDuration: TimeInterval)
    case reconnecting(attempt: Int, qualifyingDuration: TimeInterval, lightQualifyingDuration: TimeInterval)
    case paused(qualifyingDuration: TimeInterval, lightQualifyingDuration: TimeInterval)
    case failed(failure: WhoopFailure, qualifyingDuration: TimeInterval)
    case completed(boutID: UUID)
}

enum ExerciseSessionEffect: Equatable {
    case none
    case progress(ExerciseProgressUpdate)
    case completed(UUID, ExerciseProgressUpdate)
    case preflightUnavailable
    case showFailure
    case restoreDueAlert
    case leaveDueFlow
}

enum ExerciseSessionTerminalReason: Equatable {
    case ended
    case closed
    case timedOut
    case sleep
    case permissionRevoked
    case featureDisabled
    case sensorFailed
    case snoozed
    case normalBreak

    var effect: ExerciseSessionEffect {
        switch self {
        case .snoozed, .normalBreak: return .leaveDueFlow
        default: return .restoreDueAlert
        }
    }
}

/// Pure session coordinator. It owns only in-memory progress and alert
/// identity; platform resources and presentation remain in the app layer.
struct ExerciseSessionStateMachine {
    private(set) var generation = 0
    private(set) var state: ExerciseSessionState = .idle
    private(set) var alertID: UUID?
    private(set) var originalSnoozeCount = 0
    private var progress: ExerciseProgressAccumulator?

    var hasRetainedProgress: Bool { progress != nil }
    var qualifyingDuration: TimeInterval { progress?.qualifyingDuration ?? 0 }
    var lightQualifyingDuration: TimeInterval { progress?.lightQualifyingDuration ?? 0 }

    @discardableResult
    mutating func beginPreflight(alertID: UUID, snoozeCount: Int) -> Int {
        generation &+= 1
        self.alertID = alertID
        originalSnoozeCount = snoozeCount
        progress = nil
        state = .preflighting
        return generation
    }

    mutating func sensorReady(bpm: Int, generation eventGeneration: Int) {
        guard eventGeneration == generation, bpm > 0 else { return }
        switch state {
        case .preflighting, .ready:
            break
        default:
            return
        }
        state = .ready(bpm: bpm)
    }

    @discardableResult
    mutating func startExercise(
        targetBPM: Int,
        requiredDuration: TimeInterval,
        lightTargetBPM: Int = Int.max,
        lightRequiredDuration: TimeInterval = .infinity,
        isStillEligible: Bool,
        generation eventGeneration: Int
    ) -> Bool {
        guard eventGeneration == generation,
              isStillEligible,
              case .ready(let bpm) = state else { return false }
        progress = ExerciseProgressAccumulator(
            targetBPM: targetBPM,
            requiredDuration: requiredDuration,
            lightTargetBPM: lightTargetBPM,
            lightRequiredDuration: lightRequiredDuration
        )
        state = .exercising(bpm: bpm, qualifyingDuration: 0, lightQualifyingDuration: 0)
        return true
    }

    mutating func record(bpm: Int, at monotonicTime: TimeInterval, generation eventGeneration: Int) -> ExerciseSessionEffect {
        guard eventGeneration == generation,
              case .exercising = state,
              var accumulator = progress else { return .none }
        let update = accumulator.record(bpm: bpm, at: monotonicTime)
        progress = accumulator
        if update.didComplete {
            let boutID = UUID()
            state = .completed(boutID: boutID)
            return .completed(boutID, update)
        }
        state = .exercising(
            bpm: bpm,
            qualifyingDuration: update.qualifyingDuration,
            lightQualifyingDuration: update.lightQualifyingDuration
        )
        return .progress(update)
    }

    mutating func sensorReconnecting(attempt: Int, generation eventGeneration: Int) {
        guard eventGeneration == generation else { return }
        switch state {
        case .exercising, .reconnecting:
            state = .reconnecting(
                attempt: max(1, attempt),
                qualifyingDuration: progress?.qualifyingDuration ?? 0,
                lightQualifyingDuration: progress?.lightQualifyingDuration ?? 0
            )
        default:
            break
        }
    }

    mutating func streamResumed(bpm: Int, generation eventGeneration: Int) {
        guard eventGeneration == generation, case .reconnecting = state else { return }
        state = .exercising(
            bpm: bpm,
            qualifyingDuration: progress?.qualifyingDuration ?? 0,
            lightQualifyingDuration: progress?.lightQualifyingDuration ?? 0
        )
    }

    @discardableResult
    mutating func pauseForSessionLimit() -> Bool {
        switch state {
        case .exercising, .reconnecting, .preflighting, .ready, .failed:
            break
        default:
            return false
        }
        guard var accumulator = progress else { return false }
        accumulator.pause()
        progress = accumulator
        generation &+= 1
        state = .paused(
            qualifyingDuration: accumulator.qualifyingDuration,
            lightQualifyingDuration: accumulator.lightQualifyingDuration
        )
        return true
    }

    mutating func beginResumePreflight() -> Int? {
        guard progress != nil else { return nil }
        switch state {
        case .paused, .failed:
            break
        default:
            return nil
        }
        generation &+= 1
        state = .preflighting
        return generation
    }

    @discardableResult
    mutating func resumeExercise(bpm: Int, generation eventGeneration: Int) -> Bool {
        guard eventGeneration == generation,
              bpm > 0,
              case .ready = state,
              let progress else { return false }
        state = .exercising(
            bpm: bpm,
            qualifyingDuration: progress.qualifyingDuration,
            lightQualifyingDuration: progress.lightQualifyingDuration
        )
        return true
    }

    mutating func sensorFailed(
        _ failure: WhoopFailure,
        generation eventGeneration: Int,
        showFailureForPreflight: Bool = false
    ) -> ExerciseSessionEffect {
        guard eventGeneration == generation else { return .none }
        switch state {
        case .preflighting, .ready:
            if showFailureForPreflight {
                state = .failed(failure: failure, qualifyingDuration: 0)
                return .showFailure
            }
            invalidate(clearAlertIdentity: false)
            return .preflightUnavailable
        case .exercising, .reconnecting:
            state = .failed(failure: failure, qualifyingDuration: progress?.qualifyingDuration ?? 0)
            return .showFailure
        default:
            return .none
        }
    }

    mutating func terminate(_ reason: ExerciseSessionTerminalReason) -> ExerciseSessionEffect {
        guard state != .idle else { return .none }
        let effect = reason.effect
        invalidate(clearAlertIdentity: effect == .leaveDueFlow)
        return effect
    }

    mutating func finishSuccess() {
        guard case .completed = state else { return }
        invalidate(clearAlertIdentity: true)
    }

    private mutating func invalidate(clearAlertIdentity: Bool) {
        generation &+= 1
        state = .idle
        progress = nil
        if clearAlertIdentity {
            alertID = nil
            originalSnoozeCount = 0
        }
    }
}

// MARK: - Platform-independent WHOOP contracts

enum HeartRateMeasurementParser {
    static func parse(_ data: Data) -> Int? {
        guard let flags = data.first else { return nil }
        if flags & 0x01 == 0 {
            guard data.count >= 2 else { return nil }
            return Int(data[data.startIndex + 1])
        }

        guard data.count >= 3 else { return nil }
        let low = UInt16(data[data.startIndex + 1])
        let high = UInt16(data[data.startIndex + 2]) << 8
        return Int(low | high)
    }
}

enum WhoopTiming {
    static let scanTimeout: TimeInterval = 5
    static let firstSampleTimeout: TimeInterval = 10
    static let reconnectWindow: TimeInterval = 15
    static let readyLease: TimeInterval = 120
}

enum WhoopOperationKind: Equatable {
    case settingsBinding
    case preflight
}

enum PermissionSettingsDestination: Equatable {
    case location
    case bluetooth

    var buttonTitle: String {
        switch self {
        case .location: return "Open Location settings"
        case .bluetooth: return "Open Bluetooth settings"
        }
    }

    var url: URL {
        let pane: String
        switch self {
        case .location: pane = "Privacy_LocationServices"
        case .bluetooth: pane = "Privacy_Bluetooth"
        }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!
    }
}

enum WhoopFailure: Equatable, CustomStringConvertible {
    case boundPeripheralUnavailable
    case poweredOff
    case unsupported
    case unauthorised
    case bluetoothUnavailable
    case scanTimedOut
    case firstSampleTimedOut
    case connectionFailed
    case serviceDiscoveryFailed
    case characteristicDiscoveryFailed
    case subscriptionFailed
    case disconnected
    case reconnectExhausted
    case reconnectWindowExpired
    case readyLeaseExpired

    var description: String {
        switch self {
        case .boundPeripheralUnavailable: return "No bound WHOOP"
        case .poweredOff: return "Bluetooth is off"
        case .unsupported: return "Bluetooth is unsupported"
        case .unauthorised: return "Bluetooth permission is not allowed"
        case .bluetoothUnavailable: return "Bluetooth is not ready"
        case .scanTimedOut: return "WHOOP scan timed out"
        case .firstSampleTimedOut: return "No heart-rate sample arrived"
        case .connectionFailed: return "WHOOP connection failed"
        case .serviceDiscoveryFailed: return "Heart Rate Service was not found"
        case .characteristicDiscoveryFailed: return "Heart Rate Measurement was not found"
        case .subscriptionFailed: return "Heart-rate notifications could not start"
        case .disconnected: return "WHOOP disconnected"
        case .reconnectExhausted: return "WHOOP reconnect attempts were exhausted"
        case .reconnectWindowExpired: return "WHOOP reconnect window expired"
        case .readyLeaseExpired: return "WHOOP setup connection expired"
        }
    }

    var permissionSettingsDestination: PermissionSettingsDestination? {
        self == .unauthorised ? .bluetooth : nil
    }
}

enum WhoopOperationState: Equatable {
    case idle
    case waitingForBluetooth
    case retrievingBoundPeripheral
    case scanning
    case connecting
    case discoveringService
    case discoveringCharacteristic
    case subscribing
    case waitingForFirstSample
    case ready(bpm: Int)
    case streaming(bpm: Int)
    case reconnecting(attempt: Int)
    case failed(WhoopFailure)

    var statusText: String {
        switch self {
        case .idle: return "Not checked"
        case .waitingForBluetooth: return "Checking Bluetooth…"
        case .retrievingBoundPeripheral: return "Finding bound WHOOP…"
        case .scanning: return "Looking for WHOOP…"
        case .connecting: return "Connecting to WHOOP…"
        case .discoveringService, .discoveringCharacteristic: return "Checking WHOOP heart-rate service…"
        case .subscribing, .waitingForFirstSample: return "Waiting for live heart rate…"
        case .ready(let bpm): return "WHOOP ready · \(bpm) BPM"
        case .streaming(let bpm): return "WHOOP connected · \(bpm) BPM"
        case .reconnecting(let attempt): return "Reconnecting to WHOOP (\(attempt)/2)…"
        case .failed(let failure): return failure.description
        }
    }
}

enum WhoopOperationEvent: Equatable {
    case bluetoothReady
    case bluetoothUnavailable(WhoopFailure)
    case scanStarted
    case candidateDiscovered(isWhoop: Bool, matchesBoundIdentifier: Bool)
    case connected
    case heartRateServiceDiscovered
    case measurementCharacteristicDiscovered
    case subscribed
    case sample(Int)
    case exerciseActivated
    case streamStale
    case disconnected
    case reconnectAttemptFailed
    case reconnectSetupFailed
    case reconnectDisconnectCompleted
    case reconnectWindowExpired
    case scanTimedOut
    case firstSampleTimedOut
    case connectionFailed
    case serviceDiscoveryFailed
    case characteristicDiscoveryFailed
    case subscriptionFailed
    case readyLeaseExpired
}

struct WhoopOperationStateMachine {
    private(set) var generation = 0
    private(set) var state: WhoopOperationState = .idle
    private(set) var shouldPersistBinding = false
    private var kind: WhoopOperationKind?
    private var exerciseIsActive = false
    private var reconnectAttempt = 0
    private var bindingPersistenceEmitted = false

    var isExerciseActive: Bool { exerciseIsActive }
    private(set) var isAwaitingReconnectDisconnect = false

    mutating func start(_ kind: WhoopOperationKind, hasBoundPeripheral: Bool) -> Int {
        generation &+= 1
        self.kind = kind
        shouldPersistBinding = false
        bindingPersistenceEmitted = false
        exerciseIsActive = false
        reconnectAttempt = 0
        isAwaitingReconnectDisconnect = false
        if kind == .preflight && !hasBoundPeripheral {
            state = .failed(.boundPeripheralUnavailable)
        } else {
            state = .waitingForBluetooth
        }
        return generation
    }

    mutating func cancel() {
        generation &+= 1
        kind = nil
        shouldPersistBinding = false
        bindingPersistenceEmitted = false
        exerciseIsActive = false
        reconnectAttempt = 0
        isAwaitingReconnectDisconnect = false
        state = .idle
    }

    mutating func invalidateGeneration() {
        generation &+= 1
    }

    mutating func consumeBindingPersistence() -> Bool {
        let shouldPersist = shouldPersistBinding
        shouldPersistBinding = false
        if shouldPersist { bindingPersistenceEmitted = true }
        return shouldPersist
    }

    mutating func selectCandidate(
        isWhoop: Bool,
        matchesBoundIdentifier: Bool,
        generation eventGeneration: Int
    ) -> Bool {
        guard eventGeneration == generation else { return false }
        switch state {
        case .scanning, .retrievingBoundPeripheral:
            break
        default:
            return false
        }

        let accepted = kind == .settingsBinding ? isWhoop : matchesBoundIdentifier
        guard accepted else { return false }
        state = .connecting
        return true
    }

    mutating func handle(_ event: WhoopOperationEvent, generation eventGeneration: Int) {
        guard eventGeneration == generation else { return }

        switch event {
        case .bluetoothUnavailable(let failure):
            isAwaitingReconnectDisconnect = false
            state = .failed(failure)
        case .scanTimedOut:
            isAwaitingReconnectDisconnect = false
            state = .failed(.scanTimedOut)
        case .firstSampleTimedOut:
            isAwaitingReconnectDisconnect = false
            state = .failed(.firstSampleTimedOut)
        case .connectionFailed:
            isAwaitingReconnectDisconnect = false
            state = .failed(.connectionFailed)
        case .serviceDiscoveryFailed:
            isAwaitingReconnectDisconnect = false
            state = .failed(.serviceDiscoveryFailed)
        case .characteristicDiscoveryFailed:
            isAwaitingReconnectDisconnect = false
            state = .failed(.characteristicDiscoveryFailed)
        case .subscriptionFailed:
            isAwaitingReconnectDisconnect = false
            state = .failed(.subscriptionFailed)
        case .reconnectWindowExpired:
            if exerciseIsActive {
                isAwaitingReconnectDisconnect = false
                state = .failed(.reconnectWindowExpired)
            }
        case .readyLeaseExpired:
            if case .ready = state { state = .failed(.readyLeaseExpired) }
        case .bluetoothReady:
            state = kind == .settingsBinding ? .scanning : .retrievingBoundPeripheral
        case .scanStarted:
            state = .scanning
        case .candidateDiscovered(let isWhoop, let matchesBoundIdentifier):
            _ = selectCandidate(
                isWhoop: isWhoop,
                matchesBoundIdentifier: matchesBoundIdentifier,
                generation: eventGeneration
            )
        case .connected:
            state = .discoveringService
        case .heartRateServiceDiscovered:
            state = .discoveringCharacteristic
        case .measurementCharacteristicDiscovered:
            state = .subscribing
        case .subscribed:
            state = .waitingForFirstSample
        case .sample(let bpm):
            switch state {
            case .waitingForFirstSample, .ready, .streaming, .reconnecting:
                break
            default:
                return
            }
            guard bpm > 0 else { return }
            if kind == .settingsBinding, !bindingPersistenceEmitted {
                shouldPersistBinding = true
            }
            isAwaitingReconnectDisconnect = false
            state = exerciseIsActive ? .streaming(bpm: bpm) : .ready(bpm: bpm)
        case .exerciseActivated:
            guard case .ready(let bpm) = state else { return }
            exerciseIsActive = true
            state = .streaming(bpm: bpm)
        case .streamStale:
            guard exerciseIsActive, case .streaming = state else { return }
            reconnectAttempt = 1
            isAwaitingReconnectDisconnect = true
            state = .reconnecting(attempt: reconnectAttempt)
        case .disconnected:
            guard exerciseIsActive else {
                state = .failed(.disconnected)
                return
            }
            reconnectAttempt = 1
            isAwaitingReconnectDisconnect = false
            state = .reconnecting(attempt: reconnectAttempt)
        case .reconnectAttemptFailed:
            guard exerciseIsActive, reconnectAttempt > 0 else {
                isAwaitingReconnectDisconnect = false
                state = .failed(.connectionFailed)
                return
            }
            isAwaitingReconnectDisconnect = false
            if reconnectAttempt < 2 {
                reconnectAttempt += 1
                state = .reconnecting(attempt: reconnectAttempt)
            } else {
                state = .failed(.reconnectExhausted)
            }
        case .reconnectSetupFailed:
            guard exerciseIsActive, reconnectAttempt > 0 else {
                isAwaitingReconnectDisconnect = false
                state = .failed(.connectionFailed)
                return
            }
            if reconnectAttempt < 2 {
                reconnectAttempt += 1
                isAwaitingReconnectDisconnect = true
                state = .reconnecting(attempt: reconnectAttempt)
            } else {
                isAwaitingReconnectDisconnect = false
                state = .failed(.reconnectExhausted)
            }
        case .reconnectDisconnectCompleted:
            guard isAwaitingReconnectDisconnect else { return }
            isAwaitingReconnectDisconnect = false
            state = .reconnecting(attempt: reconnectAttempt)
        }
    }
}

// MARK: - Current-network permission and lookup

enum LocationPermissionState: Equatable {
    case notDetermined
    case denied
    case restricted
    case authorised
}

enum HomeNetworkAccessPolicy {
    static func mayReadCurrentSSID(permission: LocationPermissionState) -> Bool {
        permission == .authorised
    }

    static func shouldRequestPermissionFromSettings(permission: LocationPermissionState) -> Bool {
        permission == .notDetermined
    }

    static func status(
        permission: LocationPermissionState,
        currentSSID: String?
    ) -> HomeNetworkStatus {
        switch permission {
        case .notDetermined: return .needsPermission
        case .denied: return .denied
        case .restricted: return .restricted
        case .authorised:
            guard let currentSSID, !currentSSID.isEmpty else { return .unavailable }
            return .available(ssid: currentSSID)
        }
    }
}

enum HomeNetworkStatus: Equatable {
    case notChecked
    case needsPermission
    case denied
    case restricted
    case unavailable
    case available(ssid: String)

    var statusText: String {
        switch self {
        case .notChecked: return "Home network not checked"
        case .needsPermission: return "Location permission is needed to check the current Wi-Fi network"
        case .denied: return "Location permission is denied"
        case .restricted: return "Location permission is restricted"
        case .unavailable: return "Current Wi-Fi network is unavailable"
        case .available(let ssid): return "Current Wi-Fi: \(ssid)"
        }
    }

    var permissionSettingsDestination: PermissionSettingsDestination? {
        switch self {
        case .needsPermission, .denied, .restricted: return .location
        default: return nil
        }
    }
}

final class HomeNetworkService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var status: HomeNetworkStatus = .notChecked

    private let locationManager: CLLocationManager
    private let currentSSID: () -> String?

    override convenience init() {
        self.init(
            locationManager: CLLocationManager(),
            currentSSID: { CWWiFiClient.shared().interface()?.ssid() }
        )
    }

    init(locationManager: CLLocationManager, currentSSID: @escaping () -> String?) {
        self.locationManager = locationManager
        self.currentSSID = currentSSID
        super.init()
        locationManager.delegate = self
    }

    var permission: LocationPermissionState {
        Self.permissionState(for: locationManager.authorizationStatus)
    }

    /// Safe for eligibility checks: this never requests permission and reads
    /// only the associated interface after an existing grant is confirmed.
    @discardableResult
    func refreshWithoutPrompt() -> String? {
        let permission = permission
        let ssid = HomeNetworkAccessPolicy.mayReadCurrentSSID(permission: permission)
            ? currentSSID()
            : nil
        let newStatus = HomeNetworkAccessPolicy.status(permission: permission, currentSSID: ssid)
        if status != newStatus { status = newStatus }
        guard case .available(let currentSSID) = newStatus else { return nil }
        return currentSSID
    }

    /// Called only by the foreground Settings action.
    func requestAccessFromSettings() {
        if HomeNetworkAccessPolicy.shouldRequestPermissionFromSettings(permission: permission) {
            status = .needsPermission
            locationManager.requestWhenInUseAuthorization()
        } else {
            _ = refreshWithoutPrompt()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        _ = refreshWithoutPrompt()
    }

    private static func permissionState(for status: CLAuthorizationStatus) -> LocationPermissionState {
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .restricted: return .restricted
        case .authorizedAlways, .authorizedWhenInUse: return .authorised
        @unknown default: return .restricted
        }
    }
}

// MARK: - Injectable monotonic timers

protocol WhoopScheduledTask: AnyObject {
    func cancel()
}

protocol WhoopScheduling: AnyObject {
    var now: TimeInterval { get }
    func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) -> WhoopScheduledTask
}

extension DispatchWorkItem: WhoopScheduledTask {}

final class MainQueueWhoopScheduler: WhoopScheduling {
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) -> WhoopScheduledTask {
        let item = DispatchWorkItem(block: action)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        return item
    }
}

// MARK: - Standard Heart Rate Service client

final class WhoopHeartRateClient: NSObject, ObservableObject {
    static let heartRateServiceUUID = CBUUID(string: "180D")
    static let measurementCharacteristicUUID = CBUUID(string: "2A37")

    #if DEBUG
    private static let bindingKey = "debug.exercise.whoop.boundPeripheralIdentifier"
    #else
    private static let bindingKey = "exercise.whoop.boundPeripheralIdentifier"
    #endif

    @Published private(set) var state: WhoopOperationState = .idle
    @Published private(set) var boundIdentifier: UUID?

    private let defaults: UserDefaults
    private let scheduler: WhoopScheduling
    private var stateMachine = WhoopOperationStateMachine()
    private var operation: WhoopOperationKind?
    private var central: CBCentralManager?
    private var activePeripheral: CBPeripheral?
    private var measurementCharacteristic: CBCharacteristic?
    private var scanTask: WhoopScheduledTask?
    private var firstSampleTask: WhoopScheduledTask?
    private var readyLeaseTask: WhoopScheduledTask?
    private var reconnectWindowTask: WhoopScheduledTask?
    private var sampleFreshnessTask: WhoopScheduledTask?
    private var reconnectStartedAt: TimeInterval?

    override convenience init() {
        self.init(defaults: .standard, scheduler: MainQueueWhoopScheduler())
    }

    init(defaults: UserDefaults, scheduler: WhoopScheduling) {
        self.defaults = defaults
        self.scheduler = scheduler
        self.boundIdentifier = defaults.string(forKey: Self.bindingKey).flatMap(UUID.init(uuidString:))
        super.init()
    }

    var statusText: String { state.statusText }
    var hasBinding: Bool { boundIdentifier != nil }
    var hasBluetoothPermission: Bool { CBCentralManager.authorization == .allowedAlways }
    var activeOperationKind: WhoopOperationKind? { operation }

    /// Explicit Settings-only entry point. Constructing the central manager
    /// here is what may prompt for Bluetooth access.
    func startSettingsBinding() {
        begin(.settingsBinding)
    }

    /// Due-alert code may call this only after all non-Bluetooth eligibility
    /// checks pass. It refuses to construct a manager without an existing
    /// Bluetooth grant and never name-binds a replacement.
    func startPreflight() {
        guard boundIdentifier != nil else {
            publishImmediateFailure(.boundPeripheralUnavailable, kind: .preflight)
            return
        }
        guard hasBluetoothPermission else {
            publishImmediateFailure(.unauthorised, kind: .preflight)
            return
        }
        begin(.preflight)
    }

    func beginExerciseStreaming() {
        guard let generation = activeGeneration else { return }
        readyLeaseTask?.cancel()
        readyLeaseTask = nil
        stateMachine.handle(.exerciseActivated, generation: generation)
        publishState()
        if case .streaming = state {
            startSampleFreshnessTimeout(generation: generation)
        }
    }

    func cancel() {
        stateMachine.cancel()
        publishState()
        operation = nil
        stopPlatformResources()
    }

    func forgetBinding() {
        cancel()
        defaults.removeObject(forKey: Self.bindingKey)
        boundIdentifier = nil
    }

    private var activeGeneration: Int? {
        guard operation != nil else { return nil }
        return stateMachine.generation
    }

    private func begin(_ kind: WhoopOperationKind) {
        cancel()
        operation = kind
        let generation = stateMachine.start(kind, hasBoundPeripheral: boundIdentifier != nil)
        publishState()
        guard case .failed = state else {
            firstSampleTask = scheduler.schedule(after: WhoopTiming.firstSampleTimeout) { [weak self] in
                self?.firstSampleTimedOut(generation: generation)
            }
            central = CBCentralManager(
                delegate: self,
                queue: .main,
                options: [CBCentralManagerOptionShowPowerAlertKey: false]
            )
            return
        }
        operation = nil
    }

    private func publishImmediateFailure(_ failure: WhoopFailure, kind: WhoopOperationKind) {
        cancel()
        operation = kind
        let generation = stateMachine.start(kind, hasBoundPeripheral: boundIdentifier != nil)
        stateMachine.handle(.bluetoothUnavailable(failure), generation: generation)
        stateMachine.invalidateGeneration()
        publishState()
        operation = nil
    }

    private func publishState() {
        let newState = stateMachine.state
        if state != newState { state = newState }
    }

    private func startScan(generation: Int) {
        guard generation == activeGeneration, let central else { return }
        stateMachine.handle(.scanStarted, generation: generation)
        publishState()
        central.scanForPeripherals(withServices: [Self.heartRateServiceUUID], options: nil)
        scanTask?.cancel()
        scanTask = scheduler.schedule(after: WhoopTiming.scanTimeout) { [weak self] in
            self?.scanTimedOut(generation: generation)
        }
    }

    private func locateBoundPeripheral(generation: Int) {
        guard generation == activeGeneration, let central, let boundIdentifier else { return }
        if let peripheral = central.retrievePeripherals(withIdentifiers: [boundIdentifier]).first {
            accept(peripheral, isWhoop: true, matchesBoundIdentifier: true, generation: generation)
            return
        }
        if let peripheral = central.retrieveConnectedPeripherals(withServices: [Self.heartRateServiceUUID])
            .first(where: { $0.identifier == boundIdentifier }) {
            accept(peripheral, isWhoop: true, matchesBoundIdentifier: true, generation: generation)
            return
        }
        startScan(generation: generation)
    }

    private func accept(
        _ peripheral: CBPeripheral,
        isWhoop: Bool,
        matchesBoundIdentifier: Bool,
        generation: Int
    ) {
        guard generation == activeGeneration, let central, activePeripheral == nil else { return }
        guard stateMachine.selectCandidate(
            isWhoop: isWhoop,
            matchesBoundIdentifier: matchesBoundIdentifier,
            generation: generation
        ) else { return }
        publishState()
        central.stopScan()
        scanTask?.cancel()
        scanTask = nil
        activePeripheral = peripheral
        peripheral.delegate = self
        central.connect(peripheral, options: nil)
    }

    private func completeWithFailure(_ event: WhoopOperationEvent, generation: Int) {
        guard generation == activeGeneration else { return }
        stateMachine.handle(event, generation: generation)
        stateMachine.invalidateGeneration()
        publishState()
        operation = nil
        stopPlatformResources()
    }

    private func scanTimedOut(generation: Int) {
        guard generation == activeGeneration, case .scanning = state else { return }
        completeWithFailure(.scanTimedOut, generation: generation)
    }

    private func firstSampleTimedOut(generation: Int) {
        guard generation == activeGeneration else { return }
        switch state {
        case .ready, .streaming, .failed, .idle:
            return
        default:
            completeWithFailure(.firstSampleTimedOut, generation: generation)
        }
    }

    private func startReadyLease(generation: Int) {
        guard readyLeaseTask == nil else { return }
        readyLeaseTask = scheduler.schedule(after: WhoopTiming.readyLease) { [weak self] in
            guard let self, generation == self.activeGeneration else { return }
            self.completeWithFailure(.readyLeaseExpired, generation: generation)
        }
    }

    private func startReconnectWindow(generation: Int) {
        guard reconnectStartedAt == nil else { return }
        reconnectStartedAt = scheduler.now
        reconnectWindowTask = scheduler.schedule(after: WhoopTiming.reconnectWindow) { [weak self] in
            guard let self, generation == self.activeGeneration else { return }
            self.completeWithFailure(.reconnectWindowExpired, generation: generation)
        }
    }

    private func startSampleFreshnessTimeout(generation: Int) {
        sampleFreshnessTask?.cancel()
        sampleFreshnessTask = scheduler.schedule(after: ExerciseProgressAccumulator.maximumSampleGap) { [weak self] in
            self?.streamBecameStale(generation: generation)
        }
    }

    private func streamBecameStale(generation: Int) {
        guard generation == activeGeneration, case .streaming = state else { return }
        stateMachine.handle(.streamStale, generation: generation)
        publishState()
        guard stateMachine.isAwaitingReconnectDisconnect,
              let central,
              let activePeripheral else {
            completeWithFailure(.reconnectWindowExpired, generation: generation)
            return
        }
        startReconnectWindow(generation: generation)
        if let characteristic = measurementCharacteristic, characteristic.isNotifying {
            activePeripheral.setNotifyValue(false, for: characteristic)
        }
        measurementCharacteristic = nil
        central.cancelPeripheralConnection(activePeripheral)
    }

    private func reconnect(generation: Int) {
        guard generation == activeGeneration,
              let central,
              let activePeripheral,
              reconnectStartedAt.map({ scheduler.now - $0 < WhoopTiming.reconnectWindow }) == true else {
            completeWithFailure(.reconnectWindowExpired, generation: generation)
            return
        }
        central.connect(activePeripheral, options: nil)
    }

    private func reconnectAttemptFailed(generation: Int) {
        guard generation == activeGeneration else { return }
        stateMachine.handle(.reconnectAttemptFailed, generation: generation)
        publishState()
        if case .reconnecting = state {
            reconnect(generation: generation)
        } else {
            stateMachine.invalidateGeneration()
            operation = nil
            stopPlatformResources()
        }
    }

    private func failSetupOrScheduleReconnect(_ event: WhoopOperationEvent, generation: Int) {
        guard stateMachine.isExerciseActive, reconnectStartedAt != nil else {
            completeWithFailure(event, generation: generation)
            return
        }

        stateMachine.handle(.reconnectSetupFailed, generation: generation)
        publishState()
        guard stateMachine.isAwaitingReconnectDisconnect,
              let central,
              let activePeripheral else {
            stateMachine.invalidateGeneration()
            operation = nil
            stopPlatformResources()
            return
        }

        if let characteristic = measurementCharacteristic, characteristic.isNotifying {
            activePeripheral.setNotifyValue(false, for: characteristic)
        }
        measurementCharacteristic = nil
        central.cancelPeripheralConnection(activePeripheral)
    }

    private func stopPlatformResources() {
        scanTask?.cancel()
        firstSampleTask?.cancel()
        readyLeaseTask?.cancel()
        reconnectWindowTask?.cancel()
        sampleFreshnessTask?.cancel()
        scanTask = nil
        firstSampleTask = nil
        readyLeaseTask = nil
        reconnectWindowTask = nil
        sampleFreshnessTask = nil
        reconnectStartedAt = nil

        central?.stopScan()
        if let peripheral = activePeripheral, let characteristic = measurementCharacteristic,
           characteristic.isNotifying {
            peripheral.setNotifyValue(false, for: characteristic)
        }
        if let peripheral = activePeripheral {
            central?.cancelPeripheralConnection(peripheral)
        }
        activePeripheral?.delegate = nil
        measurementCharacteristic = nil
        activePeripheral = nil
        central?.delegate = nil
        central = nil
    }

    private static func isWhoop(_ peripheral: CBPeripheral, advertisementData: [String: Any]) -> Bool {
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        return [peripheral.name, advertisedName]
            .compactMap { $0?.uppercased() }
            .contains { $0.contains("WHOOP") }
    }
}

extension WhoopHeartRateClient: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central === self.central, let generation = activeGeneration else { return }
        switch central.state {
        case .poweredOn:
            stateMachine.handle(.bluetoothReady, generation: generation)
            publishState()
            if operation == .settingsBinding {
                startScan(generation: generation)
            } else {
                locateBoundPeripheral(generation: generation)
            }
        case .poweredOff:
            completeWithFailure(.bluetoothUnavailable(.poweredOff), generation: generation)
        case .unsupported:
            completeWithFailure(.bluetoothUnavailable(.unsupported), generation: generation)
        case .unauthorized:
            completeWithFailure(.bluetoothUnavailable(.unauthorised), generation: generation)
        case .resetting, .unknown:
            completeWithFailure(.bluetoothUnavailable(.bluetoothUnavailable), generation: generation)
        @unknown default:
            completeWithFailure(.bluetoothUnavailable(.bluetoothUnavailable), generation: generation)
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard central === self.central, let generation = activeGeneration else { return }
        let isWhoop = Self.isWhoop(peripheral, advertisementData: advertisementData)
        let matchesBoundIdentifier = peripheral.identifier == boundIdentifier
        accept(
            peripheral,
            isWhoop: isWhoop,
            matchesBoundIdentifier: matchesBoundIdentifier,
            generation: generation
        )
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard central === self.central, peripheral === activePeripheral,
              let generation = activeGeneration else { return }
        stateMachine.handle(.connected, generation: generation)
        publishState()
        peripheral.discoverServices([Self.heartRateServiceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard central === self.central, peripheral === activePeripheral,
              let generation = activeGeneration else { return }
        if case .reconnecting = state {
            reconnectAttemptFailed(generation: generation)
        } else {
            completeWithFailure(.connectionFailed, generation: generation)
        }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard central === self.central, peripheral === activePeripheral,
              let generation = activeGeneration else { return }
        if stateMachine.isAwaitingReconnectDisconnect {
            stateMachine.handle(.reconnectDisconnectCompleted, generation: generation)
            publishState()
            reconnect(generation: generation)
            return
        }
        if reconnectStartedAt != nil {
            reconnectAttemptFailed(generation: generation)
            return
        }
        guard stateMachine.isExerciseActive else {
            completeWithFailure(.disconnected, generation: generation)
            return
        }
        stateMachine.handle(.disconnected, generation: generation)
        publishState()
        if case .reconnecting = state {
            measurementCharacteristic = nil
            startReconnectWindow(generation: generation)
            reconnect(generation: generation)
        } else {
            operation = nil
            stopPlatformResources()
        }
    }
}

extension WhoopHeartRateClient: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === activePeripheral, let generation = activeGeneration else { return }
        guard error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == Self.heartRateServiceUUID }) else {
            failSetupOrScheduleReconnect(.serviceDiscoveryFailed, generation: generation)
            return
        }
        stateMachine.handle(.heartRateServiceDiscovered, generation: generation)
        publishState()
        peripheral.discoverCharacteristics([Self.measurementCharacteristicUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === activePeripheral, let generation = activeGeneration else { return }
        guard error == nil,
              let characteristic = service.characteristics?.first(where: {
                  $0.uuid == Self.measurementCharacteristicUUID
              }) else {
            failSetupOrScheduleReconnect(.characteristicDiscoveryFailed, generation: generation)
            return
        }
        measurementCharacteristic = characteristic
        stateMachine.handle(.measurementCharacteristicDiscovered, generation: generation)
        publishState()
        peripheral.setNotifyValue(true, for: characteristic)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === activePeripheral, characteristic === measurementCharacteristic,
              let generation = activeGeneration else { return }
        guard error == nil, characteristic.isNotifying else {
            failSetupOrScheduleReconnect(.subscriptionFailed, generation: generation)
            return
        }
        stateMachine.handle(.subscribed, generation: generation)
        publishState()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === activePeripheral, characteristic === measurementCharacteristic,
              let generation = activeGeneration, error == nil,
              let value = characteristic.value,
              let bpm = HeartRateMeasurementParser.parse(value) else { return }

        firstSampleTask?.cancel()
        firstSampleTask = nil
        let wasBinding = operation == .settingsBinding
        stateMachine.handle(.sample(bpm), generation: generation)
        if wasBinding, stateMachine.consumeBindingPersistence() {
            defaults.set(peripheral.identifier.uuidString, forKey: Self.bindingKey)
            boundIdentifier = peripheral.identifier
        }
        publishState()
        if case .ready = state {
            startReadyLease(generation: generation)
        } else if case .streaming = state {
            startSampleFreshnessTimeout(generation: generation)
            reconnectWindowTask?.cancel()
            reconnectWindowTask = nil
            reconnectStartedAt = nil
        }
    }
}
