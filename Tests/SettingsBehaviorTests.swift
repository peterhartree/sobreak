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
            ("launch decision resumes after quick relaunch", testLaunchDecisionQuickRelaunch),
            ("launch decision resets after long dead gap", testLaunchDecisionLongGap),
            ("launch decision handles locked-at-death cases", testLaunchDecisionLocked),
            ("launch decision waits out a currently locked screen", testLaunchDecisionWhileScreenLocked),
            ("a short lock keeps the snooze escalation", testSnoozeSurvivesShortLock),
            ("launch decision resets on missing or bad state", testLaunchDecisionBadState),
            ("snooze friction keeps escalating", testSnoozeFrictionEscalates),
            ("snooze code must be typed backwards", testSnoozeCodeTyping),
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

    static func testSnoozeFrictionEscalates() throws {
        let delays = (0...8).map { SnoozeFriction.unlockDelay(snoozeCount: $0, first: 5, second: 10) }
        try expectEqual(delays, [5, 10, 20, 40, 80, 160, 180, 180, 180], "Unlock delays")
        try expectEqual(SnoozeFriction.unlockDelay(snoozeCount: 3, first: 0, second: 0), 20, "A zero setting still escalates")
        let lengths = (0...9).map { SnoozeFriction.codeLength(snoozeCount: $0) }
        try expectEqual(lengths, [nil, nil, nil, 10, 12, 14, 16, 18, 20, 20], "Code lengths")
        try expectEqual(SnoozeFriction.codeLength(snoozeCount: .max), 20, "Huge counts stay capped")
        try expectEqual(SnoozeFriction.unlockDelay(snoozeCount: .max, first: 5, second: 10), 180, "Huge counts stay capped")
        try expectEqual(SnoozeFriction.code(snoozeCount: 4)?.count, 12, "Code has the requested length")
    }

    static func testSnoozeCodeTyping() throws {
        try expect(SnoozeFriction.isSolved("cba", code: "abc"), "Reversed code solves")
        try expect(SnoozeFriction.isSolved("CBA", code: "abc"), "Case is ignored")
        try expect(!SnoozeFriction.isSolved("abc", code: "abc"), "Forward code does not solve")
        try expect(SnoozeFriction.acceptsEdit(from: "cb", to: "cba"), "Typing at the end is allowed")
        try expect(SnoozeFriction.acceptsEdit(from: "cba", to: ""), "Deleting is allowed")
        try expect(!SnoozeFriction.acceptsEdit(from: "", to: "cba"), "Paste is rejected")
        try expect(!SnoozeFriction.acceptsEdit(from: "a", to: "ba"), "Typing forwards at the start is rejected")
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
