import Foundation

struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

func expect(_ condition: Bool, _ message: String) throws {
    if !condition {
        throw TestFailure(description: message)
    }
}

func expectEqual<T: Equatable>(_ actual: T, _ expected: T, _ message: String) throws {
    if actual != expected {
        throw TestFailure(description: "\(message): expected \(expected), got \(actual)")
    }
}

func expectClose(_ actual: Double, _ expected: Double, _ message: String, tolerance: Double = 0.001) throws {
    if abs(actual - expected) > tolerance {
        throw TestFailure(description: "\(message): expected \(expected), got \(actual)")
    }
}

func isolatedDefaults() -> UserDefaults {
    let suiteName = "is.pjh.so-break.tests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
}

final class FakeWhoopScheduledTask: WhoopScheduledTask {
    var isCancelled = false
    func cancel() { isCancelled = true }
}

final class FakeWhoopScheduler: WhoopScheduling {
    struct Entry {
        let deadline: TimeInterval
        let task: FakeWhoopScheduledTask
        let action: () -> Void
    }

    private(set) var now: TimeInterval = 0
    private var entries: [Entry] = []

    func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) -> WhoopScheduledTask {
        let task = FakeWhoopScheduledTask()
        entries.append(Entry(deadline: now + delay, task: task, action: action))
        return task
    }

    func advance(by interval: TimeInterval) {
        now += interval
        let due = entries.filter { $0.deadline <= now }
        entries.removeAll { $0.deadline <= now }
        due.filter { !$0.task.isCancelled }.forEach { $0.action() }
    }
}

@main
struct SettingsBehaviorTestRunner {
    static func main() {
        let tests: [(String, () throws -> Void)] = [
            ("defaults match release timing", testDefaults),
            ("settings persist and reload", testPersistence),
            ("reset restores defaults", testReset),
            ("amber lead clamps below work duration", testAmberLeadClamp),
            ("corrupted numeric defaults are sanitised", testCorruptedDefaults),
            ("lock reset floor clamps to 5 minutes", testLockResetFloor),
            ("weakening classifier flags weakening changes", testWeakeningClassifier),
            ("weakening classifier ignores strengthening changes", testStrengtheningChanges),
            ("exercise defaults and reset are durable", testExerciseDefaultsAndReset),
            ("exercise settings persist and sanitise", testExercisePersistenceAndSanitisation),
            ("exercise settings bypass the weakening gate", testExerciseSettingsBypassGate),
            ("exercise eligibility uses quota; forcing uses the exact home SSID", testExerciseEligibility),
            ("exercise ledger persists and follows the local day", testExerciseLedger),
            ("exercise ledger clamps corruption without following quota", testExerciseLedgerCorruptionAndQuota),
            ("completed exercise history is structured and idempotent", testExerciseHistory),
            ("exercise progress is cumulative, bounded and exactly once", testExerciseProgress),
            ("exercise light tier credits nested zones and completes either way", testExerciseLightTierProgress),
            ("exercise configuration sanitises the light tier", testExerciseLightTierConfiguration),
            ("exercise lifecycle preserves the due alert and completes once", testExerciseLifecycle),
            ("exercise session pause preserves progress and breaks sample continuity", testExerciseSessionPauseAndResume),
            ("exercise terminal paths restore or leave the due flow correctly", testExerciseTerminalPaths),
            ("exercise completion journal reconciles idempotently", testExerciseCompletionRecovery),
            ("completed exercise resets the persisted work cycle", testCompletedExerciseWorkCycle),
            ("heart-rate payloads parse both standard formats", testHeartRateParser),
            ("WHOOP setup state machine binds only after a valid sample", testWhoopBindingStateMachine),
            ("WHOOP candidate selection is one shot", testWhoopCandidateSelectionIsOneShot),
            ("WHOOP state machine fails distinctly and ignores stale generations", testWhoopFailureAndCancellationStateMachine),
            ("WHOOP reconnect and ready lease are bounded", testWhoopReconnectAndLeaseStateMachine),
            ("WHOOP post-connect setup failure waits for disconnect", testWhoopReconnectSetupFailure),
            ("WHOOP timer seam is monotonic and cancellable", testWhoopScheduler),
            ("SSID access is explicit and fail closed", testSSIDAccessPolicy),
            ("permission failures route to the relevant settings pane", testPermissionSettingsDestinations),
            ("launch decision resumes after quick relaunch", testLaunchDecisionQuickRelaunch),
            ("launch decision resets after long dead gap", testLaunchDecisionLongGap),
            ("launch decision handles locked-at-death cases", testLaunchDecisionLocked),
            ("launch decision waits out a currently locked screen", testLaunchDecisionWhileScreenLocked),
            ("a short lock keeps the snooze escalation", testSnoozeSurvivesShortLock),
            ("launch decision resets on missing or bad state", testLaunchDecisionBadState),
            ("challenge prompt draws distinct known words", testChallengePrompt),
        ]

        var passed = 0
        var failures: [String] = []

        for (name, test) in tests {
            do {
                try test()
                passed += 1
            } catch {
                failures.append("\(name): \(error)")
            }
        }

        print("")
        print("Settings behaviour test results")
        print("===============================")
        print("\(tests.count) tests, \(passed) passed, \(failures.count) failed")

        if failures.isEmpty {
            print("All settings behaviour tests passed!")
            exit(0)
        }

        print("")
        print("Failures:")
        for failure in failures {
            print("  FAIL \(failure)")
        }
        exit(1)
    }

    static func testDefaults() throws {
        let settings = AppSettings(defaults: isolatedDefaults())
        try expectClose(settings.workDuration, 3600, "Default work duration")
        try expectClose(settings.amberLeadTime, 300, "Default amber lead")
        try expectClose(settings.snoozeDuration, 600, "Default first snooze")
        try expectClose(settings.shortSnoozeDuration, 300, "Default second snooze")
        try expectClose(settings.thirdSnoozeDuration, 180, "Default third snooze")
        try expectClose(settings.persistentSnoozeDuration, 60, "Default later snooze")
        try expectEqual(settings.mediaDeferralEnabled, true, "Media deferral default")
        try expectEqual(settings.soundEnabled, true, "Sound default")
    }

    static func testPersistence() throws {
        let defaults = isolatedDefaults()
        let settings = AppSettings(defaults: defaults)
        settings.workDurationMinutes = 35
        settings.firstSnoozeMinutes = 12
        settings.soundEnabled = false

        let reloaded = AppSettings(defaults: defaults)
        try expectClose(reloaded.workDuration, 2100, "Persisted work duration")
        try expectClose(reloaded.snoozeDuration, 720, "Persisted snooze duration")
        try expectEqual(reloaded.soundEnabled, false, "Persisted sound setting")
    }

    static func testReset() throws {
        let settings = AppSettings(defaults: isolatedDefaults())
        settings.workDurationMinutes = 25
        settings.mediaDeferralEnabled = false
        settings.soundEnabled = false
        settings.resetToDefaults()

        try expectClose(settings.workDuration, 3600, "Reset work duration")
        try expectEqual(settings.mediaDeferralEnabled, true, "Reset media deferral")
        try expectEqual(settings.soundEnabled, true, "Reset sound")
    }

    static func testAmberLeadClamp() throws {
        let settings = AppSettings(defaults: isolatedDefaults())
        settings.workDurationMinutes = 10
        settings.amberLeadMinutes = 30

        try expectClose(settings.workDuration, 600, "Short work duration")
        try expectClose(settings.amberLeadTime, 599, "Amber lead clamps below work duration")
    }

    static func testCorruptedDefaults() throws {
        let defaults = isolatedDefaults()
        defaults.set(Double.nan, forKey: "settings.workDurationMinutes")
        defaults.set(Double.infinity, forKey: "settings.shortPomodoroMinutes")
        defaults.set(-10, forKey: "settings.firstSnoozeMinutes")
        defaults.set(999, forKey: "settings.mediaHoldoffMinutes")

        let settings = AppSettings(defaults: defaults)
        try expectClose(settings.workDuration, 3600, "NaN work duration falls back")
        try expectEqual(settings.shortPomodoroMinutesInt, 25, "Infinite pomodoro falls back")
        try expectClose(settings.snoozeDuration, 60, "Negative snooze clamps to lower bound")
        try expectClose(settings.mediaHoldoffReleaseDelay, 900, "Huge media holdoff clamps to upper bound")
        try expect(settings.shortPomodoroMinutesInt > 0, "Pomodoro minutes remain positive")
    }

    static func testLockResetFloor() throws {
        let defaults = isolatedDefaults()
        defaults.set(1, forKey: "settings.lockResetMinutes")

        let settings = AppSettings(defaults: defaults)
        try expectClose(settings.lockResetMinutes, 5, "Stored 1 min clamps to the 5 min floor")
        try expectClose(settings.lockResetThreshold, 300, "Threshold respects the floor in seconds")
    }

    static func testWeakeningClassifier() throws {
        let base = SettingsSnapshot(from: AppSettings(defaults: isolatedDefaults()))

        var draft = base
        draft.workDurationMinutes += 30
        draft.firstSnoozeConfirmationSeconds -= 2
        draft.soundEnabled = false
        let changes = SettingsGate.weakeningChanges(from: base, to: draft)
        try expectEqual(changes.count, 3, "Three weakening changes flagged")
        try expect(changes.contains { $0.hasPrefix("Break reminder after") }, "Longer work duration weakens")
        try expect(changes.contains { $0.hasPrefix("First snooze unlock delay") }, "Shorter unlock delay weakens")
        try expect(changes.contains { $0.hasPrefix("Play reminder sounds") }, "Disabling sound weakens")

        var toggleDraft = base
        toggleDraft.mediaDeferralEnabled = true
        var noDeferral = base
        noDeferral.mediaDeferralEnabled = false
        let toggleChanges = SettingsGate.weakeningChanges(from: noDeferral, to: toggleDraft)
        try expectEqual(toggleChanges.count, 1, "Enabling media deferral weakens")
    }

    static func testStrengtheningChanges() throws {
        let base = SettingsSnapshot(from: AppSettings(defaults: isolatedDefaults()))

        var draft = base
        draft.workDurationMinutes -= 20
        draft.firstSnoozeMinutes -= 5
        draft.firstSnoozeConfirmationSeconds += 10
        draft.lockResetMinutes += 5
        draft.amberLeadMinutes += 10  // ungated either way
        let changes = SettingsGate.weakeningChanges(from: base, to: draft)
        try expectEqual(changes.count, 0, "Strengthening and neutral changes need no challenge")

        let unchanged = SettingsGate.weakeningChanges(from: base, to: base)
        try expectEqual(unchanged.count, 0, "No changes, no challenge")
    }

    static func testExerciseDefaultsAndReset() throws {
        let settings = AppSettings(defaults: isolatedDefaults())
        try expectEqual(settings.exerciseEnabled, true, "Exercise is on by default")
        try expectEqual(settings.exerciseAllowedSSIDs, ["EXAMPLEWIFI"], "Home allow-list default")
        try expectEqual(settings.exerciseDailyQuota, 3, "Daily quota default")
        try expectEqual(settings.exerciseTargetBPM, 100, "Target BPM default")
        try expectEqual(settings.exerciseQualifyingSeconds, 60, "Qualifying duration default")
        try expectEqual(ExerciseConfiguration.sessionDurationLimit, 900, "Exercise sessions pause after 15 minutes")

        settings.exerciseEnabled = true
        settings.exerciseAllowedSSIDs = ["OTHER"]
        settings.exerciseDailyQuota = 8
        settings.exerciseTargetBPM = 140
        settings.exerciseQualifyingSeconds = 90
        settings.resetToDefaults()

        try expectEqual(settings.exerciseEnabled, true, "Reset enables exercise")
        try expectEqual(settings.exerciseAllowedSSIDs, ["EXAMPLEWIFI"], "Reset restores allow-list")
        try expectEqual(settings.exerciseDailyQuota, 3, "Reset restores quota")
        try expectEqual(settings.exerciseTargetBPM, 100, "Reset restores target")
        try expectEqual(settings.exerciseQualifyingSeconds, 60, "Reset restores duration")
    }

    static func testExercisePersistenceAndSanitisation() throws {
        let defaults = isolatedDefaults()
        let settings = AppSettings(defaults: defaults)
        settings.exerciseEnabled = true
        settings.exerciseAllowedSSIDs = ["  EXAMPLEWIFI  ", "", "EXAMPLEWIFI", " examplewifi ", "\nOFFICE\t"]
        settings.exerciseDailyQuota = 7
        settings.exerciseTargetBPM = 115
        settings.exerciseQualifyingSeconds = 75

        let reloaded = AppSettings(defaults: defaults)
        try expectEqual(reloaded.exerciseEnabled, true, "Feature toggle persists")
        try expectEqual(reloaded.exerciseAllowedSSIDs, ["EXAMPLEWIFI", "examplewifi", "OFFICE"], "Allow-list trims, removes blanks and exact duplicates only")
        try expectEqual(reloaded.exerciseDailyQuota, 7, "Quota persists")
        try expectEqual(reloaded.exerciseTargetBPM, 115, "Target persists")
        try expectEqual(reloaded.exerciseQualifyingSeconds, 75, "Duration persists")

        defaults.set(-500, forKey: "settings.exerciseDailyQuota")
        defaults.set(Int.max, forKey: "settings.exerciseTargetBPM")
        defaults.set("corrupt", forKey: "settings.exerciseQualifyingSeconds")
        defaults.set([" ", "  HOME  ", "HOME"], forKey: "settings.exerciseAllowedSSIDs")
        let repaired = AppSettings(defaults: defaults)
        try expectEqual(repaired.exerciseDailyQuota, ExerciseConfiguration.dailyQuotaRange.lowerBound, "Corrupt quota clamps")
        try expectEqual(repaired.exerciseTargetBPM, ExerciseConfiguration.targetBPMRange.upperBound, "Corrupt BPM clamps")
        try expectEqual(repaired.exerciseQualifyingSeconds, ExerciseConfiguration.defaultQualifyingSeconds, "Wrong-type duration falls back")
        try expectEqual(repaired.exerciseAllowedSSIDs, ["HOME"], "Stored allow-list is sanitised")

        let hugeDuration = ExerciseConfiguration(qualifyingDuration: .greatestFiniteMagnitude)
        try expectEqual(hugeDuration.qualifyingDuration, TimeInterval(ExerciseConfiguration.qualifyingSecondsRange.upperBound), "Huge finite duration clamps without overflowing")

    }

    static func testExerciseSettingsBypassGate() throws {
        let settings = AppSettings(defaults: isolatedDefaults())
        let activeConfiguration = settings.exerciseConfiguration
        let base = SettingsSnapshot(from: settings)
        var draft = base
        draft.exerciseEnabled = true
        draft.exerciseAllowedSSIDs = ["OTHER"]
        draft.exerciseDailyQuota = 1
        draft.exerciseTargetBPM = 180
        draft.exerciseQualifyingSeconds = 300

        try expectEqual(SettingsGate.weakeningChanges(from: base, to: draft), [], "Exercise-only edits do not invoke the typing gate")
        draft.apply(to: settings)
        try expectEqual(activeConfiguration.targetBPM, 100, "In-flight target remains snapshotted")
        try expectEqual(activeConfiguration.qualifyingDuration, 60, "In-flight duration remains snapshotted")
        try expectEqual(settings.exerciseConfiguration.targetBPM, 180, "Future session sees new target")
        try expectEqual(settings.exerciseConfiguration.qualifyingDuration, 300, "Future session sees new duration")
    }

    static func testExerciseEligibility() throws {
        let enabled = ExerciseConfiguration(
            isEnabled: true,
            forceAtHome: true,
            allowedSSIDs: ["EXAMPLEWIFI"],
            dailyQuota: 4,
            targetBPM: 100,
            qualifyingDuration: 60
        )
        var disabled = enabled
        disabled.isEnabled = false

        try expectEqual(ExerciseEligibility.isEligible(configuration: disabled, completedBouts: 0), false, "Disabled feature is ineligible")
        try expectEqual(ExerciseEligibility.isEligible(configuration: enabled, completedBouts: 0), true, "Eligibility no longer depends on the network")
        try expectEqual(ExerciseEligibility.isEligible(configuration: enabled, completedBouts: 4), false, "Exhausted quota is ineligible")
        try expectEqual(ExerciseEligibility.isEligible(configuration: enabled, completedBouts: 3), true, "Below quota is eligible")

        var notForcing = enabled
        notForcing.forceAtHome = false
        try expectEqual(ExerciseEligibility.shouldForce(configuration: notForcing, currentSSID: "EXAMPLEWIFI"), false, "Forcing requires the setting to be on")
        try expectEqual(ExerciseEligibility.shouldForce(configuration: enabled, currentSSID: nil), false, "An unknown network never forces")
        try expectEqual(ExerciseEligibility.shouldForce(configuration: enabled, currentSSID: "examplewifi"), false, "Forcing SSID matching is case-sensitive")
        try expectEqual(ExerciseEligibility.shouldForce(configuration: enabled, currentSSID: "OTHER"), false, "An away network never forces")
        try expectEqual(ExerciseEligibility.shouldForce(configuration: enabled, currentSSID: "EXAMPLEWIFI"), true, "The exact home network forces when enabled")
    }

    static func testExerciseLedger() throws {
        let defaults = isolatedDefaults()
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let instant = utc.date(from: DateComponents(year: 2026, month: 8, day: 2, hour: 0, minute: 30))!

        let ledger = ExerciseDailyLedger(defaults: defaults, calendar: utc, now: { instant })
        try expectEqual(ledger.completedCount, 0, "Fresh ledger starts empty")
        try expectEqual(ledger.recordCompletedBout(), 1, "First completed bout is recorded")
        try expectEqual(ledger.recordCompletedBout(), 2, "Second completed bout is recorded")

        let relaunched = ExerciseDailyLedger(defaults: defaults, calendar: utc, now: { instant.addingTimeInterval(60) })
        try expectEqual(relaunched.completedCount, 2, "Count survives relaunch on the same local day")

        let nextDay = ExerciseDailyLedger(defaults: defaults, calendar: utc, now: { instant.addingTimeInterval(86_400) })
        try expectEqual(nextDay.completedCount, 0, "Count resets lazily on a new local day")

        let timezoneDefaults = isolatedDefaults()
        let utcLedger = ExerciseDailyLedger(defaults: timezoneDefaults, calendar: utc, now: { instant.addingTimeInterval(1_800) })
        _ = utcLedger.recordCompletedBout()
        var western = utc
        western.timeZone = TimeZone(secondsFromGMT: -2 * 3_600)!
        let changedLocalDay = ExerciseDailyLedger(defaults: timezoneDefaults, calendar: western, now: { instant.addingTimeInterval(1_800) })
        try expectEqual(changedLocalDay.completedCount, 0, "A time-zone change that changes the local day resets the count")

        let completionDefaults = isolatedDefaults()
        let completionDate = instant.addingTimeInterval(86_400)
        let completionLedger = ExerciseDailyLedger(defaults: completionDefaults, calendar: utc, now: { instant })
        try expectEqual(completionLedger.recordCompletedBout(at: completionDate), 1, "A cross-midnight bout is credited to its completion day")
        let completionDayRelaunch = ExerciseDailyLedger(defaults: completionDefaults, calendar: utc, now: { completionDate })
        try expectEqual(completionDayRelaunch.completedCount, 1, "Completion-day credit survives relaunch")

        let replayDefaults = isolatedDefaults()
        let currentDayLedger = ExerciseDailyLedger(defaults: replayDefaults, calendar: utc, now: { completionDate })
        try expectEqual(currentDayLedger.recordCompletedBout(), 1, "The current day begins with its own credit")
        let oldDay = ExerciseDailyLedger.localDayIdentifier(for: instant, calendar: utc)
        try expectEqual(
            currentDayLedger.ensureCompletedBoutIfCurrent(id: UUID(), completionDay: oldDay),
            nil,
            "A prior-day recovery entry is not reapplied to the daily ledger"
        )
        try expectEqual(currentDayLedger.completedCount, 1, "Prior-day replay cannot erase the current day's quota count")
    }

    static func testExerciseLedgerCorruptionAndQuota() throws {
        let defaults = isolatedDefaults()
        let now = Date(timeIntervalSince1970: 1_785_681_600)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let ledger = ExerciseDailyLedger(defaults: defaults, calendar: calendar, now: { now })
        _ = ledger.recordCompletedBout()
        _ = ledger.recordCompletedBout()

        let loweredQuota = ExerciseConfiguration(isEnabled: true, allowedSSIDs: ["EXAMPLEWIFI"], dailyQuota: 1, targetBPM: 100, qualifyingDuration: 60)
        try expectEqual(ledger.completedCount, 2, "Lowering quota does not rewrite the ledger")
        try expectEqual(ExerciseEligibility.isEligible(configuration: loweredQuota, completedBouts: ledger.completedCount), false, "Lowered quota is exhausted")

        let localDay = ExerciseDailyLedger.localDayIdentifier(for: now, calendar: calendar)
        let negativeData = try JSONSerialization.data(withJSONObject: [
            "localDay": localDay,
            "completedCount": -99,
        ])
        defaults.set(negativeData, forKey: ExerciseDailyLedger.recordKey)
        let negative = ExerciseDailyLedger(defaults: defaults, calendar: calendar, now: { now })
        try expectEqual(negative.completedCount, 0, "Negative persisted counts clamp to zero")

        let hugeData = try JSONSerialization.data(withJSONObject: [
            "localDay": localDay,
            "completedCount": Int.max,
        ])
        defaults.set(hugeData, forKey: ExerciseDailyLedger.recordKey)
        let huge = ExerciseDailyLedger(defaults: defaults, calendar: calendar, now: { now })
        try expectEqual(huge.completedCount, ExerciseDailyLedger.maximumCompletedCount, "Huge persisted counts clamp safely")
    }

    static func testExerciseHistory() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sobreak-history-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("exercise-history.json")
        let store = ExerciseHistoryStore(fileURL: fileURL)
        let firstStart = Date(timeIntervalSince1970: 1_785_681_600)
        let first = CompletedExerciseRecord(
            id: UUID(),
            startedAt: firstStart,
            completedAt: firstStart.addingTimeInterval(185),
            durationSeconds: 185,
            averageBPM: 91.25,
            heartRateSampleCount: 120,
            heartRateCoveredDurationSeconds: 180,
            completionTier: .steady,
            fastTargetBPM: 100,
            fastRequiredDurationSeconds: 60,
            fastQualifyingDurationSeconds: 12,
            steadyTargetBPM: 75,
            steadyRequiredDurationSeconds: 180,
            steadyQualifyingDurationSeconds: 180
        )
        let second = CompletedExerciseRecord(
            id: UUID(),
            startedAt: firstStart.addingTimeInterval(3_600),
            completedAt: firstStart.addingTimeInterval(3_665),
            durationSeconds: 65,
            averageBPM: 112.5,
            heartRateSampleCount: 62,
            heartRateCoveredDurationSeconds: 60,
            completionTier: .fast,
            fastTargetBPM: 100,
            fastRequiredDurationSeconds: 60,
            fastQualifyingDurationSeconds: 60,
            steadyTargetBPM: 75,
            steadyRequiredDurationSeconds: 180,
            steadyQualifyingDurationSeconds: 60
        )

        try expectEqual(store.ensureRecorded(second), true, "A completed bout is written")
        try expectEqual(store.ensureRecorded(first), true, "An earlier completed bout is also written")
        try expectEqual(store.ensureRecorded(first), true, "Replaying a completion is accepted idempotently")

        let relaunched = ExerciseHistoryStore(fileURL: fileURL)
        try expectEqual(relaunched.records, [first, second], "History survives relaunch, deduplicates and remains chronological")
        try expectEqual(relaunched.contains(id: first.id), true, "History can confirm a journalled bout is durable")

        let rawJSON = try String(contentsOf: fileURL, encoding: .utf8)
        try expect(rawJSON.contains("\"version\" : 1"), "History declares its schema version")
        try expect(rawJSON.contains("2026-"), "History stores import-friendly ISO-8601 timestamps")

        let corruptURL = directory.appendingPathComponent("corrupt-history.json")
        let corruptData = Data("not JSON".utf8)
        try corruptData.write(to: corruptURL)
        let corruptStore = ExerciseHistoryStore(fileURL: corruptURL)
        try expectEqual(corruptStore.ensureRecorded(first), false, "Corrupt history is not silently replaced")
        try expectEqual(try Data(contentsOf: corruptURL), corruptData, "A failed write preserves corrupt evidence for recovery")
    }

    static func testExerciseProgress() throws {
        var progress = ExerciseProgressAccumulator(targetBPM: 100, requiredDuration: 5)
        try expectEqual(progress.record(bpm: 100, at: 0).qualifyingDuration, 0, "First qualifying sample establishes the anchor")
        try expectEqual(progress.record(bpm: 100, at: 1).qualifyingDuration, 1, "Threshold equality earns elapsed time")
        try expectEqual(progress.record(bpm: 99, at: 2).qualifyingDuration, 1, "A dip pauses without resetting progress")
        try expectEqual(progress.record(bpm: 110, at: 3).qualifyingDuration, 1, "First sample after a dip only re-establishes the anchor")
        try expectEqual(progress.record(bpm: 110, at: 4.5).qualifyingDuration, 2.5, "Progress resumes cumulatively")
        try expectEqual(progress.record(bpm: 110, at: 8).qualifyingDuration, 2.5, "A gap over two seconds earns no time")
        try expectEqual(progress.record(bpm: 110, at: 9.5).qualifyingDuration, 4, "A fresh pair after a long gap resumes progress")
        let completion = progress.record(bpm: 100, at: 10.5)
        try expectEqual(completion.qualifyingDuration, 5, "Progress reaches the required duration")
        try expectEqual(completion.didComplete, true, "Completion is emitted once")
        let repeated = progress.record(bpm: 150, at: 11.5)
        try expectEqual(repeated.qualifyingDuration, 5, "Completed progress is capped")
        try expectEqual(repeated.didComplete, false, "Completion cannot be emitted twice")
        try expectEqual(ExerciseProgressAccumulator.isSampleFresh(sampledAt: 10, now: 12), true, "Two-second sample is fresh")
        try expectEqual(ExerciseProgressAccumulator.isSampleFresh(sampledAt: 10, now: 12.001), false, "Older sample is stale")

        var heartRate = ExerciseProgressAccumulator(targetBPM: 220, requiredDuration: 60)
        _ = heartRate.record(bpm: 80, at: 0)
        _ = heartRate.record(bpm: 100, at: 1)
        var heartRateUpdate = heartRate.record(bpm: 120, at: 2)
        try expectClose(heartRateUpdate.averageBPM ?? 0, 100, "Average BPM is weighted over fresh sample intervals")
        try expectClose(heartRateUpdate.heartRateCoveredDuration, 2, "Average records its covered duration")
        try expectEqual(heartRateUpdate.heartRateSampleCount, 3, "Average records its contributing samples")
        heartRateUpdate = heartRate.record(bpm: 200, at: 10)
        try expectClose(heartRateUpdate.averageBPM ?? 0, 100, "A stale sample gap does not distort average BPM")
        let ignored = heartRate.record(bpm: 50, at: 9)
        try expectEqual(ignored.heartRateSampleCount, 4, "A non-monotonic sample is ignored")
    }

    static func testExerciseLightTierProgress() throws {
        // High target 100 for 3s, light target 80 for 6s.
        var progress = ExerciseProgressAccumulator(
            targetBPM: 100, requiredDuration: 3,
            lightTargetBPM: 80, lightRequiredDuration: 6
        )

        var update = progress.record(bpm: 85, at: 0)
        try expectEqual(update.lightQualifyingDuration, 0, "First light sample establishes the anchor")
        update = progress.record(bpm: 85, at: 1)
        try expectEqual(update.lightQualifyingDuration, 1, "Light-zone time accrues to the light tier")
        try expectEqual(update.qualifyingDuration, 0, "Light-zone time earns nothing for the main tier")

        update = progress.record(bpm: 110, at: 2)
        try expectEqual(update.lightQualifyingDuration, 2, "Time above the main target also credits the light tier")
        update = progress.record(bpm: 110, at: 3)
        try expectEqual(update.qualifyingDuration, 1, "The main tier needed its own anchor above target")
        try expectEqual(update.lightQualifyingDuration, 3, "The light chain continues through the main zone")

        update = progress.record(bpm: 85, at: 4)
        try expectEqual(update.qualifyingDuration, 1, "Dropping below the main target pauses only that tier")
        try expectEqual(update.lightQualifyingDuration, 4, "The light chain is unbroken by the drop to light zone")

        update = progress.record(bpm: 85, at: 5)
        update = progress.record(bpm: 85, at: 6)
        try expectEqual(update.didComplete, true, "The light tier completes the bout on its own")
        try expectEqual(update.lightQualifyingDuration, 6, "The light tier is capped at its requirement")

        // The main tier still completes alone when the light tier never fills.
        var fast = ExerciseProgressAccumulator(
            targetBPM: 100, requiredDuration: 2,
            lightTargetBPM: 80, lightRequiredDuration: 600
        )
        _ = fast.record(bpm: 105, at: 0)
        _ = fast.record(bpm: 105, at: 1)
        let fastDone = fast.record(bpm: 105, at: 2)
        try expectEqual(fastDone.didComplete, true, "The main tier completes without the light tier")

        // A dip below the light target breaks both chains.
        var broken = ExerciseProgressAccumulator(
            targetBPM: 100, requiredDuration: 5,
            lightTargetBPM: 80, lightRequiredDuration: 10
        )
        _ = broken.record(bpm: 90, at: 0)
        _ = broken.record(bpm: 90, at: 1)
        _ = broken.record(bpm: 60, at: 2)
        let rebuilt = broken.record(bpm: 90, at: 3)
        try expectEqual(rebuilt.lightQualifyingDuration, 1, "A dip below the light target pauses the light tier")

        // Without a light tier the accumulator behaves as before.
        var single = ExerciseProgressAccumulator(targetBPM: 100, requiredDuration: 2)
        _ = single.record(bpm: 90, at: 0)
        let idle = single.record(bpm: 90, at: 100)
        try expectEqual(idle.lightQualifyingDuration, 0, "An omitted light tier accrues nothing")
        try expectEqual(idle.didComplete, false, "An omitted light tier cannot complete the bout")
    }

    static func testExerciseLightTierConfiguration() throws {
        let defaults = ExerciseConfiguration()
        try expectEqual(defaults.lightTargetBPM, 75, "Light target defaults to 75 BPM")
        try expectEqual(defaults.lightQualifyingDuration, 180, "Light qualifying time defaults to 3 minutes")

        let inverted = ExerciseConfiguration(
            targetBPM: 100, qualifyingDuration: 60,
            lightTargetBPM: 150, lightQualifyingDuration: 30
        )
        try expectEqual(inverted.lightTargetBPM, 100, "Light target clamps to the main target")
        try expectEqual(inverted.lightQualifyingDuration, 60, "Light time clamps up to the main requirement")

        let corrupt = ExerciseConfiguration(lightQualifyingDuration: .nan)
        try expectEqual(corrupt.lightQualifyingDuration, 180, "Corrupt light duration falls back to the default")
    }

    static func testExerciseLifecycle() throws {
        var machine = ExerciseSessionStateMachine()
        let alertID = UUID()
        let generation = machine.beginPreflight(alertID: alertID, snoozeCount: 2)
        try expectEqual(machine.state, .preflighting, "A due alert begins bounded preflight")

        machine.sensorReady(bpm: 72, generation: generation + 1)
        try expectEqual(machine.state, .preflighting, "A stale callback cannot make exercise available")
        machine.sensorReady(bpm: 72, generation: generation)
        try expectEqual(machine.state, .ready(bpm: 72), "A fresh sample makes exercise available")
        try expectEqual(machine.startExercise(targetBPM: 100, requiredDuration: 3, isStillEligible: false, generation: generation), false, "Start rechecks eligibility")
        try expectEqual(machine.state, .ready(bpm: 72), "A failed eligibility recheck leaves the original alert ready to restore")
        try expectEqual(machine.startExercise(targetBPM: 100, requiredDuration: 3, isStillEligible: true, generation: generation), true, "An eligible ready session starts")

        _ = machine.record(bpm: 100, at: 0, generation: generation)
        _ = machine.record(bpm: 110, at: 1, generation: generation)
        _ = machine.record(bpm: 90, at: 2, generation: generation)
        _ = machine.record(bpm: 105, at: 3, generation: generation)
        _ = machine.record(bpm: 105, at: 4, generation: generation)
        let completion = machine.record(bpm: 105, at: 5, generation: generation)
        guard case .completed(let boutID, let finalProgress) = completion else {
            throw TestFailure(description: "Cumulative qualifying time should complete the bout")
        }
        try expectEqual(machine.state, .completed(boutID: boutID), "The machine enters one terminal success state")
        try expectClose(finalProgress.averageBPM ?? 0, 102.5, "Completion carries the session average BPM")
        try expectEqual(finalProgress.heartRateSampleCount, 6, "Completion carries the sample count")
        try expectEqual(machine.record(bpm: 180, at: 6, generation: generation), .none, "A late sample cannot complete twice")
        try expectEqual(machine.alertID, alertID, "The same due alert identity survives the exercise lifecycle")
        try expectEqual(machine.originalSnoozeCount, 2, "The original snooze count survives the exercise lifecycle")
    }

    static func testExerciseTerminalPaths() throws {
        let restoringReasons: [ExerciseSessionTerminalReason] = [
            .ended, .closed, .timedOut, .sleep, .permissionRevoked,
            .featureDisabled, .sensorFailed,
        ]
        for reason in restoringReasons {
            var machine = ExerciseSessionStateMachine()
            let generation = machine.beginPreflight(alertID: UUID(), snoozeCount: 3)
            machine.sensorReady(bpm: 80, generation: generation)
            _ = machine.startExercise(targetBPM: 100, requiredDuration: 60, isStillEligible: true, generation: generation)
            _ = machine.record(bpm: 120, at: 0, generation: generation)
            _ = machine.record(bpm: 120, at: 1, generation: generation)
            try expectEqual(machine.terminate(reason), .restoreDueAlert, "\(reason) restores the due alert")
            try expectEqual(machine.state, .idle, "\(reason) clears partial progress")
            machine.sensorReady(bpm: 200, generation: generation)
            try expectEqual(machine.state, .idle, "\(reason) invalidates callbacks")
        }

        for reason in [ExerciseSessionTerminalReason.snoozed, .normalBreak] {
            var machine = ExerciseSessionStateMachine()
            _ = machine.beginPreflight(alertID: UUID(), snoozeCount: 1)
            try expectEqual(machine.terminate(reason), .leaveDueFlow, "\(reason) continues the selected ordinary flow")
        }

        var reconnecting = ExerciseSessionStateMachine()
        let generation = reconnecting.beginPreflight(alertID: UUID(), snoozeCount: 0)
        reconnecting.sensorReady(bpm: 101, generation: generation)
        _ = reconnecting.startExercise(targetBPM: 100, requiredDuration: 60, isStillEligible: true, generation: generation)
        _ = reconnecting.record(bpm: 105, at: 0, generation: generation)
        _ = reconnecting.record(bpm: 105, at: 1, generation: generation)
        reconnecting.sensorReconnecting(attempt: 1, generation: generation)
        try expectEqual(reconnecting.state, .reconnecting(attempt: 1, qualifyingDuration: 1, lightQualifyingDuration: 0), "Reconnect preserves earned progress in memory")
        try expectEqual(reconnecting.sensorFailed(.reconnectExhausted, generation: generation), .showFailure, "Exhaustion exposes explicit failure actions")
        try expectEqual(reconnecting.state, .failed(failure: .reconnectExhausted, qualifyingDuration: 1), "Failure preserves truthful progress only until terminal fallback")
    }

    static func testExerciseSessionPauseAndResume() throws {
        var machine = ExerciseSessionStateMachine()
        let alertID = UUID()
        let originalGeneration = machine.beginPreflight(alertID: alertID, snoozeCount: 3)
        machine.sensorReady(bpm: 85, generation: originalGeneration)
        try expectEqual(
            machine.startExercise(
                targetBPM: 100,
                requiredDuration: 5,
                lightTargetBPM: 75,
                lightRequiredDuration: 10,
                isStillEligible: true,
                generation: originalGeneration
            ),
            true,
            "The session starts before it can be paused"
        )
        _ = machine.record(bpm: 85, at: 0, generation: originalGeneration)
        _ = machine.record(bpm: 85, at: 1, generation: originalGeneration)

        try expectEqual(machine.pauseForSessionLimit(), true, "The active session pauses at its duration limit")
        try expectEqual(
            machine.state,
            .paused(qualifyingDuration: 0, lightQualifyingDuration: 1),
            "Pausing preserves both progress totals"
        )
        try expectEqual(
            machine.record(bpm: 120, at: 2, generation: originalGeneration),
            .none,
            "Samples from the disconnected transport cannot credit a paused session"
        )

        guard let resumeGeneration = machine.beginResumePreflight() else {
            throw TestFailure(description: "A paused session should begin resume preflight")
        }
        machine.sensorReady(bpm: 85, generation: resumeGeneration)
        try expectEqual(
            machine.resumeExercise(bpm: 85, generation: resumeGeneration),
            true,
            "A fresh WHOOP sample resumes the saved session"
        )
        try expectEqual(
            machine.state,
            .exercising(bpm: 85, qualifyingDuration: 0, lightQualifyingDuration: 1),
            "Resume restores the saved totals"
        )

        let firstResumed = machine.record(bpm: 85, at: 100, generation: resumeGeneration)
        guard case .progress(let firstUpdate) = firstResumed else {
            throw TestFailure(description: "The resumed session should accept a fresh baseline sample")
        }
        try expectEqual(firstUpdate.lightQualifyingDuration, 1, "Paused time is never credited on the first resumed sample")

        let secondResumed = machine.record(bpm: 85, at: 101, generation: resumeGeneration)
        guard case .progress(let secondUpdate) = secondResumed else {
            throw TestFailure(description: "The resumed session should continue accumulating")
        }
        try expectEqual(secondUpdate.lightQualifyingDuration, 2, "Fresh resumed samples continue from saved progress")
        try expectEqual(machine.alertID, alertID, "Pause and resume preserve the original due alert")
        try expectEqual(machine.originalSnoozeCount, 3, "Pause and resume preserve snooze escalation")

        var failedAtLimit = machine
        try expectEqual(
            failedAtLimit.sensorFailed(.reconnectExhausted, generation: resumeGeneration),
            .showFailure,
            "A WHOOP failure exposes recovery actions before the limit"
        )
        var retryingAtLimit = failedAtLimit
        try expectEqual(failedAtLimit.pauseForSessionLimit(), true, "The session limit supersedes the WHOOP failure modal")
        try expectEqual(
            failedAtLimit.state,
            .paused(qualifyingDuration: 0, lightQualifyingDuration: 2),
            "Failure-state expiry preserves progress"
        )

        guard retryingAtLimit.beginResumePreflight() != nil else {
            throw TestFailure(description: "Failure recovery should retain progress for preflight")
        }
        try expectEqual(retryingAtLimit.pauseForSessionLimit(), true, "The original limit can fire during retry preflight")
        try expectEqual(
            retryingAtLimit.state,
            .paused(qualifyingDuration: 0, lightQualifyingDuration: 2),
            "Retry-state expiry cannot lose the session-limit modal"
        )
    }

    static func testExerciseCompletionRecovery() throws {
        let defaults = isolatedDefaults()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let completedAt = calendar.date(from: DateComponents(year: 2026, month: 8, day: 3, hour: 0, minute: 1))!
        let journal = ExerciseCompletionJournalStore(defaults: defaults)
        let ledger = ExerciseDailyLedger(defaults: defaults, calendar: calendar, now: { completedAt })
        let historyDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("sobreak-journal-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: historyDirectory) }
        let history = ExerciseHistoryStore(
            fileURL: historyDirectory.appendingPathComponent("exercise-history.json")
        )
        let boutID = UUID()
        let exerciseRecord = CompletedExerciseRecord(
            id: boutID,
            startedAt: completedAt.addingTimeInterval(-65),
            completedAt: completedAt,
            durationSeconds: 65,
            averageBPM: 108,
            heartRateSampleCount: 61,
            heartRateCoveredDurationSeconds: 60,
            completionTier: .fast,
            fastTargetBPM: 100,
            fastRequiredDurationSeconds: 60,
            fastQualifyingDurationSeconds: 60,
            steadyTargetBPM: 75,
            steadyRequiredDurationSeconds: 180,
            steadyQualifyingDurationSeconds: 60
        )
        let entry = ExerciseCompletionJournalEntry(
            boutID: boutID,
            completionDate: completedAt,
            completionDay: ExerciseDailyLedger.localDayIdentifier(for: completedAt, calendar: calendar),
            freshWorkTimestamp: completedAt,
            exerciseRecord: exerciseRecord
        )

        journal.save(entry)
        try expectEqual(journal.load(), entry, "The journal is durable before either completion write")
        let encodedEntry = try JSONEncoder().encode(entry)
        guard var legacyObject = try JSONSerialization.jsonObject(with: encodedEntry) as? [String: Any] else {
            throw TestFailure(description: "Encoded journal should be a JSON object")
        }
        legacyObject.removeValue(forKey: "acknowledgedAt")
        legacyObject.removeValue(forKey: "exerciseRecord")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let legacyEntry = try JSONDecoder().decode(ExerciseCompletionJournalEntry.self, from: legacyData)
        try expectEqual(legacyEntry.acknowledgedAt, nil, "Pre-acknowledgement journals from older builds remain readable")
        try expectEqual(legacyEntry.exerciseRecord, nil, "Pre-history completion journals remain readable")
        let legacyDefaults = isolatedDefaults()
        legacyDefaults.set(encodedEntry, forKey: "exercise.completionJournal")
        let migratedLegacyJournal = ExerciseCompletionJournalStore(defaults: legacyDefaults)
        try expectEqual(migratedLegacyJournal.entries, [entry], "The outbox reads the original single-entry journal format")
        try expectEqual(ledger.ensureCompletedBout(id: entry.boutID, completionDay: entry.completionDay), 1, "Recovery applies the bout once")
        try expectEqual(ledger.ensureCompletedBout(id: entry.boutID, completionDay: entry.completionDay), 1, "Reapplying the same journal is idempotent")
        try expectEqual(history.ensureRecorded(exerciseRecord), true, "Recovery applies the history record once")
        try expectEqual(history.ensureRecorded(exerciseRecord), true, "Reapplying history is idempotent")
        try expectEqual(history.records, [exerciseRecord], "Recovery stores exactly one completed exercise")
        try expectEqual(ledger.completedCount, 1, "Exactly one daily credit survives recovery")

        let relaunchedJournal = ExerciseCompletionJournalStore(defaults: defaults)
        try expectEqual(relaunchedJournal.load(), entry, "A crash before clearing leaves recovery evidence")
        let acknowledgedAt = completedAt.addingTimeInterval(300)
        let acknowledged = entry.acknowledging(at: acknowledgedAt)
        journal.save(acknowledged)
        try expectEqual(journal.load()?.acknowledgedAt, acknowledgedAt, "Success acknowledgement is durable before work restarts")
        try expectEqual(journal.load()?.freshWorkTimestamp, acknowledgedAt, "Acknowledgement records the deferred work-start timestamp")
        try expectEqual(journal.load()?.exerciseRecord, exerciseRecord, "Acknowledgement preserves history recovery data")
        let secondID = UUID()
        let secondRecord = CompletedExerciseRecord(
            id: secondID,
            startedAt: completedAt.addingTimeInterval(3_600),
            completedAt: completedAt.addingTimeInterval(3_665),
            durationSeconds: 65,
            averageBPM: 110,
            heartRateSampleCount: 61,
            heartRateCoveredDurationSeconds: 60,
            completionTier: .fast,
            fastTargetBPM: 100,
            fastRequiredDurationSeconds: 60,
            fastQualifyingDurationSeconds: 60,
            steadyTargetBPM: 75,
            steadyRequiredDurationSeconds: 180,
            steadyQualifyingDurationSeconds: 60
        )
        let secondEntry = ExerciseCompletionJournalEntry(
            boutID: secondID,
            completionDate: secondRecord.completedAt,
            completionDay: entry.completionDay,
            freshWorkTimestamp: secondRecord.completedAt,
            exerciseRecord: secondRecord
        )
        journal.save(secondEntry)
        try expectEqual(journal.entries, [acknowledged, secondEntry], "A second completion cannot overwrite an older pending history write")
        try expectEqual(ledger.ensureCompletedBout(id: secondID, completionDay: entry.completionDay), 2, "A second bout increments the daily count")
        try expectEqual(ledger.ensureCompletedBout(id: entry.boutID, completionDay: entry.completionDay), 2, "Replaying an older outbox entry cannot duplicate its count")
        try expectEqual(ledger.hasAppliedBout(id: entry.boutID, completionDay: entry.completionDay), true, "The ledger remembers every applied ID for the day")
        try expectEqual(ledger.hasAppliedBout(id: secondID, completionDay: entry.completionDay), true, "The ledger remembers the newest applied ID")
        relaunchedJournal.clear(matching: entry.boutID)
        try expectEqual(relaunchedJournal.entries, [secondEntry], "Clearing one durable entry preserves the rest of the outbox")
        relaunchedJournal.clear(matching: secondID)
        try expectEqual(relaunchedJournal.load(), nil, "Each matching journal clears after its stores agree")
        try expectEqual(ledger.completedCount, 2, "Clearing recovery cannot duplicate credit")

        let corruptJournalDefaults = isolatedDefaults()
        let corruptJournalData = Data("not a completion journal".utf8)
        corruptJournalDefaults.set(corruptJournalData, forKey: "exercise.completionJournal")
        let corruptJournal = ExerciseCompletionJournalStore(defaults: corruptJournalDefaults)
        corruptJournal.save(entry)
        let corruptBackups = corruptJournalDefaults.array(
            forKey: "exercise.completionJournal.corruptBackups"
        ) as? [Data]
        try expectEqual(corruptBackups, [corruptJournalData], "A corrupt journal is archived before a new outbox starts")
        try expectEqual(corruptJournal.entries, [entry], "A new completion remains recoverable after corrupt journal archival")
    }

    static func testCompletedExerciseWorkCycle() throws {
        let defaults = isolatedDefaults()
        let completedAt = Date(timeIntervalSince1970: 1_785_750_060)
        var state = PersistedState(
            workStartTime: completedAt.addingTimeInterval(-7_200),
            snoozeCount: 4,
            snoozeUntil: completedAt.addingTimeInterval(300),
            activeWorkDuration: 3_600,
            activeAmberLeadTime: 300,
            pomodoroStart: completedAt.addingTimeInterval(-600),
            pomodoroDuration: 1_500,
            alertPendingSince: completedAt.addingTimeInterval(-60),
            fiveMoreClickCount: 3,
            coarsePhase: .nagging,
            lockedAt: completedAt.addingTimeInterval(-10),
            pausedUntil: completedAt.addingTimeInterval(600),
            lastAliveAt: completedAt.addingTimeInterval(-1)
        )
        state.resetForCompletedExercise(at: completedAt)
        state.save(to: defaults)
        let restored = PersistedState.load(from: defaults)
        try expectEqual(restored.representsCompletedExercise(at: completedAt), true, "A completion persists one fresh working cycle")
        try expectEqual(restored.snoozeCount, 0, "Old snooze escalation is cleared")
        try expectEqual(restored.alertPendingSince, nil, "Old overdue state is cleared")
        try expectEqual(restored.pomodoroStart, nil, "Old focus timer is cleared")
        try expectEqual(restored.isAtOrBeyondCompletedExercise(at: completedAt), true, "The exact durable reset satisfies its acknowledgement")

        var partial = restored
        partial.snoozeCount = 1
        try expectEqual(partial.isAtOrBeyondCompletedExercise(at: completedAt), false, "A partially-written reset still needs repair")

        var newer = partial
        newer.workStartTime = completedAt.addingTimeInterval(600)
        try expectEqual(newer.isAtOrBeyondCompletedExercise(at: completedAt), true, "An older outbox entry cannot roll back a newer work session")
    }

    static func testHeartRateParser() throws {
        try expectEqual(HeartRateMeasurementParser.parse(Data([0x00, 72])), 72, "8-bit BPM parses")
        try expectEqual(HeartRateMeasurementParser.parse(Data([0x01, 0x2C, 0x01])), 300, "16-bit little-endian BPM parses")
        try expectEqual(HeartRateMeasurementParser.parse(Data([0x18, 88, 0xAA, 0xBB, 0xCC])), 88, "Optional trailing fields are ignored")
        try expectEqual(HeartRateMeasurementParser.parse(Data([0x01, 0x34, 0x12])), 4_660, "Each notification reads its own format bit")
        try expectEqual(HeartRateMeasurementParser.parse(Data([0x00, 64])), 64, "A later notification may return to 8-bit")
        try expectEqual(HeartRateMeasurementParser.parse(Data()), nil, "Empty payload fails")
        try expectEqual(HeartRateMeasurementParser.parse(Data([0x00])), nil, "Flags-only payload fails")
        try expectEqual(HeartRateMeasurementParser.parse(Data([0x01, 0x2C])), nil, "Truncated 16-bit payload fails")
    }

    static func testWhoopBindingStateMachine() throws {
        var machine = WhoopOperationStateMachine()
        let generation = machine.start(.settingsBinding, hasBoundPeripheral: false)
        try expectEqual(machine.state, .waitingForBluetooth, "Binding waits for Bluetooth state")

        machine.handle(.bluetoothReady, generation: generation)
        try expectEqual(machine.state, .scanning, "Settings binding scans for a WHOOP")
        machine.handle(.candidateDiscovered(isWhoop: false, matchesBoundIdentifier: false), generation: generation)
        try expectEqual(machine.state, .scanning, "A non-WHOOP HRS advertiser is rejected")
        machine.handle(.candidateDiscovered(isWhoop: true, matchesBoundIdentifier: false), generation: generation)
        try expectEqual(machine.state, .connecting, "A named WHOOP may be proposed during Settings binding")
        machine.handle(.connected, generation: generation)
        machine.handle(.heartRateServiceDiscovered, generation: generation)
        machine.handle(.measurementCharacteristicDiscovered, generation: generation)
        machine.handle(.subscribed, generation: generation)
        try expectEqual(machine.state, .waitingForFirstSample, "Binding is not ready at subscription")
        try expectEqual(machine.shouldPersistBinding, false, "Binding is not persisted before a valid sample")
        machine.handle(.sample(72), generation: generation)
        try expectEqual(machine.state, .ready(bpm: 72), "First valid sample makes setup ready")
        try expectEqual(machine.shouldPersistBinding, true, "Only a valid sample permits binding persistence")
        try expectEqual(machine.consumeBindingPersistence(), true, "Binding persistence is emitted once")
        try expectEqual(machine.consumeBindingPersistence(), false, "Later samples do not rewrite the binding")
        machine.handle(.sample(73), generation: generation)
        try expectEqual(machine.consumeBindingPersistence(), false, "A later valid sample does not re-emit persistence")

        var preflight = WhoopOperationStateMachine()
        _ = preflight.start(.preflight, hasBoundPeripheral: false)
        try expectEqual(preflight.state, .failed(.boundPeripheralUnavailable), "Preflight fails closed without a binding")

        var boundPreflight = WhoopOperationStateMachine()
        let preflightGeneration = boundPreflight.start(.preflight, hasBoundPeripheral: true)
        boundPreflight.handle(.bluetoothReady, generation: preflightGeneration)
        boundPreflight.handle(.scanStarted, generation: preflightGeneration)
        boundPreflight.handle(.candidateDiscovered(isWhoop: true, matchesBoundIdentifier: false), generation: preflightGeneration)
        try expectEqual(boundPreflight.state, .scanning, "Preflight never name-rebinds a different WHOOP")
        boundPreflight.handle(.candidateDiscovered(isWhoop: false, matchesBoundIdentifier: true), generation: preflightGeneration)
        try expectEqual(boundPreflight.state, .connecting, "Preflight accepts the exact bound identifier without name matching")
    }

    static func testWhoopFailureAndCancellationStateMachine() throws {
        let failures: [(WhoopOperationEvent, WhoopFailure)] = [
            (.bluetoothUnavailable(.poweredOff), .poweredOff),
            (.bluetoothUnavailable(.unsupported), .unsupported),
            (.bluetoothUnavailable(.unauthorised), .unauthorised),
            (.scanTimedOut, .scanTimedOut),
            (.firstSampleTimedOut, .firstSampleTimedOut),
            (.connectionFailed, .connectionFailed),
            (.serviceDiscoveryFailed, .serviceDiscoveryFailed),
            (.characteristicDiscoveryFailed, .characteristicDiscoveryFailed),
            (.subscriptionFailed, .subscriptionFailed),
        ]

        for (event, failure) in failures {
            var machine = WhoopOperationStateMachine()
            let generation = machine.start(.settingsBinding, hasBoundPeripheral: false)
            machine.handle(event, generation: generation)
            try expectEqual(machine.state, .failed(failure), "\(failure) remains distinct")
        }

        var cancelled = WhoopOperationStateMachine()
        let oldGeneration = cancelled.start(.settingsBinding, hasBoundPeripheral: false)
        cancelled.cancel()
        try expectEqual(cancelled.state, .idle, "Cancellation returns to idle")
        cancelled.handle(.sample(200), generation: oldGeneration)
        try expectEqual(cancelled.state, .idle, "Late callbacks cannot revive a cancelled operation")
        try expect(cancelled.generation != oldGeneration, "Cancellation invalidates the generation")

        var failed = WhoopOperationStateMachine()
        let failedGeneration = failed.start(.settingsBinding, hasBoundPeripheral: false)
        failed.handle(.scanTimedOut, generation: failedGeneration)
        failed.invalidateGeneration()
        failed.handle(.sample(200), generation: failedGeneration)
        try expectEqual(failed.state, .failed(.scanTimedOut), "Terminal cleanup invalidates late callbacks without hiding the failure")
    }

    static func testWhoopCandidateSelectionIsOneShot() throws {
        var machine = WhoopOperationStateMachine()
        let generation = machine.start(.settingsBinding, hasBoundPeripheral: false)
        machine.handle(.bluetoothReady, generation: generation)

        try expectEqual(
            machine.selectCandidate(isWhoop: true, matchesBoundIdentifier: false, generation: generation),
            true,
            "The first eligible Settings candidate is selected"
        )
        try expectEqual(
            machine.selectCandidate(isWhoop: true, matchesBoundIdentifier: false, generation: generation),
            false,
            "A duplicate eligible discovery cannot replace the selected peripheral"
        )
        try expectEqual(machine.state, .connecting, "Duplicate discovery leaves the first connection in progress")
    }

    static func testWhoopReconnectAndLeaseStateMachine() throws {
        var machine = WhoopOperationStateMachine()
        let generation = machine.start(.preflight, hasBoundPeripheral: true)
        machine.handle(.bluetoothReady, generation: generation)
        machine.handle(.candidateDiscovered(isWhoop: true, matchesBoundIdentifier: true), generation: generation)
        machine.handle(.connected, generation: generation)
        machine.handle(.heartRateServiceDiscovered, generation: generation)
        machine.handle(.measurementCharacteristicDiscovered, generation: generation)
        machine.handle(.subscribed, generation: generation)
        machine.handle(.sample(80), generation: generation)
        machine.handle(.exerciseActivated, generation: generation)
        try expectEqual(machine.state, .streaming(bpm: 80), "Ready connection can become an active stream")

        machine.handle(.disconnected, generation: generation)
        try expectEqual(machine.state, .reconnecting(attempt: 1), "An active disconnect starts reconnect attempt one")
        machine.handle(.reconnectAttemptFailed, generation: generation)
        try expectEqual(machine.state, .reconnecting(attempt: 2), "Exactly one second reconnect attempt is allowed")
        machine.handle(.reconnectAttemptFailed, generation: generation)
        try expectEqual(machine.state, .failed(.reconnectExhausted), "Two failed attempts terminate")

        var stale = WhoopOperationStateMachine()
        let staleGeneration = stale.start(.preflight, hasBoundPeripheral: true)
        stale.handle(.bluetoothReady, generation: staleGeneration)
        _ = stale.selectCandidate(isWhoop: true, matchesBoundIdentifier: true, generation: staleGeneration)
        stale.handle(.connected, generation: staleGeneration)
        stale.handle(.heartRateServiceDiscovered, generation: staleGeneration)
        stale.handle(.measurementCharacteristicDiscovered, generation: staleGeneration)
        stale.handle(.subscribed, generation: staleGeneration)
        stale.handle(.sample(80), generation: staleGeneration)
        stale.handle(.exerciseActivated, generation: staleGeneration)
        stale.handle(.streamStale, generation: staleGeneration)
        try expectEqual(stale.state, .reconnecting(attempt: 1), "A stale active stream starts reconnect attempt one")
        try expectEqual(stale.isAwaitingReconnectDisconnect, true, "Stale stream waits for the old connection to cancel")
        stale.handle(.reconnectDisconnectCompleted, generation: staleGeneration)
        try expectEqual(stale.isAwaitingReconnectDisconnect, false, "Cancellation completion releases the reconnect")

        var leased = WhoopOperationStateMachine()
        let leaseGeneration = leased.start(.settingsBinding, hasBoundPeripheral: false)
        leased.handle(.bluetoothReady, generation: leaseGeneration)
        leased.handle(.candidateDiscovered(isWhoop: true, matchesBoundIdentifier: false), generation: leaseGeneration)
        leased.handle(.connected, generation: leaseGeneration)
        leased.handle(.heartRateServiceDiscovered, generation: leaseGeneration)
        leased.handle(.measurementCharacteristicDiscovered, generation: leaseGeneration)
        leased.handle(.subscribed, generation: leaseGeneration)
        leased.handle(.sample(70), generation: leaseGeneration)
        leased.handle(.readyLeaseExpired, generation: leaseGeneration)
        try expectEqual(leased.state, .failed(.readyLeaseExpired), "An unanswered ready connection expires")
        try expectEqual(WhoopTiming.scanTimeout, 5, "Scan is bounded to five seconds")
        try expectEqual(WhoopTiming.firstSampleTimeout, 10, "First sample is bounded to ten seconds")
        try expectEqual(WhoopTiming.reconnectWindow, 15, "Reconnects share one 15-second window")
        try expectEqual(WhoopTiming.readyLease, 120, "Ready lease is bounded to two minutes")
    }

    static func testWhoopReconnectSetupFailure() throws {
        var machine = WhoopOperationStateMachine()
        let generation = machine.start(.preflight, hasBoundPeripheral: true)
        machine.handle(.bluetoothReady, generation: generation)
        _ = machine.selectCandidate(isWhoop: true, matchesBoundIdentifier: true, generation: generation)
        machine.handle(.connected, generation: generation)
        machine.handle(.heartRateServiceDiscovered, generation: generation)
        machine.handle(.measurementCharacteristicDiscovered, generation: generation)
        machine.handle(.subscribed, generation: generation)
        machine.handle(.sample(80), generation: generation)
        machine.handle(.exerciseActivated, generation: generation)
        machine.handle(.disconnected, generation: generation)
        try expectEqual(machine.state, .reconnecting(attempt: 1), "Disconnect begins attempt one")

        machine.handle(.connected, generation: generation)
        machine.handle(.reconnectSetupFailed, generation: generation)
        try expectEqual(machine.state, .reconnecting(attempt: 2), "Post-connect setup failure reserves attempt two")
        try expectEqual(machine.isAwaitingReconnectDisconnect, true, "Attempt two waits for cancellation to disconnect attempt one")

        var expiredWhileWaiting = machine
        expiredWhileWaiting.handle(.reconnectWindowExpired, generation: generation)
        try expectEqual(expiredWhileWaiting.state, .failed(.reconnectWindowExpired), "The 15-second window still terminates while cancellation is pending")
        try expectEqual(expiredWhileWaiting.isAwaitingReconnectDisconnect, false, "Window expiry cannot leave a pending reconnect")

        machine.handle(.reconnectDisconnectCompleted, generation: generation)
        try expectEqual(machine.isAwaitingReconnectDisconnect, false, "Disconnect completion releases attempt two")
        try expectEqual(machine.state, .reconnecting(attempt: 2), "Attempt two remains the final allowed reconnect")

        machine.handle(.connected, generation: generation)
        machine.handle(.heartRateServiceDiscovered, generation: generation)
        machine.handle(.reconnectSetupFailed, generation: generation)
        try expectEqual(machine.state, .failed(.reconnectExhausted), "A post-connect setup failure on attempt two terminates")
        try expectEqual(machine.isAwaitingReconnectDisconnect, false, "Exhaustion cannot leave a pending reconnect")
    }

    static func testWhoopScheduler() throws {
        let scheduler = FakeWhoopScheduler()
        var fired: [String] = []
        let cancelled = scheduler.schedule(after: 5) { fired.append("cancelled") }
        _ = scheduler.schedule(after: 10) { fired.append("sample") }
        cancelled.cancel()

        scheduler.advance(by: 5)
        try expectEqual(fired, [], "Cancelled deadlines do not fire")
        try expectEqual(scheduler.now, 5, "Scheduler exposes monotonic time")
        scheduler.advance(by: 5)
        try expectEqual(fired, ["sample"], "Due deadlines fire once")
    }

    static func testSSIDAccessPolicy() throws {
        for permission in [LocationPermissionState.notDetermined, .denied, .restricted] {
            try expectEqual(HomeNetworkAccessPolicy.mayReadCurrentSSID(permission: permission), false, "\(permission) cannot read SSID")
        }
        try expectEqual(HomeNetworkAccessPolicy.mayReadCurrentSSID(permission: .authorised), true, "Authorised lookup may read only the current interface")
        try expectEqual(HomeNetworkAccessPolicy.shouldRequestPermissionFromSettings(permission: .notDetermined), true, "A Settings action may request permission")
        try expectEqual(HomeNetworkAccessPolicy.shouldRequestPermissionFromSettings(permission: .denied), false, "Denied permission is reported, not re-prompted")
        try expectEqual(HomeNetworkAccessPolicy.status(permission: .authorised, currentSSID: nil), .unavailable, "Authorised but redacted SSID fails closed")
        try expectEqual(HomeNetworkAccessPolicy.status(permission: .authorised, currentSSID: ""), .unavailable, "Disconnected Wi-Fi fails closed")
        try expectEqual(HomeNetworkAccessPolicy.status(permission: .authorised, currentSSID: "EXAMPLEWIFI"), .available(ssid: "EXAMPLEWIFI"), "Authorised current interface reports its exact SSID")
    }

    static func testPermissionSettingsDestinations() throws {
        try expectEqual(HomeNetworkStatus.needsPermission.permissionSettingsDestination, .location, "Missing Location permission links to Location Services")
        try expectEqual(HomeNetworkStatus.denied.permissionSettingsDestination, .location, "Denied Location permission links to Location Services")
        try expectEqual(HomeNetworkStatus.restricted.permissionSettingsDestination, .location, "Restricted Location permission links to Location Services")
        try expectEqual(HomeNetworkStatus.unavailable.permissionSettingsDestination, nil, "An unreadable SSID is not assumed to be a permission failure")
        try expectEqual(WhoopFailure.unauthorised.permissionSettingsDestination, .bluetooth, "Denied Bluetooth permission links to Bluetooth privacy settings")
        try expectEqual(WhoopFailure.poweredOff.permissionSettingsDestination, nil, "Powered-off Bluetooth is not a permission failure")
        try expectEqual(PermissionSettingsDestination.location.buttonTitle, "Open Location settings", "Location recovery action is concise")
        try expectEqual(PermissionSettingsDestination.bluetooth.buttonTitle, "Open Bluetooth settings", "Bluetooth recovery action is concise")
        try expectEqual(PermissionSettingsDestination.location.url.absoluteString, "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices", "Location action opens the relevant privacy pane")
        try expectEqual(PermissionSettingsDestination.bluetooth.url.absoluteString, "x-apple.systempreferences:com.apple.preference.security?Privacy_Bluetooth", "Bluetooth action opens the relevant privacy pane")
    }

    static func testLaunchDecisionQuickRelaunch() throws {
        let now = Date()
        let decision = PersistedState.launchDecision(
            now: now,
            lastAliveAt: now.addingTimeInterval(-3),
            lockedAt: nil,
            workStartTime: now.addingTimeInterval(-1800),
            lockResetThreshold: 300
        )
        try expectEqual(decision, .resume(shiftWorkStartBy: 0), "Quick kill/relaunch resumes unshifted")
    }

    static func testLaunchDecisionLongGap() throws {
        let now = Date()
        let decision = PersistedState.launchDecision(
            now: now,
            lastAliveAt: now.addingTimeInterval(-600),
            lockedAt: nil,
            workStartTime: now.addingTimeInterval(-4000),
            lockResetThreshold: 300
        )
        try expectEqual(decision, .fresh, "Dead ≥ threshold counts as a break")
    }

    static func testSnoozeSurvivesShortLock() throws {
        let now = Date()
        let short = PersistedState.snoozeAfterUnlock(
            lockDuration: 60, lockResetThreshold: 300, snoozeCount: 3, snoozeUntil: now)
        try expectEqual(short.count, 3, "A lock under the threshold keeps the snooze count")
        try expectEqual(short.until, now.addingTimeInterval(60), "A pending snooze shifts by the locked time")

        let unknown = PersistedState.snoozeAfterUnlock(
            lockDuration: 0, lockResetThreshold: 300, snoozeCount: 2, snoozeUntil: nil)
        try expectEqual(unknown.count, 2, "An unknown lock duration keeps the snooze count")
        try expectEqual(unknown.until, nil, "No pending snooze stays none")

        let long = PersistedState.snoozeAfterUnlock(
            lockDuration: 300, lockResetThreshold: 300, snoozeCount: 3, snoozeUntil: now)
        try expectEqual(long.count, 0, "A lock at the threshold is a break and resets the count")
        try expectEqual(long.until, nil, "A break clears any pending snooze")
    }

    static func testLaunchDecisionWhileScreenLocked() throws {
        let now = Date()
        let lockStart = now.addingTimeInterval(-200)

        try expectEqual(
            PersistedState.launchDecision(
                now: now, lastAliveAt: now.addingTimeInterval(-10), lockedAt: lockStart,
                workStartTime: now.addingTimeInterval(-1800), lockResetThreshold: 300,
                screenIsLocked: true),
            .waitForUnlock(lockedAt: lockStart),
            "A relaunch mid-lock keeps the original lock start even under the reset threshold")

        try expectEqual(
            PersistedState.launchDecision(
                now: now, lastAliveAt: now.addingTimeInterval(-30), lockedAt: nil,
                workStartTime: now.addingTimeInterval(-1800), lockResetThreshold: 300,
                screenIsLocked: true),
            .waitForUnlock(lockedAt: now.addingTimeInterval(-30)),
            "A crash before persisting the lock falls back to the last heartbeat")

        try expectEqual(
            PersistedState.launchDecision(
                now: now, lastAliveAt: nil, lockedAt: nil,
                workStartTime: nil, lockResetThreshold: 300,
                screenIsLocked: true),
            .waitForUnlock(lockedAt: now),
            "No persisted state still waits for unlock rather than working through the lock")

        try expectEqual(
            PersistedState.launchDecision(
                now: now, lastAliveAt: now.addingTimeInterval(60), lockedAt: now.addingTimeInterval(120),
                workStartTime: now.addingTimeInterval(-1800), lockResetThreshold: 300,
                screenIsLocked: true),
            .waitForUnlock(lockedAt: now),
            "A future lock timestamp from clock rollback clamps to now")
    }

    static func testLaunchDecisionLocked() throws {
        let now = Date()

        let shortLock = PersistedState.launchDecision(
            now: now,
            lastAliveAt: now.addingTimeInterval(-100),
            lockedAt: now.addingTimeInterval(-100),
            workStartTime: now.addingTimeInterval(-1800),
            lockResetThreshold: 300
        )
        try expectEqual(shortLock, .resume(shiftWorkStartBy: 100), "Short lock credits locked time back")

        let longLock = PersistedState.launchDecision(
            now: now,
            lastAliveAt: now.addingTimeInterval(-30),
            lockedAt: now.addingTimeInterval(-900),
            workStartTime: now.addingTimeInterval(-3000),
            lockResetThreshold: 300
        )
        try expectEqual(longLock, .fresh, "Long lock counts as the break")
    }

    static func testLaunchDecisionBadState() throws {
        let now = Date()

        try expectEqual(
            PersistedState.launchDecision(now: now, lastAliveAt: now, lockedAt: nil,
                                          workStartTime: nil, lockResetThreshold: 300),
            .fresh, "No persisted work start means fresh")

        try expectEqual(
            PersistedState.launchDecision(now: now, lastAliveAt: now, lockedAt: nil,
                                          workStartTime: now.addingTimeInterval(600), lockResetThreshold: 300),
            .fresh, "Clock rollback means fresh")

        try expectEqual(
            PersistedState.launchDecision(now: now, lastAliveAt: nil, lockedAt: nil,
                                          workStartTime: now.addingTimeInterval(-600), lockResetThreshold: 300),
            .fresh, "Missing heartbeat means fresh")
    }

    static func testChallengePrompt() throws {
        let prompt = ChallengeWords.prompt(count: 13)
        let words = prompt.split(separator: " ").map(String.init)
        try expectEqual(words.count, 13, "Prompt has the requested word count")
        try expectEqual(Set(words).count, 13, "Prompt words are distinct")
        for word in words {
            try expect(ChallengeWords.all.contains(word), "Word \(word) comes from the pool")
        }
        try expect(prompt.count >= 60, "Prompt is long enough to take real typing effort")
    }
}
