import Cocoa
import SwiftUI
import Combine
import IOKit.pwr_mgt
import Carbon.HIToolbox
import Darwin

// MARK: - Configuration

struct Config {
    #if DEBUG
    static let workDuration: TimeInterval = 5           // 5 seconds for testing
    static let amberLeadTime: TimeInterval = 2           // amber for the final 2s
    static let snoozeDuration: TimeInterval = 600        // 10 minutes (first snooze)
    static let shortSnoozeDuration: TimeInterval = 300   // 5 minutes (second snooze)
    static let thirdSnoozeDuration: TimeInterval = 180       // 3 minutes (third snooze)
    static let persistentSnoozeDuration: TimeInterval = 60   // 1 minute (fourth+ snooze)
    static let gracePeriod: TimeInterval = 120           // 2 minutes
    static let nagAfter: TimeInterval = 300              // 5 minutes
    static let finalExtension: TimeInterval = 60         // 1 more minute
    #else
    static let workDuration: TimeInterval = 3600         // 60 minutes
    static let amberLeadTime: TimeInterval = 300         // final 5 minutes
    static let snoozeDuration: TimeInterval = 600        // 10 minutes (first snooze)
    static let shortSnoozeDuration: TimeInterval = 300   // 5 minutes (second snooze)
    static let thirdSnoozeDuration: TimeInterval = 180       // 3 minutes (third snooze)
    static let persistentSnoozeDuration: TimeInterval = 60   // 1 minute (fourth+ snooze)
    static let gracePeriod: TimeInterval = 120           // 2 minutes
    static let nagAfter: TimeInterval = 300              // 5 minutes
    static let finalExtension: TimeInterval = 60         // 1 more minute
    #endif

    static let assertionCheckInterval: TimeInterval = 10
    static let menuBarUpdateInterval: TimeInterval = 1
    static let firstSnoozeConfirmationDelay: TimeInterval = 5
    static let repeatedSnoozeConfirmationDelay: TimeInterval = 10
    static let mediaHoldoffReleaseDelay: TimeInterval = 180
    static let lockResetThreshold: TimeInterval = 300    // reset break counter only if locked ≥ 5 min

    #if DEBUG
    static let maxMediaDeferral: TimeInterval = 30       // short cap for testing
    #else
    static let maxMediaDeferral: TimeInterval = 10800    // media can defer a due break by at most 3 h (movie-length)
    #endif
}

// MARK: - Settings

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Keys {
        #if DEBUG
        private static let prefix = "debug."
        #else
        private static let prefix = ""
        #endif

        static let workDurationMinutes = prefix + "settings.workDurationMinutes"
        static let amberLeadMinutes = prefix + "settings.amberLeadMinutes"
        static let firstSnoozeMinutes = prefix + "settings.firstSnoozeMinutes"
        static let secondSnoozeMinutes = prefix + "settings.secondSnoozeMinutes"
        static let thirdSnoozeMinutes = prefix + "settings.thirdSnoozeMinutes"
        static let laterSnoozeMinutes = prefix + "settings.laterSnoozeMinutes"
        static let wrapUpMinutes = prefix + "settings.wrapUpMinutes"
        static let finalExtensionMinutes = prefix + "settings.finalExtensionMinutes"
        static let mediaDeferralEnabled = prefix + "settings.mediaDeferralEnabled"
        static let mediaHoldoffMinutes = prefix + "settings.mediaHoldoffMinutes"
        static let soundEnabled = prefix + "settings.soundEnabled"
        static let shortPomodoroMinutes = prefix + "settings.shortPomodoroMinutes"
        static let longPomodoroMinutes = prefix + "settings.longPomodoroMinutes"
        static let lockResetMinutes = prefix + "settings.lockResetMinutes"
        static let firstSnoozeConfirmationSeconds = prefix + "settings.firstSnoozeConfirmationSeconds"
        static let repeatedSnoozeConfirmationSeconds = prefix + "settings.repeatedSnoozeConfirmationSeconds"
    }

    private let defaults: UserDefaults
    private var isLoading = true

    @Published var workDurationMinutes: Double { didSet { save(Keys.workDurationMinutes, workDurationMinutes) } }
    @Published var amberLeadMinutes: Double { didSet { save(Keys.amberLeadMinutes, amberLeadMinutes) } }
    @Published var firstSnoozeMinutes: Double { didSet { save(Keys.firstSnoozeMinutes, firstSnoozeMinutes) } }
    @Published var secondSnoozeMinutes: Double { didSet { save(Keys.secondSnoozeMinutes, secondSnoozeMinutes) } }
    @Published var thirdSnoozeMinutes: Double { didSet { save(Keys.thirdSnoozeMinutes, thirdSnoozeMinutes) } }
    @Published var laterSnoozeMinutes: Double { didSet { save(Keys.laterSnoozeMinutes, laterSnoozeMinutes) } }
    @Published var wrapUpMinutes: Double { didSet { save(Keys.wrapUpMinutes, wrapUpMinutes) } }
    @Published var finalExtensionMinutes: Double { didSet { save(Keys.finalExtensionMinutes, finalExtensionMinutes) } }
    @Published var mediaDeferralEnabled: Bool { didSet { save(Keys.mediaDeferralEnabled, mediaDeferralEnabled) } }
    @Published var mediaHoldoffMinutes: Double { didSet { save(Keys.mediaHoldoffMinutes, mediaHoldoffMinutes) } }
    @Published var soundEnabled: Bool { didSet { save(Keys.soundEnabled, soundEnabled) } }
    @Published var shortPomodoroMinutes: Double { didSet { save(Keys.shortPomodoroMinutes, shortPomodoroMinutes) } }
    @Published var longPomodoroMinutes: Double { didSet { save(Keys.longPomodoroMinutes, longPomodoroMinutes) } }
    @Published var lockResetMinutes: Double { didSet { save(Keys.lockResetMinutes, lockResetMinutes) } }
    @Published var firstSnoozeConfirmationSeconds: Double { didSet { save(Keys.firstSnoozeConfirmationSeconds, firstSnoozeConfirmationSeconds) } }
    @Published var repeatedSnoozeConfirmationSeconds: Double { didSet { save(Keys.repeatedSnoozeConfirmationSeconds, repeatedSnoozeConfirmationSeconds) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        workDurationMinutes = Self.double(defaults, Keys.workDurationMinutes, Config.workDuration / 60, Self.workDurationRange)
        amberLeadMinutes = Self.double(defaults, Keys.amberLeadMinutes, Config.amberLeadTime / 60, 0...30)
        firstSnoozeMinutes = Self.double(defaults, Keys.firstSnoozeMinutes, Config.snoozeDuration / 60, 1...60)
        secondSnoozeMinutes = Self.double(defaults, Keys.secondSnoozeMinutes, Config.shortSnoozeDuration / 60, 1...60)
        thirdSnoozeMinutes = Self.double(defaults, Keys.thirdSnoozeMinutes, Config.thirdSnoozeDuration / 60, 1...60)
        laterSnoozeMinutes = Self.double(defaults, Keys.laterSnoozeMinutes, Config.persistentSnoozeDuration / 60, 1...30)
        wrapUpMinutes = Self.double(defaults, Keys.wrapUpMinutes, Config.gracePeriod / 60, 1...15)
        finalExtensionMinutes = Self.double(defaults, Keys.finalExtensionMinutes, Config.finalExtension / 60, 1...10)
        mediaDeferralEnabled = Self.bool(defaults, Keys.mediaDeferralEnabled, true)
        mediaHoldoffMinutes = Self.double(defaults, Keys.mediaHoldoffMinutes, Config.mediaHoldoffReleaseDelay / 60, 0...15)
        soundEnabled = Self.bool(defaults, Keys.soundEnabled, true)
        shortPomodoroMinutes = Self.double(defaults, Keys.shortPomodoroMinutes, 25, 5...90)
        longPomodoroMinutes = Self.double(defaults, Keys.longPomodoroMinutes, 45, 5...120)
        lockResetMinutes = Self.double(defaults, Keys.lockResetMinutes, Config.lockResetThreshold / 60, Self.lockResetRange)
        firstSnoozeConfirmationSeconds = Self.double(defaults, Keys.firstSnoozeConfirmationSeconds, Config.firstSnoozeConfirmationDelay, 0...30)
        repeatedSnoozeConfirmationSeconds = Self.double(defaults, Keys.repeatedSnoozeConfirmationSeconds, Config.repeatedSnoozeConfirmationDelay, 0...30)
        isLoading = false
    }

    var workDuration: TimeInterval { minutesToSeconds(workDurationMinutes, minimum: 1) }
    var amberLeadTime: TimeInterval { min(minutesToSeconds(amberLeadMinutes, minimum: 0), max(0, workDuration - 1)) }
    var snoozeDuration: TimeInterval { minutesToSeconds(firstSnoozeMinutes, minimum: 1) }
    var shortSnoozeDuration: TimeInterval { minutesToSeconds(secondSnoozeMinutes, minimum: 1) }
    var thirdSnoozeDuration: TimeInterval { minutesToSeconds(thirdSnoozeMinutes, minimum: 1) }
    var persistentSnoozeDuration: TimeInterval { minutesToSeconds(laterSnoozeMinutes, minimum: 1) }
    var gracePeriod: TimeInterval { minutesToSeconds(wrapUpMinutes, minimum: 1) }
    var finalExtension: TimeInterval { minutesToSeconds(finalExtensionMinutes, minimum: 1) }
    var mediaHoldoffReleaseDelay: TimeInterval { minutesToSeconds(mediaHoldoffMinutes, minimum: 0) }
    var lockResetThreshold: TimeInterval { minutesToSeconds(lockResetMinutes, minimum: Self.lockResetRange.lowerBound * 60) }
    var firstSnoozeConfirmationDelay: TimeInterval { max(0, firstSnoozeConfirmationSeconds) }
    var repeatedSnoozeConfirmationDelay: TimeInterval { max(0, repeatedSnoozeConfirmationSeconds) }
    var shortPomodoroMinutesInt: Int { max(1, Int(shortPomodoroMinutes.rounded())) }
    var longPomodoroMinutesInt: Int { max(1, Int(longPomodoroMinutes.rounded())) }

    func resetToDefaults() {
        workDurationMinutes = Config.workDuration / 60
        amberLeadMinutes = Config.amberLeadTime / 60
        firstSnoozeMinutes = Config.snoozeDuration / 60
        secondSnoozeMinutes = Config.shortSnoozeDuration / 60
        thirdSnoozeMinutes = Config.thirdSnoozeDuration / 60
        laterSnoozeMinutes = Config.persistentSnoozeDuration / 60
        wrapUpMinutes = Config.gracePeriod / 60
        finalExtensionMinutes = Config.finalExtension / 60
        mediaDeferralEnabled = true
        mediaHoldoffMinutes = Config.mediaHoldoffReleaseDelay / 60
        soundEnabled = true
        shortPomodoroMinutes = 25
        longPomodoroMinutes = 45
        lockResetMinutes = Config.lockResetThreshold / 60
        firstSnoozeConfirmationSeconds = Config.firstSnoozeConfirmationDelay
        repeatedSnoozeConfirmationSeconds = Config.repeatedSnoozeConfirmationDelay
    }

    static var workDurationRange: ClosedRange<Double> {
        (Config.workDuration < 60 ? Config.workDuration / 60 : 1)...180
    }

    // Floor of 5 min in release so a token screen lock can't reset the break clock.
    static var lockResetRange: ClosedRange<Double> {
        #if DEBUG
        return 1...30
        #else
        return 5...30
        #endif
    }

    private static func double(_ defaults: UserDefaults, _ key: String, _ fallback: Double, _ range: ClosedRange<Double>) -> Double {
        let value = defaults.object(forKey: key) == nil ? fallback : defaults.double(forKey: key)
        guard value.isFinite else { return fallback }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    private static func bool(_ defaults: UserDefaults, _ key: String, _ fallback: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }

    private func minutesToSeconds(_ minutes: Double, minimum: TimeInterval) -> TimeInterval {
        max(minimum, minutes * 60)
    }

    private func save(_ key: String, _ value: Double) {
        guard !isLoading else { return }
        defaults.set(value, forKey: key)
    }

    private func save(_ key: String, _ value: Bool) {
        guard !isLoading else { return }
        defaults.set(value, forKey: key)
    }

}

// MARK: - Persisted Runtime State

/// Enforcement state that survives relaunch, so quitting or killing the app
/// never resets the break clock.
struct PersistedState {
    enum CoarsePhase: String {
        case working, alert, grace, nagging
    }

    enum LaunchDecision: Equatable {
        case fresh
        case resume(shiftWorkStartBy: TimeInterval)
        /// The screen is locked right now (relaunch mid-lock after a crash,
        /// update or kickstart): re-arm the lock and let the ordinary unlock
        /// handler credit the full locked interval.
        case waitForUnlock(lockedAt: Date)
    }

    private enum Keys {
        #if DEBUG
        private static let prefix = "debug."
        #else
        private static let prefix = ""
        #endif

        static let workStartTime = prefix + "state.workStartTime"
        static let snoozeCount = prefix + "state.snoozeCount"
        static let snoozeUntil = prefix + "state.snoozeUntil"
        static let activeWorkDuration = prefix + "state.activeWorkDuration"
        static let activeAmberLeadTime = prefix + "state.activeAmberLeadTime"
        static let pomodoroStart = prefix + "state.pomodoroStart"
        static let pomodoroDuration = prefix + "state.pomodoroDuration"
        static let alertPendingSince = prefix + "state.alertPendingSince"
        static let coarsePhase = prefix + "state.coarsePhase"
        static let lockedAt = prefix + "state.lockedAt"
        static let pausedUntil = prefix + "state.pausedUntil"
        static let lastAliveAt = prefix + "state.lastAliveAt"
    }

    var workStartTime: Date?
    var snoozeCount: Int = 0
    var snoozeUntil: Date?
    var activeWorkDuration: TimeInterval?
    var activeAmberLeadTime: TimeInterval?
    var pomodoroStart: Date?
    var pomodoroDuration: TimeInterval?
    var alertPendingSince: Date?
    var coarsePhase: CoarsePhase = .working
    var lockedAt: Date?
    var pausedUntil: Date?
    var lastAliveAt: Date?

    /// Decides how to treat persisted state at launch. Pure so it is unit-testable.
    /// Dead time (app not running) counts as a break once it reaches the lock-reset
    /// threshold; a quick kill/relaunch resumes the clock unchanged. Time spent with
    /// the screen locked is credited back, mirroring the live unlock handler.
    static func launchDecision(now: Date, lastAliveAt: Date?, lockedAt: Date?,
                               workStartTime: Date?, lockResetThreshold: TimeInterval,
                               screenIsLocked: Bool = false) -> LaunchDecision {
        if screenIsLocked {
            // The lock is still in progress, so no elapsed-time judgement is
            // possible yet. Keep the earliest credible lock start; a missing
            // one (crash before persisting) falls back to the last heartbeat.
            let lockStart = lockedAt ?? lastAliveAt ?? now
            return .waitForUnlock(lockedAt: min(lockStart, now))
        }
        guard let workStartTime, workStartTime <= now else { return .fresh }
        if let lockedAt {
            let gap = now.timeIntervalSince(lockedAt)
            return gap >= lockResetThreshold ? .fresh : .resume(shiftWorkStartBy: max(0, gap))
        }
        guard let lastAliveAt, lastAliveAt <= now else { return .fresh }
        let gap = now.timeIntervalSince(lastAliveAt)
        return gap >= lockResetThreshold ? .fresh : .resume(shiftWorkStartBy: 0)
    }

    /// Snooze escalation that survives an unlock. A lock shorter than the reset
    /// threshold is not a break, so the snooze count must carry over; otherwise
    /// lock/unlock would restore the first, longest snooze. A pending snooze
    /// deadline shifts by the locked time, as the work clock does.
    static func snoozeAfterUnlock(lockDuration: TimeInterval, lockResetThreshold: TimeInterval,
                                  snoozeCount: Int, snoozeUntil: Date?) -> (count: Int, until: Date?) {
        guard lockDuration < lockResetThreshold else { return (0, nil) }
        return (snoozeCount, snoozeUntil.map { $0.addingTimeInterval(max(0, lockDuration)) })
    }

    static func load(from defaults: UserDefaults = .standard) -> PersistedState {
        var state = PersistedState()
        state.workStartTime = date(defaults, Keys.workStartTime)
        state.snoozeCount = defaults.integer(forKey: Keys.snoozeCount)
        state.snoozeUntil = date(defaults, Keys.snoozeUntil)
        state.activeWorkDuration = interval(defaults, Keys.activeWorkDuration)
        state.activeAmberLeadTime = interval(defaults, Keys.activeAmberLeadTime)
        state.pomodoroStart = date(defaults, Keys.pomodoroStart)
        state.pomodoroDuration = interval(defaults, Keys.pomodoroDuration)
        state.alertPendingSince = date(defaults, Keys.alertPendingSince)
        state.coarsePhase = defaults.string(forKey: Keys.coarsePhase).flatMap(CoarsePhase.init) ?? .working
        state.lockedAt = date(defaults, Keys.lockedAt)
        state.pausedUntil = date(defaults, Keys.pausedUntil)
        state.lastAliveAt = date(defaults, Keys.lastAliveAt)
        return state
    }

    func save(to defaults: UserDefaults = .standard) {
        Self.set(defaults, Keys.workStartTime, workStartTime)
        defaults.set(snoozeCount, forKey: Keys.snoozeCount)
        Self.set(defaults, Keys.snoozeUntil, snoozeUntil)
        Self.set(defaults, Keys.activeWorkDuration, activeWorkDuration)
        Self.set(defaults, Keys.activeAmberLeadTime, activeAmberLeadTime)
        Self.set(defaults, Keys.pomodoroStart, pomodoroStart)
        Self.set(defaults, Keys.pomodoroDuration, pomodoroDuration)
        Self.set(defaults, Keys.alertPendingSince, alertPendingSince)
        defaults.set(coarsePhase.rawValue, forKey: Keys.coarsePhase)
        Self.set(defaults, Keys.lockedAt, lockedAt)
        Self.set(defaults, Keys.pausedUntil, pausedUntil)
        Self.set(defaults, Keys.lastAliveAt, lastAliveAt)
    }

    static func writeHeartbeat(_ date: Date = Date(), to defaults: UserDefaults = .standard) {
        defaults.set(date.timeIntervalSince1970, forKey: Keys.lastAliveAt)
    }

    private static func date(_ defaults: UserDefaults, _ key: String) -> Date? {
        guard defaults.object(forKey: key) != nil else { return nil }
        let value = defaults.double(forKey: key)
        guard value.isFinite, value > 0 else { return nil }
        return Date(timeIntervalSince1970: value)
    }

    private static func interval(_ defaults: UserDefaults, _ key: String) -> TimeInterval? {
        guard defaults.object(forKey: key) != nil else { return nil }
        let value = defaults.double(forKey: key)
        guard value.isFinite, value > 0 else { return nil }
        return value
    }

    private static func set(_ defaults: UserDefaults, _ key: String, _ value: Date?) {
        if let value {
            defaults.set(value.timeIntervalSince1970, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func set(_ defaults: UserDefaults, _ key: String, _ value: TimeInterval?) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

// MARK: - Settings Snapshot and Weakening Gate

/// Value copy of all settings, used as the editable draft in the Settings UI
/// so changes only apply on Save (and weakening ones only after the challenge).
struct SettingsSnapshot: Equatable {
    var workDurationMinutes: Double
    var amberLeadMinutes: Double
    var firstSnoozeMinutes: Double
    var secondSnoozeMinutes: Double
    var thirdSnoozeMinutes: Double
    var laterSnoozeMinutes: Double
    var wrapUpMinutes: Double
    var finalExtensionMinutes: Double
    var mediaDeferralEnabled: Bool
    var mediaHoldoffMinutes: Double
    var soundEnabled: Bool
    var shortPomodoroMinutes: Double
    var longPomodoroMinutes: Double
    var lockResetMinutes: Double
    var firstSnoozeConfirmationSeconds: Double
    var repeatedSnoozeConfirmationSeconds: Double

    init(from settings: AppSettings) {
        workDurationMinutes = settings.workDurationMinutes
        amberLeadMinutes = settings.amberLeadMinutes
        firstSnoozeMinutes = settings.firstSnoozeMinutes
        secondSnoozeMinutes = settings.secondSnoozeMinutes
        thirdSnoozeMinutes = settings.thirdSnoozeMinutes
        laterSnoozeMinutes = settings.laterSnoozeMinutes
        wrapUpMinutes = settings.wrapUpMinutes
        finalExtensionMinutes = settings.finalExtensionMinutes
        mediaDeferralEnabled = settings.mediaDeferralEnabled
        mediaHoldoffMinutes = settings.mediaHoldoffMinutes
        soundEnabled = settings.soundEnabled
        shortPomodoroMinutes = settings.shortPomodoroMinutes
        longPomodoroMinutes = settings.longPomodoroMinutes
        lockResetMinutes = settings.lockResetMinutes
        firstSnoozeConfirmationSeconds = settings.firstSnoozeConfirmationSeconds
        repeatedSnoozeConfirmationSeconds = settings.repeatedSnoozeConfirmationSeconds
    }

    private init() {
        workDurationMinutes = Config.workDuration / 60
        amberLeadMinutes = Config.amberLeadTime / 60
        firstSnoozeMinutes = Config.snoozeDuration / 60
        secondSnoozeMinutes = Config.shortSnoozeDuration / 60
        thirdSnoozeMinutes = Config.thirdSnoozeDuration / 60
        laterSnoozeMinutes = Config.persistentSnoozeDuration / 60
        wrapUpMinutes = Config.gracePeriod / 60
        finalExtensionMinutes = Config.finalExtension / 60
        mediaDeferralEnabled = true
        mediaHoldoffMinutes = Config.mediaHoldoffReleaseDelay / 60
        soundEnabled = true
        shortPomodoroMinutes = 25
        longPomodoroMinutes = 45
        lockResetMinutes = Config.lockResetThreshold / 60
        firstSnoozeConfirmationSeconds = Config.firstSnoozeConfirmationDelay
        repeatedSnoozeConfirmationSeconds = Config.repeatedSnoozeConfirmationDelay
    }

    static let defaults = SettingsSnapshot()

    func apply(to settings: AppSettings) {
        settings.workDurationMinutes = workDurationMinutes
        settings.amberLeadMinutes = amberLeadMinutes
        settings.firstSnoozeMinutes = firstSnoozeMinutes
        settings.secondSnoozeMinutes = secondSnoozeMinutes
        settings.thirdSnoozeMinutes = thirdSnoozeMinutes
        settings.laterSnoozeMinutes = laterSnoozeMinutes
        settings.wrapUpMinutes = wrapUpMinutes
        settings.finalExtensionMinutes = finalExtensionMinutes
        settings.mediaDeferralEnabled = mediaDeferralEnabled
        settings.mediaHoldoffMinutes = mediaHoldoffMinutes
        settings.soundEnabled = soundEnabled
        settings.shortPomodoroMinutes = shortPomodoroMinutes
        settings.longPomodoroMinutes = longPomodoroMinutes
        settings.lockResetMinutes = lockResetMinutes
        settings.firstSnoozeConfirmationSeconds = firstSnoozeConfirmationSeconds
        settings.repeatedSnoozeConfirmationSeconds = repeatedSnoozeConfirmationSeconds
    }

}

/// Classifies settings changes by whether they weaken break enforcement.
/// Weakening changes require the typing challenge before they apply.
enum SettingsGate {
    struct Rule {
        let label: String
        let increaseWeakens: Bool
        let unit: String  // empty for toggles
        let value: (SettingsSnapshot) -> Double
    }

    static let rules: [Rule] = [
        Rule(label: "Break reminder after", increaseWeakens: true, unit: "min", value: { $0.workDurationMinutes }),
        Rule(label: "First snooze", increaseWeakens: true, unit: "min", value: { $0.firstSnoozeMinutes }),
        Rule(label: "Second snooze", increaseWeakens: true, unit: "min", value: { $0.secondSnoozeMinutes }),
        Rule(label: "Third snooze", increaseWeakens: true, unit: "min", value: { $0.thirdSnoozeMinutes }),
        Rule(label: "Later snoozes", increaseWeakens: true, unit: "min", value: { $0.laterSnoozeMinutes }),
        Rule(label: "Wrap-up countdown", increaseWeakens: true, unit: "min", value: { $0.wrapUpMinutes }),
        Rule(label: "Extra time button", increaseWeakens: true, unit: "min", value: { $0.finalExtensionMinutes }),
        Rule(label: "Wait after media stops", increaseWeakens: true, unit: "min", value: { $0.mediaHoldoffMinutes }),
        Rule(label: "Short focus timer", increaseWeakens: true, unit: "min", value: { $0.shortPomodoroMinutes }),
        Rule(label: "Long focus timer", increaseWeakens: true, unit: "min", value: { $0.longPomodoroMinutes }),
        Rule(label: "Defer reminders during video or calls", increaseWeakens: true, unit: "", value: { $0.mediaDeferralEnabled ? 1 : 0 }),
        Rule(label: "First snooze unlock delay", increaseWeakens: false, unit: "sec", value: { $0.firstSnoozeConfirmationSeconds }),
        Rule(label: "Second snooze unlock delay", increaseWeakens: false, unit: "sec", value: { $0.repeatedSnoozeConfirmationSeconds }),
        Rule(label: "Reset after screen locked for", increaseWeakens: false, unit: "min", value: { $0.lockResetMinutes }),
        Rule(label: "Play reminder sounds", increaseWeakens: false, unit: "", value: { $0.soundEnabled ? 1 : 0 }),
    ]

    /// Human-readable descriptions of the changes that weaken enforcement, or
    /// empty when everything in the draft is neutral or strengthening.
    static func weakeningChanges(from old: SettingsSnapshot, to new: SettingsSnapshot) -> [String] {
        rules.compactMap { rule in
            let before = rule.value(old)
            let after = rule.value(new)
            guard before != after else { return nil }
            let weakens = rule.increaseWeakens ? after > before : after < before
            guard weakens else { return nil }
            if rule.unit.isEmpty {
                return "\(rule.label): \(after == 1 ? "on" : "off")"
            }
            return "\(rule.label): \(Int(before)) → \(Int(after)) \(rule.unit)"
        }
    }
}

// MARK: - AI Wow Colour Palette

struct Palette {
    static let paper = NSColor(red: 1.0, green: 0.976, blue: 0.890, alpha: 1.0)        // #FFF9E3
    static let paperDark = NSColor(red: 0.949, green: 0.941, blue: 0.898, alpha: 1.0)   // #F2F0E5
    static let ink = NSColor(red: 0.063, green: 0.059, blue: 0.059, alpha: 1.0)          // #100F0F
    static let gray = NSColor(red: 0.529, green: 0.522, blue: 0.502, alpha: 1.0)         // #878580

    static let vividPink = NSColor(red: 0.910, green: 0.212, blue: 0.561, alpha: 1.0)    // #E8368F
    static let vividOrange = NSColor(red: 0.910, green: 0.459, blue: 0.039, alpha: 1.0)  // #E8750A
    static let vividYellow = NSColor(red: 0.941, green: 0.769, blue: 0.188, alpha: 1.0)  // #F0C430
    static let vividCyan = NSColor(red: 0.078, green: 0.722, blue: 0.651, alpha: 1.0)    // #14B8A6
    static let vividPurple = NSColor(red: 0.608, green: 0.427, blue: 0.843, alpha: 1.0)  // #9B6DD7

    // SwiftUI versions
    static let suiPaper = Color(red: 1.0, green: 0.976, blue: 0.890)
    static let suiPaperDark = Color(red: 0.949, green: 0.941, blue: 0.898)
    static let suiInk = Color(red: 0.063, green: 0.059, blue: 0.059)
    static let suiGray = Color(red: 0.529, green: 0.522, blue: 0.502)
    static let suiPink = Color(red: 0.910, green: 0.212, blue: 0.561)
    static let suiOrange = Color(red: 0.910, green: 0.459, blue: 0.039)
    static let suiYellow = Color(red: 0.941, green: 0.769, blue: 0.188)
    static let suiCyan = Color(red: 0.078, green: 0.722, blue: 0.651)
    static let suiPurple = Color(red: 0.608, green: 0.427, blue: 0.843)
}

// MARK: - Messages

struct Messages {
    static let firstAlert = [
        "much focus! break time?",
        "wow, solid stretch. your eyes and brain would love a break.",
        "very impressive streak. time to step away?",
        "such dedication! how about a break?",
        "you've been going strong. much work. break time?",
    ]

    /// Hour-specific variants — only valid when elapsed ≈ 60 min.
    static let firstAlertHour = [
        "much focus! you've been at it for an hour. break time?",
        "wow, an hour already! your eyes and brain would love a break.",
        "one hour of solid work. very impressive. time to step away?",
        "such dedication! sixty minutes of focus. how about a break?",
        "you've been going strong for an hour. much work. break time?",
    ]

    static func firstAlertPool(elapsedMinutes: Int) -> [String] {
        if abs(elapsedMinutes - 60) <= 5 {
            return firstAlert + firstAlertHour
        }
        return firstAlert
    }

    static let snoozeEscalation = [
        "still going? very determined. break whenever you're ready, fren.",
        "such snooze. your future self would appreciate a stretch.",
        "quite the streak! but seriously, a short break works wonders.",
        "many snooze. such stubborn. your chair is starting to worry.",
        "very committed. wow. five minutes won't undo that.",
    ]

    static func snoozeEscalationFallback(snoozeCount: Int) -> String {
        "doge has asked nicely \(snoozeCount) times now. please take break."
    }

    static let graceCountdown = "wrapping up..."
    static let nagMessage = [
        "still here? you said you'd take a break. such betrayal.",
        "wow. much disappoint. doge has been very patient.",
    ]
    static let nagSubtle = "your break is waiting for you."

    static let fiveMoreMinutesMessage = "one more minute..."
    static let fiveMoreMinutesSubtitle = "then it's really break time, fren"

    static let pomodoroStarted = [
        "such focus. very productive. wow.",
        "much ambition. let's go.",
        "focus mode: activated. wow.",
        "deep work time. very serious.",
        "locked in. such determination.",
        "go time. much energy.",
    ]
}

// MARK: - Typing Challenge Words

/// Word pool for the anti-impulse typing challenge that gates pausing the app
/// and weakening its settings.
enum ChallengeWords {
    static let all: [String] = [
        "about", "above", "actor", "adapt", "admit", "adopt", "after", "again",
        "agree", "ahead", "alarm", "album", "alert", "alike", "alive", "allow",
        "alone", "along", "among", "anger", "angle", "ankle", "apple", "apply",
        "arena", "argue", "arise", "armor", "aroma", "array", "arrow", "asset",
        "avoid", "awake", "award", "aware", "badge", "baker", "basic", "beach",
        "began", "begin", "being", "below", "bench", "berry", "birth", "black",
        "blade", "blame", "blank", "blend", "block", "board", "bonus", "boost",
        "bound", "brain", "brand", "brave", "bread", "break", "brick", "brief",
        "bring", "broad", "brown", "brush", "build", "bunch", "burst", "cabin",
        "cable", "candle", "canyon", "carbon", "castle", "cattle", "cellar", "chance",
        "change", "charge", "cherry", "choice", "circle", "clever", "closet", "cloud",
        "coast", "coffee", "column", "common", "copper", "corner", "cotton", "county",
        "cousin", "cradle", "crayon", "cream", "credit", "cricket", "crystal", "curtain",
        "danger", "decade", "degree", "delight", "dinner", "dollar", "donkey", "double",
        "dragon", "drawer", "eager", "early", "earth", "eight", "elbow", "empty",
    ]

    static func prompt(count: Int = 13) -> String {
        Array(all.shuffled().prefix(count)).joined(separator: " ")
    }
}

// MARK: - Snooze Friction

/// Every way of putting off a due break ("Snooze" and "1 more minute") adds to
/// one count, and each one makes the next harder: the unlock countdown doubles,
/// then a random code has to be typed backwards, and the code gets longer.
enum SnoozeFriction {
    static let maxUnlockDelay: TimeInterval = 180
    static let snoozesBeforeCode = 3
    static let codeLengthRange = 10...20
    /// No characters that are easily mistaken for each other (0/o, 1/l/i).
    static let codeAlphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")

    static func unlockDelay(snoozeCount: Int, first: TimeInterval, second: TimeInterval) -> TimeInterval {
        guard snoozeCount > 0 else { return first }
        // Floor the base so a zero setting still escalates.
        return min(max(second, 5) * pow(2, Double(min(snoozeCount - 1, 10))), maxUnlockDelay)
    }

    /// Nil while a snooze still needs only the countdown.
    static func codeLength(snoozeCount: Int) -> Int? {
        guard snoozeCount >= snoozesBeforeCode else { return nil }
        let extra = min(snoozeCount - snoozesBeforeCode, codeLengthRange.count) * 2
        return min(codeLengthRange.lowerBound + extra, codeLengthRange.upperBound)
    }

    static func code(snoozeCount: Int) -> String? {
        codeLength(snoozeCount: snoozeCount).map { length in
            String((0..<length).map { _ in codeAlphabet.randomElement()! })
        }
    }

    /// Only typing or deleting at the end counts. This rejects paste, and typing
    /// the code forwards with the cursor moved back to the start each time.
    static func acceptsEdit(from old: String, to new: String) -> Bool {
        old.hasPrefix(new) || (new.hasPrefix(old) && new.count == old.count + 1)
    }

    static func isSolved(_ input: String, code: String) -> Bool {
        input.lowercased() == String(code.reversed())
    }
}

// MARK: - Doge Images

enum DogeImage: String, CaseIterable {
    // Happy (snoozeCount=0)
    case happy1Tea = "doge-happy-1-tea"
    case happy2Wave = "doge-happy-2-wave"
    case happy3Peek = "doge-happy-3-peek"
    // Nudge (snoozeCount 1-2)
    case nudge1Watch = "doge-nudge-1-watch"
    case nudge2Sign = "doge-nudge-2-sign"
    case nudge3Poke = "doge-nudge-3-poke"
    // Sassy (snoozeCount 3+)
    case sassy1Crossed = "doge-sassy-1-crossed"
    case sassy2Facepalm = "doge-sassy-2-facepalm"
    case sassy3Flopped = "doge-sassy-3-flopped"
    // Stretch (grace countdown)
    case stretch1Bow = "doge-stretch-1-bow"
    // Focused (pomodoro toast)
    case focused1Headband = "doge-focused-1-headband"
    case focused2Flex = "doge-focused-2-flex"

    /// Load the small (256px) transparent version for UI display.
    /// Fallback chain: small → transparent → original.
    var nsImage: NSImage? {
        let candidates = [rawValue + "-small", rawValue + "-transparent", rawValue]
        let bundle = Bundle.main
        for name in candidates {
            if let url = bundle.url(forResource: name, withExtension: "png", subdirectory: "images") {
                return NSImage(contentsOf: url)
            }
        }
        // Fallback: check relative to executable
        let execURL = URL(fileURLWithPath: CommandLine.arguments[0])
        for name in candidates {
            let url = execURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/images/\(name).png")
            if let img = NSImage(contentsOf: url) { return img }
        }
        return nil
    }

    /// The entrance animation style for this doge image
    enum EntranceAnimation {
        case bounce    // happy
        case slide     // nudge
        case dramatic  // sassy/nag
        case wiggle    // stretch
    }

    var entranceAnimation: EntranceAnimation {
        switch self {
        case .happy1Tea, .happy2Wave, .happy3Peek, .focused1Headband, .focused2Flex:
            return .bounce
        case .nudge1Watch, .nudge2Sign, .nudge3Poke:
            return .slide
        case .sassy1Crossed, .sassy2Facepalm, .sassy3Flopped:
            return .dramatic
        case .stretch1Bow:
            return .wiggle
        }
    }

    static let happyImages: [DogeImage] = [.happy1Tea, .happy2Wave, .happy3Peek]
    static let nudgeImages: [DogeImage] = [.nudge1Watch, .nudge2Sign, .nudge3Poke]
    static let sassyImages: [DogeImage] = [.sassy1Crossed, .sassy2Facepalm, .sassy3Flopped]
    static let focusedImages: [DogeImage] = [.focused1Headband, .focused2Flex]
    static let nagImages: [DogeImage] = [.sassy3Flopped, .sassy1Crossed]

    /// Pick the right doge for the current situation
    static func forAlert(snoozeCount: Int) -> DogeImage {
        if snoozeCount == 0 { return happyImages.randomElement()! }
        if snoozeCount <= 2 { return nudgeImages.randomElement()! }
        return sassyImages.randomElement()!
    }

    static var forGrace: DogeImage { .stretch1Bow }
    static var forNag: DogeImage { nagImages.randomElement()! }
    static var forFocused: DogeImage { focusedImages.randomElement()! }
}

// MARK: - App State

enum AppPhase {
    case idle
    case working
    case alertPending
    case alertShown
    case graceCountdown
    case nagging
    case paused
}

/// Observable mirror of the runtime state the Settings UI needs to watch.
final class RuntimeState: ObservableObject {
    @Published var pausedUntil: Date?
}

// MARK: - Power Assertion Checker

enum MediaActivity {
    case none
    /// Video or other playback holding the display awake.
    case media
    /// Microphone, camera or WebRTC in use — a call, even in a background tab.
    case call
}

class MediaDetector {
    static func isMediaActive() -> Bool {
        currentActivity() != .none
    }

    static func currentActivity() -> MediaActivity {
        let (activity, details) = checkAssertions()
        NSLog("[SoBreak] Media check: activity=\(activity)\(details.isEmpty ? "" : " — \(details)")")
        return activity
    }

    /// Scan power assertions held by other processes. Display-sleep assertions indicate
    /// visible video playback. Calls are detected separately because browsers drop the
    /// display-sleep assertion when the call's tab is in the background.
    static func checkAssertions() -> (MediaActivity, String) {
        var assertions: Unmanaged<CFDictionary>?
        let result = IOPMCopyAssertionsByProcess(&assertions)
        guard result == kIOReturnSuccess,
              let cfDict = assertions?.takeRetainedValue() else {
            return (.none, "IOPMCopyAssertionsByProcess failed")
        }

        let mediaTypes: Set<String> = [
            "PreventUserIdleDisplaySleep",
            "NoDisplaySleepAssertion",
        ]

        let selfPID = Int(ProcessInfo.processInfo.processIdentifier)
        var media: [String] = []
        var calls: [String] = []

        // IOPMCopyAssertionsByProcess returns {pid_number: [assertion_dict]}
        let dict = cfDict as NSDictionary
        for (pidKey, value) in dict {
            guard let pid = (pidKey as? NSNumber)?.intValue,
                  pid != selfPID,
                  let assertionList = value as? [[String: Any]] else { continue }

            for assertion in assertionList {
                let processName = assertion["Process Name"] as? String ?? "pid:\(pid)"
                let assertName = assertion["AssertName"] as? String ?? ""
                let resources = assertion["ResourcesUsed"] as? [String] ?? []
                let onBehalfOf = (assertion["AssertionOnBehalfOfPID"] as? NSNumber)?.intValue

                if resources.contains("audio-in") {
                    let clientPath = onBehalfOf.flatMap(executablePath(pid:))
                    if onBehalfOf != selfPID, !isIgnoredMicrophoneClient(clientPath) {
                        let client = clientPath.map { ($0 as NSString).lastPathComponent } ?? "?"
                        calls.append("microphone(\(client))")
                    }
                } else if processName == "cameracaptured" {
                    calls.append("camera")
                } else if assertName == "WebRTC has active PeerConnections" {
                    calls.append("\(processName)(\(pid)):WebRTC")
                } else if let type = assertion["AssertionType"] as? String ?? assertion["AssertType"] as? String,
                          mediaTypes.contains(type) {
                    media.append("\(processName)(\(pid)):\(type)")
                }
            }
        }

        let details = (calls + media).joined(separator: ", ")
        if !calls.isEmpty { return (.call, details) }
        if !media.isEmpty { return (.media, details) }
        return (.none, "no media or call assertions held")
    }

    /// Dictation apps open the microphone only while dictating, which is not a call.
    private static let ignoredMicrophoneApps = ["/Wispr Flow.app/"]

    private static func isIgnoredMicrophoneClient(_ path: String?) -> Bool {
        guard let path else { return false }
        return ignoredMicrophoneApps.contains { path.contains($0) }
    }

    private static func executablePath(pid: Int) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)  // PROC_PIDPATHINFO_MAXSIZE
        guard proc_pidpath(Int32(pid), &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }
}

// MARK: - Overlay Window

class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    /// Handles Return and Enter ahead of any focused control or text field.
    var onReturn: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if let onReturn, event.type == .keyDown,
           [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode)),
           event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) {
            if !event.isARepeat { onReturn() }
            return
        }
        super.sendEvent(event)
    }
}

class OverlayWindowController: NSObject, ObservableObject {
    private enum Metrics {
        static let centerSize = NSSize(width: 400, height: 450)
        static let topSize = NSSize(width: 340, height: 110)
        static let topShadowCompensation: CGFloat = 0
    }

    /// An Enter meant for the app being typed in must not lock the screen just
    /// as the modal appears over it.
    static let returnKeyDelay: TimeInterval = 1
    private var shownAt = Date.distantPast

    private(set) var centerWindow: KeyableWindow?
    private var topWindow: NSWindow?

    @Published var message: String = ""
    @Published var subtitle: String = ""
    @Published var showSnooze: Bool = true
    @Published var showTakeBreak: Bool = true
    @Published var showLockNow: Bool = false
    @Published var showFiveMore: Bool = false
    @Published var countdownText: String = ""
    @Published var showCountdown: Bool = false
    @Published var dogeImage: NSImage?
    @Published var dogeImageEnum: DogeImage = .happy1Tea
    @Published var borderColor: Color = Palette.suiYellow
    @Published var backgroundTint: Color = Palette.suiPaper
    @Published var isCompact: Bool = false
    @Published var snoozeLabel: String = "Snooze 10 min"
    @Published var isSnoozeEnabled: Bool = true
    @Published var fiveMoreLabel: String = "1 more minute"
    @Published var isFiveMoreEnabled: Bool = true
    /// When set, the code to type backwards once the countdown has finished.
    @Published var snoozeCode: String?

    var onSnooze: (() -> Void)?
    var onTakeBreak: (() -> Void)?
    var onLockNow: (() -> Void)?
    var onFiveMore: (() -> Void)?

    enum Position { case center, top }

    func show(playSound: Bool = true, position: Position = .center) {
        createWindowsIfNeeded()

        let activeScreen = activeScreenForMouse()
        let window = window(for: position)
        shownAt = Date()

        positionWindow(window, on: activeScreen, position: position)
        inactiveWindow(for: position)?.orderOut(nil)

        window?.orderFrontRegardless()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        #if DEBUG
        let pos = position
        NSLog("=== Window positioning (immediate) ===")
        NSLog("Position: \(pos == .center ? "center" : "top")")
        NSLog("Screen '\(activeScreen.localizedName)': frame=\(activeScreen.frame)")
        NSLog("Window frame: \(window?.frame ?? .zero)")
        NSLog("ContentView frame: \(window?.contentView?.frame ?? .zero)")
        if let hv = window?.contentView {
            NSLog("ContentView fittingSize: \(hv.fittingSize)")
        }
        // Check again after SwiftUI layout
        let windowRef = window
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard let win = windowRef else { return }
            NSLog("=== Window positioning (after 0.5s) ===")
            NSLog("Window frame: \(win.frame)")
            NSLog("ContentView frame: \(win.contentView?.frame ?? .zero)")
            if let hv = win.contentView {
                NSLog("ContentView fittingSize: \(hv.fittingSize)")
            }
        }
        #endif

        if playSound {
            NSSound(named: "Purr")?.play()
        }
    }

    func dismiss() {
        centerWindow?.orderOut(nil)
        topWindow?.orderOut(nil)
    }

    private func createWindowsIfNeeded() {
        if centerWindow == nil {
            centerWindow = makeWindow(
                size: Metrics.centerSize,
                rootView: OverlayView(controller: self, layout: .center)
                    .frame(width: Metrics.centerSize.width, height: Metrics.centerSize.height)
            )
            centerWindow?.onReturn = { [weak self] in
                guard let self, Date().timeIntervalSince(self.shownAt) >= Self.returnKeyDelay else { return }
                self.onLockNow?()
            }
        }

        if topWindow == nil {
            topWindow = makeWindow(
                size: Metrics.topSize,
                rootView: OverlayView(controller: self, layout: .top)
                    .frame(width: Metrics.topSize.width, height: Metrics.topSize.height, alignment: .top)
            )
        }
    }

    private func makeWindow<Content: View>(size: NSSize, rootView: Content) -> KeyableWindow {
        let hostingView = NSHostingView(
            rootView: rootView
        )
        hostingView.frame = NSRect(origin: .zero, size: size)

        let win = KeyableWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        win.contentView = hostingView
        win.isReleasedWhenClosed = false
        win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)))
        win.isMovableByWindowBackground = true
        win.backgroundColor = .clear
        win.isOpaque = false
        win.hasShadow = true
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        win.contentMinSize = size
        win.contentMaxSize = size
        win.setContentSize(size)
        return win
    }

    private func activeScreenForMouse() -> NSScreen {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { $0.frame.contains(mouseLocation) })
            ?? NSScreen.main
            ?? NSScreen.screens.first!
    }

    private func window(for position: Position) -> NSWindow? {
        switch position {
        case .center:
            return centerWindow
        case .top:
            return topWindow
        }
    }

    private func inactiveWindow(for position: Position) -> NSWindow? {
        switch position {
        case .center:
            return topWindow
        case .top:
            return centerWindow
        }
    }

    private func positionWindow(_ window: NSWindow?, on screen: NSScreen, position: Position) {
        guard let window else { return }

        let size = window.frame.size
        let screenFrame = screen.frame
        let origin: NSPoint

        switch position {
        case .center:
            origin = NSPoint(
                x: screenFrame.midX - size.width / 2,
                y: screenFrame.midY - size.height / 2
            )
        case .top:
            // Use visibleFrame so the dialog sits below the menu bar / notch
            let visibleFrame = screen.visibleFrame
            origin = NSPoint(
                x: screenFrame.midX - size.width / 2,
                y: visibleFrame.maxY - size.height + Metrics.topShadowCompensation
            )
        }

        window.setFrameOrigin(origin)
    }
}

// MARK: - Doge Entrance Animation View

struct DogeEntranceView: View {
    let image: NSImage
    let animation: DogeImage.EntranceAnimation
    let size: CGFloat

    @State private var entered = false
    @State private var floatOffset: CGFloat = 0

    var body: some View {
        // Outer wrapper: idle float
        ZStack {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: size)
                .modifier(EntranceModifier(animation: animation, entered: entered))
        }
        .offset(y: floatOffset)
        .onAppear {
            // Trigger entrance
            withAnimation(entranceSpring) {
                entered = true
            }
            // Start idle float after entrance completes
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                    floatOffset = -4
                }
            }
        }
        .onDisappear {
            entered = false
            floatOffset = 0
        }
    }

    private var entranceSpring: Animation {
        switch animation {
        case .bounce:
            return .spring(response: 0.5, dampingFraction: 0.6)
        case .slide:
            return .spring(response: 0.5, dampingFraction: 0.7)
        case .dramatic:
            return .spring(response: 0.7, dampingFraction: 0.65)
        case .wiggle:
            return .spring(response: 0.5, dampingFraction: 0.6)
        }
    }
}

struct EntranceModifier: ViewModifier {
    let animation: DogeImage.EntranceAnimation
    let entered: Bool

    func body(content: Content) -> some View {
        switch animation {
        case .bounce:
            content
                .offset(y: entered ? 0 : -30)
                .scaleEffect(entered ? 1.0 : 0.8)
                .opacity(entered ? 1 : 0)
        case .slide:
            content
                .offset(x: entered ? 0 : 40)
                .rotationEffect(.degrees(entered ? 0 : 8))
                .opacity(entered ? 1 : 0)
        case .dramatic:
            content
                .scaleEffect(entered ? 1.0 : 0.6)
                .opacity(entered ? 1 : 0)
        case .wiggle:
            content
                .offset(x: entered ? 0 : -20)
                .rotationEffect(.degrees(entered ? 0 : -10))
                .opacity(entered ? 1 : 0)
        }
    }
}

// MARK: - Overlay View (AI Wow styled)

struct OverlayView: View {
    enum Layout {
        case center
        case top
    }

    @ObservedObject var controller: OverlayWindowController
    let layout: Layout
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: layout == .top ? .top : .center)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(controller.borderColor, lineWidth: 2)
        )
        .shadow(color: Palette.suiInk.opacity(0.08), radius: 30, y: 12)
        .scaleEffect(appeared ? 1.0 : 0.92)
        .opacity(appeared ? 1.0 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                appeared = true
            }
        }
        .onDisappear {
            appeared = false
        }
    }

    @ViewBuilder
    private var content: some View {
        if layout == .top {
            compactContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            fullContent
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
    }

    // Two-column compact layout: doge on left, text+buttons on right
    private var compactContent: some View {
        HStack(spacing: 14) {
            if let img = controller.dogeImage {
                DogeEntranceView(
                    image: img,
                    animation: controller.dogeImageEnum.entranceAnimation,
                    size: 72
                )
                .shadow(color: Palette.suiInk.opacity(0.08), radius: 4, y: 2)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(controller.message)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(Palette.suiInk)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if !controller.subtitle.isEmpty {
                    Text(controller.subtitle)
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundColor(Palette.suiGray)
                }

                HStack(spacing: 10) {
                    if controller.showCountdown {
                        Text(controller.countdownText)
                            .font(.system(size: 24, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(Palette.suiOrange)
                    }

                    compactActionButtons
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.suiPaper)
    }

    private var activeSnoozeCode: String? {
        let isReady = (controller.showSnooze && controller.isSnoozeEnabled)
            || (controller.showFiveMore && controller.isFiveMoreEnabled)
        return isReady ? controller.snoozeCode : nil
    }

    // Full centered layout for break alerts and nag
    private var fullContent: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 24)

            if let img = controller.dogeImage {
                DogeEntranceView(
                    image: img,
                    animation: controller.dogeImageEnum.entranceAnimation,
                    size: activeSnoozeCode == nil ? 180 : 120
                )
            }

            Spacer().frame(height: 14)

            Text(controller.message)
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .foregroundColor(Palette.suiInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)

            Spacer().frame(height: 5)

            if !controller.subtitle.isEmpty {
                Text(controller.subtitle)
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(Palette.suiGray)
            }

            if controller.showCountdown {
                Spacer().frame(height: 12)
                Text(controller.countdownText)
                    .font(.system(size: 36, weight: .light, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Palette.suiOrange)
            }

            Spacer()

            actionButtons

            Spacer().frame(height: 22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .background(
            RadialGradient(
                colors: [controller.backgroundTint, Palette.suiPaperDark],
                center: .center,
                startRadius: 20,
                endRadius: 300
            )
        )
    }

    // Full-size buttons for center layout
    private var actionButtons: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                if controller.showTakeBreak {
                    PillButton(
                        title: "Take a break",
                        color: Palette.suiPink,
                        action: { controller.onTakeBreak?() }
                    )
                }

                if controller.showLockNow {
                    PillButton(
                        title: "Lock screen  ↩",
                        accessibilityTitle: "Lock screen",
                        color: Palette.suiCyan,
                        action: { controller.onLockNow?() }
                    )
                }
            }

            if controller.showSnooze {
                extraTimeControl(
                    label: controller.snoozeLabel,
                    isEnabled: controller.isSnoozeEnabled,
                    action: { controller.onSnooze?() }
                )
            }

            if controller.showFiveMore {
                extraTimeControl(
                    label: controller.fiveMoreLabel,
                    isEnabled: controller.isFiveMoreEnabled,
                    action: { controller.onFiveMore?() }
                )
            }
        }
    }

    @ViewBuilder
    private func extraTimeControl(label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        if let code = activeSnoozeCode {
            ReverseCodeView(label: label, code: code, onSuccess: action)
                .id(code)
        } else {
            Button(action: action) {
                Text(label)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Palette.suiGray)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.4)
        }
    }

    // Compact buttons for top layout
    private var compactActionButtons: some View {
        HStack(spacing: 8) {
            if controller.showLockNow {
                PillButton(
                    title: "Lock screen",
                    color: Palette.suiCyan,
                    size: .compact,
                    action: { controller.onLockNow?() }
                )
            }

            if controller.showFiveMore {
                Button(action: { controller.onFiveMore?() }) {
                    Text(controller.fiveMoreLabel)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(Palette.suiGray)
                }
                .buttonStyle(.plain)
                .disabled(!controller.isFiveMoreEnabled)
                .opacity(controller.isFiveMoreEnabled ? 1 : 0.4)
            }
        }
    }
}

// MARK: - Pill Button

struct PillButton: View {
    enum Size {
        case regular
        case compact
    }

    let title: String
    var accessibilityTitle: String?
    let color: Color
    var size: Size = .regular
    let action: () -> Void

    @State private var isHovered = false
    @State private var glowPulse = false

    private var fontSize: CGFloat { size == .compact ? 12 : 14 }
    private var hPad: CGFloat { size == .compact ? 16 : 24 }
    private var vPad: CGFloat { size == .compact ? 7 : 10 }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                .padding(.horizontal, hPad)
                .padding(.vertical, vPad)
                .background(
                    Capsule().fill(color)
                )
                .foregroundColor(.white)
                .shadow(color: color.opacity(glowPulse ? 0.50 : 0.25), radius: glowPulse ? 16 : 8, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityTitle ?? title)
        .scaleEffect(isHovered ? 1.04 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) {
                glowPulse = true
            }
        }
    }
}

// MARK: - Typing Challenge

struct ChallengeRequest: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
    let action: () -> Void
}

/// Deliberate-friction gate: type a run of random words exactly before a
/// weakening action goes through. Paste and drag-drop are rejected.
struct TypingChallengeView: View {
    let title: String
    let detail: String
    let onSuccess: () -> Void
    let onCancel: () -> Void

    @State private var target = ChallengeWords.prompt()
    @State private var input = ""
    @State private var lastAccepted = ""

    private var isMismatch: Bool {
        !input.isEmpty && !target.hasPrefix(input) && input.trimmingCharacters(in: .whitespaces) != target
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundColor(Palette.suiInk)

            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(Palette.suiGray)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("Type these words exactly to continue:")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundColor(Palette.suiInk)

            Text(target)
                .font(.system(size: 14, weight: .medium, design: .monospaced))
                .foregroundColor(Palette.suiInk)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.suiPaperDark)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            TextField("", text: $input)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 14, design: .monospaced))
                .autocorrectionDisabled(true)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(isMismatch ? Palette.suiPink : Color.clear, lineWidth: 2)
                )
                .onChange(of: input) { newValue in
                    // Reject paste/drag: real typing grows by a couple of characters at most.
                    if newValue.count > lastAccepted.count + 2 {
                        input = lastAccepted
                        return
                    }
                    lastAccepted = newValue
                    if newValue.trimmingCharacters(in: .whitespaces) == target {
                        onSuccess()
                    }
                }

            HStack {
                if isMismatch {
                    Text("Typo — check the words above.")
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundColor(Palette.suiPink)
                }
                Spacer()
                Button("Cancel") { onCancel() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 460)
        .background(Palette.suiPaper)
    }
}

/// Gate on repeated snoozes: type a random code backwards.
struct ReverseCodeView: View {
    let label: String
    let code: String
    let onSuccess: () -> Void

    @State private var input = ""
    @State private var lastAccepted = ""
    @FocusState private var isFocused: Bool

    private var isMismatch: Bool {
        !String(code.reversed()).hasPrefix(input.lowercased())
    }

    var body: some View {
        VStack(spacing: 6) {
            Text("\(label): type this backwards")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(Palette.suiInk)

            Text(code)
                .font(.system(size: 18, weight: .semibold, design: .monospaced))
                .foregroundColor(Palette.suiInk)

            TextField("", text: $input)
                .textFieldStyle(.plain)
                .font(.system(size: 16, design: .monospaced))
                .foregroundColor(Palette.suiInk)
                .multilineTextAlignment(.center)
                .autocorrectionDisabled(true)
                .focused($isFocused)
                .accessibilityLabel("Code typed backwards")
                .padding(.vertical, 6)
                .frame(width: 260)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(isMismatch ? Palette.suiPink : Palette.suiGray.opacity(0.5),
                                lineWidth: isMismatch ? 2 : 1)
                )
                .onChange(of: input) { newValue in
                    guard newValue != lastAccepted else { return }
                    guard SnoozeFriction.acceptsEdit(from: lastAccepted, to: newValue) else {
                        input = lastAccepted
                        return
                    }
                    lastAccepted = newValue
                    if SnoozeFriction.isSolved(newValue, code: code) {
                        onSuccess()
                    }
                }
        }
        .padding(.top, 4)
        .onAppear { DispatchQueue.main.async { isFocused = true } }
    }
}

// MARK: - Settings Window

class SettingsWindowController {
    private var window: NSWindow?
    private let settings: AppSettings
    private let runtime: RuntimeState
    private let onPause: (TimeInterval) -> Void
    private let onResume: () -> Void

    init(settings: AppSettings, runtime: RuntimeState,
         onPause: @escaping (TimeInterval) -> Void, onResume: @escaping () -> Void) {
        self.settings = settings
        self.runtime = runtime
        self.onPause = onPause
        self.onResume = onResume
    }

    func show() {
        let size = NSSize(width: 500, height: 680)
        let view = SettingsView(
            settings: settings,
            runtime: runtime,
            onPause: onPause,
            onResume: onResume
        )
            .frame(width: size.width, height: size.height)
        let hostingView = NSHostingView(rootView: view)

        if window == nil {
            let win = NSWindow(
                contentRect: NSRect(origin: .zero, size: size),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            win.title = "So Break Settings"
            win.isReleasedWhenClosed = false
            win.center()
            window = win
        }

        // Rebuild the content on every show so an abandoned draft is discarded.
        window?.contentView = hostingView
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var runtime: RuntimeState
    let onPause: (TimeInterval) -> Void
    let onResume: () -> Void

    @State private var draft: SettingsSnapshot
    @State private var challenge: ChallengeRequest?
    @State private var pauseMinutes: Double = 180

    init(settings: AppSettings, runtime: RuntimeState,
         onPause: @escaping (TimeInterval) -> Void, onResume: @escaping () -> Void) {
        self.settings = settings
        self.runtime = runtime
        self.onPause = onPause
        self.onResume = onResume
        _draft = State(initialValue: SettingsSnapshot(from: settings))
    }

    private var hasChanges: Bool {
        draft != SettingsSnapshot(from: settings)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    pauseCard

                    SettingsSection(title: "Session") {
                        MinutesStepper(
                            title: "Break reminder after",
                            value: $draft.workDurationMinutes,
                            range: AppSettings.workDurationRange,
                            step: 5
                        )
                        MinutesStepper(
                            title: "Menu bar warning",
                            value: $draft.amberLeadMinutes,
                            range: 0...30,
                            step: 1,
                            suffix: "before reminder"
                        )
                        Toggle("Play reminder sounds", isOn: $draft.soundEnabled)
                    }

                    SettingsSection(title: "Snooze") {
                        MinutesStepper(title: "First snooze", value: $draft.firstSnoozeMinutes, range: 1...60, step: 1)
                        MinutesStepper(title: "Second snooze", value: $draft.secondSnoozeMinutes, range: 1...60, step: 1)
                        MinutesStepper(title: "Third snooze", value: $draft.thirdSnoozeMinutes, range: 1...60, step: 1)
                        MinutesStepper(title: "Later snoozes", value: $draft.laterSnoozeMinutes, range: 1...30, step: 1)
                        SecondsStepper(title: "First snooze unlock delay", value: $draft.firstSnoozeConfirmationSeconds, range: 0...30, step: 1)
                        SecondsStepper(title: "Second snooze unlock delay", value: $draft.repeatedSnoozeConfirmationSeconds, range: 0...30, step: 1)
                    }

                    SettingsSection(title: "Break") {
                        MinutesStepper(title: "Wrap-up countdown", value: $draft.wrapUpMinutes, range: 1...15, step: 1)
                        MinutesStepper(title: "Extra time button", value: $draft.finalExtensionMinutes, range: 1...10, step: 1)
                        MinutesStepper(
                            title: "Reset after screen locked for",
                            value: $draft.lockResetMinutes,
                            range: AppSettings.lockResetRange,
                            step: 1
                        )
                    }

                    SettingsSection(title: "Media and timers") {
                        Toggle("Defer reminders during video or calls", isOn: $draft.mediaDeferralEnabled)
                        MinutesStepper(
                            title: "Wait after media stops",
                            value: $draft.mediaHoldoffMinutes,
                            range: 0...15,
                            step: 1
                        )
                        .disabled(!draft.mediaDeferralEnabled)
                        .opacity(draft.mediaDeferralEnabled ? 1 : 0.45)
                        MinutesStepper(title: "Short focus timer", value: $draft.shortPomodoroMinutes, range: 5...90, step: 5)
                        MinutesStepper(title: "Long focus timer", value: $draft.longPomodoroMinutes, range: 5...120, step: 5)
                    }
                }
                .padding(24)
            }

            footer
        }
        .background(Palette.suiPaper)
        .foregroundColor(Palette.suiInk)
        .sheet(item: $challenge) { request in
            TypingChallengeView(
                title: request.title,
                detail: request.detail,
                onSuccess: {
                    request.action()
                    challenge = nil
                },
                onCancel: { challenge = nil }
            )
        }
    }

    /// The emergency override lives at the top, visually set apart from the
    /// settings: it is an action, not a preference, and needs to be findable
    /// in a hurry.
    private var pauseCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("⏸")
                    .font(.system(size: 14))
                Text("Emergency pause")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(Palette.suiInk)
            }
            pauseControls
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.suiCyan.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Palette.suiCyan, lineWidth: 1.5)
        )
    }

    @ViewBuilder
    private var pauseControls: some View {
        if let until = runtime.pausedUntil {
            HStack {
                Text("Paused until \(SoBreakController.pauseTimeFormatter.string(from: until))")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                Spacer()
                Button("Resume") { onResume() }
                    .buttonStyle(.bordered)
            }
        } else {
            HStack(spacing: 12) {
                Text("Duration")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                Spacer()
                Picker("", selection: $pauseMinutes) {
                    Text("30 min").tag(30.0)
                    Text("1 h").tag(60.0)
                    Text("2 h").tag(120.0)
                    Text("3 h").tag(180.0)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 230)
            }
            HStack {
                Text("Pausing needs the typing challenge. Resuming is always free.")
                    .font(.system(size: 11, weight: .regular, design: .rounded))
                    .foregroundColor(Palette.suiGray)
                Spacer()
                Button("Pause…") {
                    challenge = ChallengeRequest(
                        title: "Pause So Break",
                        detail: "All reminders stop for \(Self.formatPause(pauseMinutes)), then restart automatically.",
                        action: { onPause(pauseMinutes * 60) }
                    )
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private static func formatPause(_ minutes: Double) -> String {
        minutes < 60 ? "\(Int(minutes)) minutes" : (minutes == 60 ? "1 hour" : "\(Int(minutes / 60)) hours")
    }

    private func save() {
        let current = SettingsSnapshot(from: settings)
        let weakening = SettingsGate.weakeningChanges(from: current, to: draft)
        if weakening.isEmpty {
            draft.apply(to: settings)
            return
        }
        challenge = ChallengeRequest(
            title: "Confirm weaker protection",
            detail: weakening.map { "• \($0)" }.joined(separator: "\n"),
            action: { draft.apply(to: settings) }
        )
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Settings")
                    .font(.system(size: 24, weight: .semibold, design: .rounded))
                Text("Changes apply when you save.")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(Palette.suiGray)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 14)
        .background(Palette.suiPaperDark)
    }

    private var footer: some View {
        HStack {
            Button("Reset defaults") {
                draft = .defaults
            }
            .buttonStyle(.bordered)

            Spacer()

            if hasChanges {
                Text("Unsaved changes")
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(Palette.suiGray)
            }

            Button("Save") { save() }
                .buttonStyle(.borderedProminent)
                .disabled(!hasChanges)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(Palette.suiPaperDark)
    }
}

struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(Palette.suiInk)

            VStack(spacing: 10) {
                content
            }
            .padding(14)
            .background(Palette.suiPaperDark.opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Palette.suiInk.opacity(0.08), lineWidth: 1)
            )
        }
    }
}

struct MinutesStepper: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var suffix: String = ""

    var body: some View {
        SettingStepper(
            title: title,
            value: $value,
            range: range,
            step: step,
            display: "\(Int(value.rounded())) min\(suffix.isEmpty ? "" : " \(suffix)")"
        )
    }
}

struct SecondsStepper: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        SettingStepper(
            title: title,
            value: $value,
            range: range,
            step: step,
            display: "\(Int(value.rounded())) sec"
        )
    }
}

struct SettingStepper: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let display: String

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13, weight: .regular, design: .rounded))
            Spacer()
            Text(display)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundColor(Palette.suiGray)
                .frame(width: 120, alignment: .trailing)
            Stepper("", value: $value, in: range, step: step)
                .labelsHidden()
                .accessibilityLabel(title)
                .accessibilityValue(display)
                .frame(width: 56)
        }
    }
}

// MARK: - App Controller

private struct DueAlertSnapshot {
    let id: UUID
    let snoozeCount: Int
    let message: String
    let subtitle: String
    let doge: DogeImage
    let borderColor: Color
    let backgroundTint: Color
    let pendingSnoozeDuration: TimeInterval
    let snoozeReadyLabel: String
    let snoozeUnlockAt: Date
}

class SoBreakController: NSObject {
    private var statusItem: NSStatusItem!
    private var overlayController = OverlayWindowController()
    private let settings = AppSettings.shared
    private lazy var settingsWindowController = SettingsWindowController(
        settings: settings,
        runtime: runtimeState,
        onPause: { [weak self] duration in self?.pause(for: duration) },
        onResume: { [weak self] in self?.resumeFromPause() }
    )
    private var settingsCancellable: AnyCancellable?
    private var dimWindows: [NSWindow] = []

    private var phase: AppPhase = .idle {
        didSet { if phase != .graceCountdown { nagHeldForCall = false } }
    }
    /// The wrap-up countdown ran out during a call; the nag waits for the call to end.
    private var nagHeldForCall = false
    private var dueAlertSnapshot: DueAlertSnapshot?
    private var workStartTime: Date?
    private var snoozeCount: Int = 0
    private var snoozeUntil: Date?
    private var mediaHoldoffEndedAt: Date?
    private var alertPendingSince: Date?
    private var graceStartTime: Date?
    private var graceDuration: TimeInterval = Config.gracePeriod
    private var customWorkDuration: TimeInterval?
    private var pomodoroStartTime: Date?
    private var activeWorkDuration: TimeInterval?
    private var activeAmberLeadTime: TimeInterval?

    /// The active work duration. A pomodoro adds a second deadline but can only
    /// bring the break forward — never push it past the base work duration.
    private var effectiveWorkDuration: TimeInterval {
        let base = activeWorkDuration ?? settings.workDuration
        guard let pStart = pomodoroStartTime, let pDur = customWorkDuration,
              let wStart = workStartTime else { return base }
        return min(base, pStart.timeIntervalSince(wStart) + pDur)
    }

    /// Amber warning starts before the effective deadline.
    private var effectiveAmberWarning: TimeInterval {
        max(0, effectiveWorkDuration - (activeAmberLeadTime ?? settings.amberLeadTime))
    }

    private var menuBarTimer: Timer?
    private var assertionCheckTimer: Timer?
    private var snoozeTimer: Timer?
    private var graceTimer: Timer?
    private var nagTimer: Timer?

    private var confirmationWindow: NSWindow?
    private var snoozeUnlockAt: Date?
    private var snoozeReadyLabel: String = "Snooze \(Int(AppSettings.shared.firstSnoozeMinutes.rounded())) min"
    private var pendingSnoozeDuration: TimeInterval?
    private var fiveMoreUnlockAt: Date?
    private static let fiveMoreReadyLabel = "1 more minute"
    private var lockedAt: Date?
    /// The screen was locked after "Take a break". Unlocking too soon goes back
    /// to the nag, not to a fresh alert with another wrap-up countdown.
    private var breakOwed = false

    let runtimeState = RuntimeState()
    private var pausedUntil: Date? {
        get { runtimeState.pausedUntil }
        set { runtimeState.pausedUntil = newValue }
    }
    static let maxPauseDuration: TimeInterval = 3 * 3600

    func start() {
        observeSettings()
        setupMenuBar()
        setupNotifications()
        setupTimers()
        setupGlobalHotkey()
        if !restorePersistedState() {
            startWorking()
        }
    }

    // MARK: - State Persistence

    private func persistState() {
        var state = PersistedState()
        state.workStartTime = workStartTime
        state.snoozeCount = snoozeCount
        state.snoozeUntil = snoozeUntil
        state.activeWorkDuration = activeWorkDuration
        state.activeAmberLeadTime = activeAmberLeadTime
        state.pomodoroStart = pomodoroStartTime
        state.pomodoroDuration = customWorkDuration
        state.alertPendingSince = alertPendingSince
        state.coarsePhase = coarsePhase(for: phase)
        state.lockedAt = lockedAt
        state.pausedUntil = pausedUntil
        state.lastAliveAt = Date()
        state.save()
    }

    private func coarsePhase(for phase: AppPhase) -> PersistedState.CoarsePhase {
        switch phase {
        case .idle: return breakOwed ? .nagging : .working
        case .working, .paused: return .working
        case .alertPending, .alertShown: return .alert
        case .graceCountdown: return .grace
        case .nagging: return .nagging
        }
    }

    /// Restores persisted enforcement state at launch. Returns false when a
    /// fresh cycle should start instead.
    private func restorePersistedState() -> Bool {
        let saved = PersistedState.load()
        let now = Date()

        // Pause survives relaunch regardless of everything else.
        if let until = saved.pausedUntil, until > now {
            pausedUntil = until
            lockedAt = saved.lockedAt  // pause expiry must keep waiting for a real unlock
            phase = .paused
            NSLog("[SoBreak] Restored pause until \(until)")
            updatePomodoroMenuItems()
            updateMenuBarDisplay()
            persistState()
            return true
        }

        let decision = PersistedState.launchDecision(
            now: now,
            lastAliveAt: saved.lastAliveAt,
            lockedAt: saved.lockedAt,
            workStartTime: saved.workStartTime,
            lockResetThreshold: settings.lockResetThreshold,
            screenIsLocked: Self.sessionScreenIsLocked
        )

        if case .waitForUnlock(let lockStart) = decision {
            workStartTime = saved.workStartTime
            snoozeCount = saved.snoozeCount
            snoozeUntil = saved.snoozeUntil
            activeWorkDuration = saved.activeWorkDuration
            activeAmberLeadTime = saved.activeAmberLeadTime
            pomodoroStartTime = saved.pomodoroStart
            customWorkDuration = saved.pomodoroDuration
            lockedAt = lockStart
            breakOwed = saved.coarsePhase == .grace || saved.coarsePhase == .nagging
            phase = .idle
            NSLog("[SoBreak] Launched while the screen is locked — waiting for unlock (locked since \(lockStart))")
            updatePomodoroMenuItems()
            updateMenuBarDisplay()
            persistState()
            return true
        }

        guard case .resume(let shift) = decision, let start = saved.workStartTime else {
            return false
        }

        workStartTime = start.addingTimeInterval(shift)
        snoozeCount = saved.snoozeCount
        snoozeUntil = saved.snoozeUntil
        activeWorkDuration = saved.activeWorkDuration
        activeAmberLeadTime = saved.activeAmberLeadTime
        pomodoroStartTime = saved.pomodoroStart
        customWorkDuration = saved.pomodoroDuration
        alertPendingSince = saved.alertPendingSince
        lockedAt = nil
        phase = .working
        NSLog("[SoBreak] Restored state after relaunch (elapsed: \(Int(now.timeIntervalSince(workStartTime!)))s, snoozes: \(snoozeCount), phase was: \(saved.coarsePhase.rawValue))")

        switch saved.coarsePhase {
        case .grace, .nagging:
            // Killing the app mid-nag must not demote back to a snoozable alert.
            showNag()
        case .working, .alert:
            // An overdue break re-fires via tick() within a second.
            break
        }

        updatePomodoroMenuItems()
        updateMenuBarDisplay()
        persistState()
        return true
    }

    /// True when the login session's screen is locked right now. Launching
    /// mid-lock happens after crashes, updates and kickstarts; distributed
    /// lock notifications never replay, so this must be probed directly.
    private static var sessionScreenIsLocked: Bool {
        guard let dictionary = CGSessionCopyCurrentDictionary() as? [String: Any] else {
            return false
        }
        return (dictionary["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }

    private func observeSettings() {
        settingsCancellable = settings.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async {
                self?.settingsDidChange()
            }
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateMenuBarDisplay()

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "So Break", action: nil, keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())

        let statusItem = NSMenuItem(title: "Status: Starting...", action: nil, keyEquivalent: "")
        statusItem.tag = 100
        menu.addItem(statusItem)

        menu.addItem(NSMenuItem.separator())

        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(NSMenuItem.separator())

        menu.addItem(NSMenuItem.separator())

        let shortPomodoroItem = NSMenuItem(title: "Start \(settings.shortPomodoroMinutesInt) min timer", action: #selector(startPomodoroShort), keyEquivalent: "")
        shortPomodoroItem.target = self
        shortPomodoroItem.tag = 200
        menu.addItem(shortPomodoroItem)

        let longPomodoroItem = NSMenuItem(title: "Start \(settings.longPomodoroMinutesInt) min timer", action: #selector(startPomodoroLong), keyEquivalent: "")
        longPomodoroItem.target = self
        longPomodoroItem.tag = 201
        menu.addItem(longPomodoroItem)

        let pickerItem = NSMenuItem(title: "Start timer…", action: #selector(showTimerPickerFromMenu), keyEquivalent: "t")
        pickerItem.keyEquivalentModifierMask = [.command, .option]
        pickerItem.target = self
        pickerItem.tag = 203
        menu.addItem(pickerItem)

        let cancelPomo = NSMenuItem(title: "Cancel timer", action: #selector(cancelPomodoro), keyEquivalent: "")
        cancelPomo.target = self
        cancelPomo.tag = 202
        cancelPomo.isHidden = true
        menu.addItem(cancelPomo)

        let resumeItem = NSMenuItem(title: "Resume reminders", action: #selector(resumeFromPause), keyEquivalent: "")
        resumeItem.target = self
        resumeItem.tag = 300
        resumeItem.isHidden = true
        menu.addItem(resumeItem)

        self.statusItem.menu = menu
    }

    private func updateMenuBarDisplay() {
        guard let button = statusItem.button else { return }

        switch phase {
        case .idle:
            button.title = "☀️"
            updateStatusMenuItem("Screen locked—timer paused")

        case .working, .alertPending:
            let elapsed = workStartTime.map { Date().timeIntervalSince($0) } ?? 0
            let minutes = Int(elapsed) / 60
            let remaining = max(0, Int(effectiveWorkDuration - elapsed))
            let remainingMin = (remaining + 59) / 60

            if elapsed >= effectiveWorkDuration {
                // Overdue - solid red circle
                button.attributedTitle = NSAttributedString(
                    string: "●",
                    attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 16, weight: .bold), .baselineOffset: -2.0]
                )
            } else if elapsed >= effectiveAmberWarning {
                // Last 5 minutes - countdown in orange
                button.attributedTitle = NSAttributedString(
                    string: "\(remainingMin)m",
                    attributes: [.foregroundColor: NSColor.systemOrange, .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)]
                )
            } else {
                // Normal - black circle
                button.attributedTitle = NSAttributedString(
                    string: "●",
                    attributes: [.foregroundColor: NSColor.labelColor, .font: NSFont.systemFont(ofSize: 16), .baselineOffset: -2.0]
                )
            }

            let status: String
            if phase == .alertPending {
                if let remaining = deferredAlertDelayRemainingSeconds() {
                    status = remaining > 0 ? "Break due (showing in \(formatShortDuration(remaining)))" : "Break due (showing soon)"
                } else {
                    status = "Break due (video/call active)"
                }
            } else {
                status = "Working"
            }
            updateStatusMenuItem("\(status) — \(minutes) min")

        case .alertShown:
            button.attributedTitle = NSAttributedString(
                string: "●",
                attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 14, weight: .bold)]
            )
            updateStatusMenuItem("Break reminder showing")

        case .graceCountdown where nagHeldForCall:
            button.attributedTitle = NSAttributedString(
                string: "●",
                attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 14, weight: .bold)]
            )
            if let remaining = deferredAlertDelayRemainingSeconds() {
                updateStatusMenuItem(remaining > 0 ? "Break overdue (showing in \(formatShortDuration(remaining)))" : "Break overdue (showing soon)")
            } else {
                updateStatusMenuItem("Break overdue (call active)")
            }

        case .graceCountdown:
            let remaining = graceRemainingSeconds()
            let m = remaining / 60
            let s = remaining % 60
            button.attributedTitle = NSAttributedString(
                string: String(format: "%d:%02d", m, s),
                attributes: [.foregroundColor: Palette.vividCyan, .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)]
            )
            updateStatusMenuItem("Wrapping up — \(remaining)s")

        case .nagging:
            button.attributedTitle = NSAttributedString(
                string: "●",
                attributes: [.foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 14, weight: .bold)]
            )
            updateStatusMenuItem("Break overdue!")

        case .paused:
            button.title = "⏸"
            if let until = pausedUntil {
                updateStatusMenuItem("Paused until \(Self.pauseTimeFormatter.string(from: until))")
            } else {
                updateStatusMenuItem("Paused")
            }
        }

        updatePomodoroMenuItems()
    }

    static let pauseTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private func updateStatusMenuItem(_ text: String) {
        if let menu = statusItem.menu, let item = menu.item(withTag: 100) {
            item.title = text
        }
    }

    @objc private func showSettings() {
        settingsWindowController.show()
    }

    #if DEBUG
    func showSettingsForDebugVerification() {
        settingsWindowController.show()
    }
    #endif

    private func settingsDidChange() {
        if settings.mediaDeferralEnabled == false, phase == .alertPending {
            showBreakAlert()
            return
        }

        if phase == .alertShown {
            let nextSnoozeSeconds = pendingSnoozeDuration ?? snoozeDuration(forSnoozeNumber: snoozeCount + 1)
            snoozeReadyLabel = "Snooze \(formatMinutes(nextSnoozeSeconds))"
            updateSnoozeButtonState()
        }

        if phase == .graceCountdown {
            overlayController.countdownText = formatCountdown(graceRemainingSeconds())
        }

        updatePomodoroMenuItems()
        updateMenuBarDisplay()
    }

    // MARK: - Notifications (Screen Lock/Unlock)

    private func setupNotifications() {
        let dnc = DistributedNotificationCenter.default()

        dnc.addObserver(
            self,
            selector: #selector(screenDidUnlock),
            name: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil
        )

        dnc.addObserver(
            self,
            selector: #selector(screenDidLock),
            name: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil
        )
    }

    @objc private func screenDidUnlock() {
        NSLog("[SoBreak] Screen unlocked")
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            guard self.phase != .paused else {
                self.lockedAt = nil
                self.persistState()
                return
            }
            // Unknown lock duration must preserve the counter, never reset it.
            let lockDuration = self.lockedAt.map { Date().timeIntervalSince($0) } ?? 0
            self.lockedAt = nil
            let snooze = PersistedState.snoozeAfterUnlock(
                lockDuration: lockDuration,
                lockResetThreshold: settings.lockResetThreshold,
                snoozeCount: self.snoozeCount,
                snoozeUntil: self.snoozeUntil
            )

            if lockDuration >= settings.lockResetThreshold {
                NSLog("[SoBreak] Locked for \(Int(lockDuration))s — resetting break counter")
                self.workStartTime = nil
                self.activeWorkDuration = nil
                self.activeAmberLeadTime = nil
                self.alertPendingSince = nil
            } else if let start = self.workStartTime {
                NSLog("[SoBreak] Locked for \(Int(lockDuration))s — preserving break counter")
                self.workStartTime = start.addingTimeInterval(lockDuration)
            }
            let returnToNag = self.breakOwed && lockDuration < settings.lockResetThreshold
            self.breakOwed = false
            self.startWorking(snoozeCount: snooze.count, snoozeUntil: snooze.until)
            if returnToNag { self.showNag() }
        }
    }

    @objc private func screenDidLock() {
        NSLog("[SoBreak] Screen locked — pausing timers")
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.dueAlertSnapshot = nil
            guard self.phase != .paused else {
                // Stay paused; just remember the lock so pause expiry can wait for unlock.
                self.lockedAt = Date()
                self.persistState()
                return
            }
            self.lockedAt = Date()
            self.cancelAllTimers()
            self.overlayController.dismiss()
            self.hideDim()
            if self.phase == .graceCountdown || self.phase == .nagging { self.breakOwed = true }
            self.phase = .idle
            // Preserve workStartTime and the snooze escalation so a quick unlock
            // (< configured threshold) resumes both; the unlock handler resets them otherwise.
            self.mediaHoldoffEndedAt = nil
            self.graceStartTime = nil
            self.customWorkDuration = nil
            self.pomodoroStartTime = nil
            self.updatePomodoroMenuItems()
            self.updateMenuBarDisplay()
            self.persistState()
        }
    }

    // MARK: - Timer Setup

    private func setupTimers() {
        menuBarTimer = Timer.scheduledTimer(withTimeInterval: Config.menuBarUpdateInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }

        assertionCheckTimer = Timer.scheduledTimer(withTimeInterval: Config.assertionCheckInterval, repeats: true) { [weak self] _ in
            self?.checkAssertions()
        }
    }

    private func cancelAllTimers() {
        snoozeTimer?.invalidate()
        snoozeTimer = nil
        graceTimer?.invalidate()
        graceTimer = nil
        nagTimer?.invalidate()
        nagTimer = nil
    }

    private func deferredAlertDelayRemainingSeconds(now: Date = Date()) -> Int? {
        guard let mediaHoldoffEndedAt else { return nil }
        let readyAt = mediaHoldoffEndedAt.addingTimeInterval(settings.mediaHoldoffReleaseDelay)
        return max(0, Int(ceil(readyAt.timeIntervalSince(now))))
    }

    private func formatShortDuration(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let seconds = seconds % 60
        if minutes > 0 {
            return seconds > 0 ? "\(minutes)m \(seconds)s" : "\(minutes)m"
        }
        return "\(seconds)s"
    }

    private func snoozeConfirmationDelay() -> TimeInterval {
        SnoozeFriction.unlockDelay(
            snoozeCount: snoozeCount,
            first: settings.firstSnoozeConfirmationDelay,
            second: settings.repeatedSnoozeConfirmationDelay
        )
    }

    private func snoozeDuration(forSnoozeNumber number: Int) -> TimeInterval {
        switch number {
        case 1: return settings.snoozeDuration
        case 2: return settings.shortSnoozeDuration
        case 3: return settings.thirdSnoozeDuration
        default: return settings.persistentSnoozeDuration
        }
    }

    private func updateSnoozeButtonState(now: Date = Date()) {
        guard phase == .alertShown, overlayController.showSnooze else {
            overlayController.isSnoozeEnabled = true
            overlayController.snoozeLabel = snoozeReadyLabel
            return
        }

        guard let snoozeUnlockAt else {
            overlayController.isSnoozeEnabled = true
            overlayController.snoozeLabel = snoozeReadyLabel
            return
        }

        let remaining = max(0, Int(ceil(snoozeUnlockAt.timeIntervalSince(now))))
        let isReady = remaining == 0
        overlayController.isSnoozeEnabled = isReady
        overlayController.snoozeLabel = isReady ? snoozeReadyLabel : "\(snoozeReadyLabel) (\(remaining)s)"
    }

    private func updateFiveMoreButtonState(now: Date = Date()) {
        guard phase == .nagging, overlayController.showFiveMore else {
            overlayController.isFiveMoreEnabled = true
            overlayController.fiveMoreLabel = Self.fiveMoreReadyLabel
            return
        }

        guard let fiveMoreUnlockAt else {
            overlayController.isFiveMoreEnabled = true
            overlayController.fiveMoreLabel = Self.fiveMoreReadyLabel
            return
        }

        let remaining = max(0, Int(ceil(fiveMoreUnlockAt.timeIntervalSince(now))))
        let isReady = remaining == 0
        overlayController.isFiveMoreEnabled = isReady
        overlayController.fiveMoreLabel = isReady ? Self.fiveMoreReadyLabel : "\(Self.fiveMoreReadyLabel) (\(remaining)s)"
    }

    // MARK: - Core Logic

    private func startWorking(snoozeCount carriedSnoozeCount: Int = 0, snoozeUntil carriedSnoozeUntil: Date? = nil) {
        cancelAllTimers()
        hideDim()
        overlayController.dismiss()
        dueAlertSnapshot = nil
        phase = .working
        workStartTime = workStartTime ?? Date()
        snoozeCount = carriedSnoozeCount
        snoozeUntil = carriedSnoozeUntil
        mediaHoldoffEndedAt = nil
        // alertPendingSince deliberately survives: a short lock/unlock or relaunch
        // must not restart the media-deferral cap window.
        graceStartTime = nil
        customWorkDuration = nil
        pomodoroStartTime = nil
        snoozeUnlockAt = nil
        pendingSnoozeDuration = nil
        fiveMoreUnlockAt = nil
        if activeWorkDuration == nil {
            activeWorkDuration = settings.workDuration
            activeAmberLeadTime = settings.amberLeadTime
        }
        overlayController.isSnoozeEnabled = true
        overlayController.isFiveMoreEnabled = true
        overlayController.fiveMoreLabel = Self.fiveMoreReadyLabel
        overlayController.showSnooze = true
        overlayController.snoozeLabel = snoozeReadyLabel
        NSLog("[SoBreak] Started working, timer from \(workStartTime!)")
        updatePomodoroMenuItems()
        updateMenuBarDisplay()
        persistState()
    }

    private func tick() {
        PersistedState.writeHeartbeat()

        if phase == .paused {
            if let until = pausedUntil, Date() >= until {
                resumeFromPause()
            } else {
                updateMenuBarDisplay()
            }
            return
        }

        updateMenuBarDisplay()

        if phase == .alertShown {
            updateSnoozeButtonState()
        }

        if phase == .nagging {
            updateFiveMoreButtonState()
        }

        if phase == .graceCountdown {
            let remaining = graceRemainingSeconds()
            overlayController.countdownText = formatCountdown(remaining)
            if remaining <= 0, !nagHeldForCall {
                showNag()
            }
        }

        if phase == .working, let start = workStartTime {
            // Don't trigger during snooze period
            if let snoozeDeadline = snoozeUntil, Date() < snoozeDeadline {
                return
            }

            let elapsed = Date().timeIntervalSince(start)
            if elapsed >= effectiveWorkDuration {
                if settings.mediaDeferralEnabled && MediaDetector.isMediaActive() {
                    if phase != .alertPending {
                        NSLog("[SoBreak] Alert deferred — media/call active")
                    }
                    phase = .alertPending
                    mediaHoldoffEndedAt = nil
                    if alertPendingSince == nil { alertPendingSince = Date() }
                    persistState()
                } else {
                    showBreakAlert()
                }
            }
        }
    }

    private func checkAssertions() {
        if phase == .nagging || nagHeldForCall {
            checkCallDuringNag()
            return
        }
        guard phase == .alertPending else { return }

        guard settings.mediaDeferralEnabled else {
            showBreakAlert()
            return
        }

        let activity = MediaDetector.currentActivity()

        // Media can defer a due break for only so long — then it fires anyway.
        // Calls are never interrupted.
        if activity != .call, let since = alertPendingSince, Date().timeIntervalSince(since) >= Config.maxMediaDeferral {
            NSLog("[SoBreak] Media deferral cap reached — showing alert anyway")
            showBreakAlert()
            return
        }

        if activity != .none {
            if mediaHoldoffEndedAt != nil {
                NSLog("[SoBreak] Media active again — restarting post-media delay")
            }
            mediaHoldoffEndedAt = nil
            return
        }

        let now = Date()
        if let remaining = deferredAlertDelayRemainingSeconds(now: now) {
            if remaining <= 0 {
                NSLog("[SoBreak] Post-media delay finished — showing deferred alert")
                showBreakAlert()
            }
        } else {
            mediaHoldoffEndedAt = now
            NSLog("[SoBreak] Media no longer active — waiting \(Int(settings.mediaHoldoffReleaseDelay))s before showing deferred alert")
        }
    }

    /// Calls are never interrupted: a nag that comes due, or is showing, when a call is
    /// active waits for the call to end, then for the post-media delay.
    private func checkCallDuringNag() {
        let onCall = settings.mediaDeferralEnabled && MediaDetector.currentActivity() == .call

        if phase == .nagging {
            if onCall { holdNagForCall() }
            return
        }

        if onCall {
            if mediaHoldoffEndedAt != nil {
                NSLog("[SoBreak] Call active again — restarting post-call delay")
            }
            mediaHoldoffEndedAt = nil
            return
        }

        if let remaining = deferredAlertDelayRemainingSeconds() {
            if remaining <= 0 {
                NSLog("[SoBreak] Post-call delay finished — showing held nag")
                showNag()
            }
        } else {
            mediaHoldoffEndedAt = Date()
            NSLog("[SoBreak] Call ended — waiting \(Int(settings.mediaHoldoffReleaseDelay))s before showing held nag")
        }
    }

    private func holdNagForCall() {
        NSLog("[SoBreak] Call active — holding nag until it ends")
        phase = .graceCountdown
        nagHeldForCall = true
        mediaHoldoffEndedAt = nil
        overlayController.dismiss()
        hideDim()
        updateMenuBarDisplay()
        persistState()
    }

    // MARK: - Break Alert

    private func showBreakAlert() {
        NSLog("[SoBreak] Showing break alert (snoozeCount: \(snoozeCount))")
        phase = .alertShown
        mediaHoldoffEndedAt = nil
        alertPendingSince = nil
        snoozeUntil = nil
        // Any running pomodoro is spent once the break fires.
        customWorkDuration = nil
        pomodoroStartTime = nil
        updatePomodoroMenuItems()

        let elapsed = workStartTime.map { Int(Date().timeIntervalSince($0)) / 60 } ?? 0

        let message: String
        if snoozeCount == 0 {
            message = Messages.firstAlertPool(elapsedMinutes: elapsed).randomElement()!
        } else if snoozeCount <= Messages.snoozeEscalation.count {
            message = Messages.snoozeEscalation[snoozeCount - 1]
        } else {
            message = Messages.snoozeEscalationFallback(snoozeCount: snoozeCount)
        }

        let doge = DogeImage.forAlert(snoozeCount: snoozeCount)
        let borderColor: Color
        let backgroundTint: Color
        if snoozeCount == 0 {
            borderColor = Palette.suiYellow
            backgroundTint = Color(red: 1.0, green: 0.976, blue: 0.890)
        } else if snoozeCount <= 2 {
            borderColor = Palette.suiOrange
            backgroundTint = Color(red: 1.0, green: 0.965, blue: 0.863)
        } else {
            borderColor = Palette.suiPink
            backgroundTint = Color(red: 1.0, green: 0.950, blue: 0.878)
        }

        let nextSnoozeSeconds = snoozeDuration(forSnoozeNumber: snoozeCount + 1)
        let snapshot = DueAlertSnapshot(
            id: UUID(),
            snoozeCount: snoozeCount,
            message: message,
            subtitle: snoozeCount > 0
                ? "Snoozed \(snoozeCount) time\(snoozeCount == 1 ? "" : "s") · \(elapsed) min active"
                : "\(elapsed) min of continuous work",
            doge: doge,
            borderColor: borderColor,
            backgroundTint: backgroundTint,
            pendingSnoozeDuration: nextSnoozeSeconds,
            snoozeReadyLabel: "Snooze \(formatMinutes(nextSnoozeSeconds))",
            snoozeUnlockAt: Date().addingTimeInterval(snoozeConfirmationDelay())
        )
        dueAlertSnapshot = snapshot
        presentDueAlert(snapshot, playSound: settings.soundEnabled)
    }

    private func presentDueAlert(_ snapshot: DueAlertSnapshot, playSound: Bool) {
        phase = .alertShown
        snoozeCount = snapshot.snoozeCount
        overlayController.dogeImageEnum = snapshot.doge
        overlayController.dogeImage = snapshot.doge.nsImage
        overlayController.borderColor = snapshot.borderColor
        overlayController.backgroundTint = snapshot.backgroundTint
        overlayController.message = snapshot.message
        overlayController.subtitle = snapshot.subtitle
        pendingSnoozeDuration = snapshot.pendingSnoozeDuration
        snoozeReadyLabel = snapshot.snoozeReadyLabel
        snoozeUnlockAt = snapshot.snoozeUnlockAt
        overlayController.snoozeLabel = snoozeReadyLabel
        overlayController.snoozeCode = SnoozeFriction.code(snoozeCount: snoozeCount)
        overlayController.showSnooze = true
        overlayController.showTakeBreak = true
        overlayController.showLockNow = false
        overlayController.showFiveMore = false
        overlayController.showCountdown = false

        updateSnoozeButtonState()

        overlayController.onSnooze = { [weak self] in self?.snooze() }
        overlayController.onTakeBreak = { [weak self] in self?.takeBreak() }
        overlayController.onLockNow = { [weak self] in self?.lockScreen() }

        overlayController.isCompact = false
        showDim(opacity: 0.4, blocking: true)
        overlayController.show(playSound: playSound, position: .center)
        updateMenuBarDisplay()
        persistState()
    }

    // MARK: - Snooze

    private func snooze() {
        updateSnoozeButtonState()
        guard overlayController.isSnoozeEnabled else {
            NSLog("[SoBreak] Snooze click ignored — confirmation countdown still active")
            return
        }

        dueAlertSnapshot = nil
        snoozeUnlockAt = nil
        snoozeCount += 1
        let duration = pendingSnoozeDuration ?? snoozeDuration(forSnoozeNumber: snoozeCount)
        pendingSnoozeDuration = nil
        phase = .working
        snoozeUntil = Date().addingTimeInterval(duration)
        mediaHoldoffEndedAt = nil
        hideDim()
        overlayController.dismiss()
        NSLog("[SoBreak] Snoozed (count: \(snoozeCount), duration: \(Int(duration/60)) min), next alert after \(snoozeUntil!)")

        snoozeTimer?.invalidate()
        snoozeTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            guard let self = self, self.phase == .working else { return }
            self.snoozeUntil = nil
            NSLog("[SoBreak] Snooze timer fired, checking media...")
            if self.settings.mediaDeferralEnabled && MediaDetector.isMediaActive() {
                NSLog("[SoBreak] Media active after snooze — deferring alert")
                self.phase = .alertPending
                self.mediaHoldoffEndedAt = nil
                if self.alertPendingSince == nil { self.alertPendingSince = Date() }
                self.persistState()
            } else {
                NSLog("[SoBreak] No media active — showing break alert")
                self.showBreakAlert()
            }
        }

        updateMenuBarDisplay()
        persistState()
    }

    // MARK: - Take a Break (Grace Period)

    private func takeBreak() {
        NSLog("[SoBreak] User chose 'Take a break' — starting grace countdown")
        dueAlertSnapshot = nil
        phase = .graceCountdown
        graceStartTime = Date()
        graceDuration = settings.gracePeriod
        snoozeUnlockAt = nil
        mediaHoldoffEndedAt = nil

        let dogeEnum = DogeImage.forGrace
        overlayController.dogeImageEnum = dogeEnum
        overlayController.dogeImage = dogeEnum.nsImage
        overlayController.borderColor = Palette.suiCyan
        overlayController.backgroundTint = Palette.suiPaper
        overlayController.message = Messages.graceCountdown
        overlayController.subtitle = "lock your screen when you're ready"
        overlayController.showSnooze = false
        overlayController.showTakeBreak = false
        overlayController.showLockNow = true
        overlayController.showFiveMore = false
        overlayController.showCountdown = true
        overlayController.countdownText = formatCountdown(Int(settings.gracePeriod))

        overlayController.onLockNow = { [weak self] in self?.lockScreen() }

        overlayController.isCompact = true
        showDim(opacity: 0.1)
        overlayController.show(playSound: false, position: .top)
        updateMenuBarDisplay()
        persistState()
    }

    // MARK: - Nag

    private func showNag() {
        showNag(playSound: settings.soundEnabled)
    }

    private func showNag(playSound: Bool) {
        if settings.mediaDeferralEnabled && MediaDetector.currentActivity() == .call {
            holdNagForCall()
            return
        }
        NSLog("[SoBreak] Grace period expired — showing nag")
        phase = .nagging
        mediaHoldoffEndedAt = nil

        let dogeEnum = DogeImage.forNag
        overlayController.dogeImageEnum = dogeEnum
        overlayController.dogeImage = dogeEnum.nsImage
        overlayController.borderColor = Palette.suiPink
        overlayController.backgroundTint = Color(red: 1.0, green: 0.941, blue: 0.902) // warmest for nag
        overlayController.message = Messages.nagMessage.randomElement()!
        overlayController.subtitle = Messages.nagSubtle
        overlayController.showSnooze = false
        overlayController.showTakeBreak = false
        overlayController.showLockNow = true
        overlayController.showFiveMore = true
        overlayController.showCountdown = false

        fiveMoreUnlockAt = Date().addingTimeInterval(snoozeConfirmationDelay())
        overlayController.snoozeCode = SnoozeFriction.code(snoozeCount: snoozeCount)
        overlayController.fiveMoreLabel = Self.fiveMoreReadyLabel
        updateFiveMoreButtonState()

        overlayController.onLockNow = { [weak self] in self?.lockScreen() }
        overlayController.onFiveMore = { [weak self] in self?.fiveMoreMinutes() }

        overlayController.isCompact = false
        showDim(opacity: 0.4, blocking: true)
        overlayController.show(playSound: playSound, position: .center)
        updateMenuBarDisplay()
        persistState()
    }

    private func fiveMoreMinutes() {
        updateFiveMoreButtonState()
        guard overlayController.isFiveMoreEnabled else {
            NSLog("[SoBreak] '1 more minute' click ignored — cooldown still active")
            return
        }

        fiveMoreUnlockAt = nil
        // An extra minute is a snooze: same count, same escalation.
        snoozeCount += 1
        NSLog("[SoBreak] Extra time (snooze count: \(snoozeCount), duration: \(Int(settings.finalExtension))s)")
        phase = .graceCountdown
        graceStartTime = Date()
        graceDuration = settings.finalExtension

        let dogeEnum = DogeImage.forGrace
        overlayController.dogeImageEnum = dogeEnum
        overlayController.dogeImage = dogeEnum.nsImage
        overlayController.borderColor = Palette.suiCyan
        overlayController.backgroundTint = Palette.suiPaper
        overlayController.message = Messages.fiveMoreMinutesMessage
        overlayController.subtitle = Messages.fiveMoreMinutesSubtitle
        overlayController.showSnooze = false
        overlayController.showTakeBreak = false
        overlayController.showLockNow = true
        overlayController.showFiveMore = false
        overlayController.showCountdown = true
        overlayController.countdownText = formatCountdown(Int(settings.finalExtension))

        overlayController.onLockNow = { [weak self] in self?.lockScreen() }

        overlayController.isCompact = true
        showDim(opacity: 0.1)
        overlayController.show(playSound: false, position: .top)
        updateMenuBarDisplay()
        persistState()
    }

    // MARK: - Pause

    /// Fully pauses enforcement, only reachable through the typing challenge.
    /// Capped at 3 hours; survives relaunch; resumable at any time.
    func pause(for duration: TimeInterval) {
        let capped = min(max(duration, 60), Self.maxPauseDuration)
        NSLog("[SoBreak] Paused for \(Int(capped / 60)) min")
        dueAlertSnapshot = nil
        cancelAllTimers()
        hideDim()
        overlayController.dismiss()
        phase = .paused
        pausedUntil = Date().addingTimeInterval(capped)
        workStartTime = nil
        snoozeCount = 0
        snoozeUntil = nil
        mediaHoldoffEndedAt = nil
        alertPendingSince = nil
        graceStartTime = nil
        customWorkDuration = nil
        pomodoroStartTime = nil
        activeWorkDuration = nil
        activeAmberLeadTime = nil
        snoozeUnlockAt = nil
        pendingSnoozeDuration = nil
        fiveMoreUnlockAt = nil
        updatePomodoroMenuItems()
        updateMenuBarDisplay()
        persistState()
    }

    @objc func resumeFromPause() {
        guard phase == .paused else { return }
        NSLog("[SoBreak] Resumed from pause")
        pausedUntil = nil
        if lockedAt != nil {
            // Pause expired while the screen is locked — wait for unlock.
            phase = .idle
            updateMenuBarDisplay()
            persistState()
            return
        }
        startWorking()
    }

    // MARK: - Screen Dim

    private func showDim(opacity: CGFloat = 0.4, blocking: Bool = false) {
        hideDim()
        for screen in NSScreen.screens {
            let win = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.backgroundColor = NSColor.black.withAlphaComponent(opacity)
            win.isOpaque = false
            win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 1)
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            win.ignoresMouseEvents = !blocking
            win.isReleasedWhenClosed = false
            win.orderFrontRegardless()
            dimWindows.append(win)
        }
    }

    private func hideDim() {
        for win in dimWindows {
            win.orderOut(nil)
        }
        dimWindows.removeAll()
    }

    // MARK: - Lock Screen

    private typealias LockScreenFunction = @convention(c) () -> Void

    private func lockScreen() {
        NSLog("[SoBreak] Lock now requested")

        if lockScreenWithLoginFramework() {
            return
        }

        let lockPath = "/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession"
        if runDetachedCommandIfExecutable(path: lockPath, arguments: ["-suspend"]) {
            return
        }

        let screenSaverPath = "/System/Library/CoreServices/ScreenSaverEngine.app/Contents/MacOS/ScreenSaverEngine"
        if runDetachedCommandIfExecutable(path: screenSaverPath, arguments: []) {
            return
        }

        NSLog("[SoBreak] Lock mechanisms unavailable — falling back to display sleep")
        _ = runDetachedCommand(path: "/usr/bin/pmset", arguments: ["displaysleepnow"])
    }

    private func lockScreenWithLoginFramework() -> Bool {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW) else {
            if let error = dlerror() {
                NSLog("[SoBreak] Could not load login framework: \(String(cString: error))")
            }
            return false
        }

        guard let symbol = dlsym(handle, "SACLockScreenImmediate") else {
            NSLog("[SoBreak] SACLockScreenImmediate unavailable")
            return false
        }

        let lockImmediately = unsafeBitCast(symbol, to: LockScreenFunction.self)
        lockImmediately()
        return true
    }

    private func runDetachedCommandIfExecutable(path: String, arguments: [String]) -> Bool {
        guard FileManager.default.isExecutableFile(atPath: path) else {
            return false
        }

        return runDetachedCommand(path: path, arguments: arguments)
    }

    private func runDetachedCommand(path: String, arguments: [String]) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: path)
        task.arguments = arguments

        do {
            try task.run()
            return true
        } catch {
            NSLog("[SoBreak] Failed to run \(path): \(error)")
            return false
        }
    }

    // MARK: - Helpers

    private func graceRemainingSeconds() -> Int {
        guard let start = graceStartTime else { return 0 }
        let elapsed = Date().timeIntervalSince(start)
        return max(0, Int(graceDuration - elapsed))
    }

    private func formatCountdown(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

    private func formatMinutes(_ duration: TimeInterval) -> String {
        let minutes = max(1, Int((duration / 60).rounded()))
        return "\(minutes) min"
    }

    // MARK: - Global Hotkeys

    private var hotkeyRefs: [EventHotKeyRef?] = []
    #if DEBUG
    private var debugPreviewStep: Int = -1
    #endif

    private func setupGlobalHotkey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let controller = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(GetApplicationEventTarget(), { (_, event, userData) -> OSStatus in
            guard let userData = userData,
                  let event = event else { return OSStatus(eventNotHandledErr) }

            var hotkeyID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject),
                              EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hotkeyID)

            let controller = Unmanaged<SoBreakController>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async {
                switch hotkeyID.id {
                case 1: // Cmd+Option+T — choose a focus timer
                    controller.toggleTimerPicker()
                #if DEBUG
                case 2: // Cmd+Option+D — cycle debug preview
                    controller.cycleDebugPreview()
                #endif
                default:
                    break
                }
            }
            return noErr
        }, 1, &eventType, controller, nil)

        let modifiers: UInt32 = UInt32(cmdKey | optionKey)

        // Hotkey 1: Cmd+Option+T — focus timer picker
        var ref1: EventHotKeyRef?
        let id1 = EventHotKeyID(signature: OSType(0x5442524B), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_T), modifiers, id1, GetApplicationEventTarget(), 0, &ref1)
        hotkeyRefs.append(ref1)

        #if DEBUG
        // Hotkey 2: Cmd+Option+D — debug preview (debug builds only)
        var ref2: EventHotKeyRef?
        let id2 = EventHotKeyID(signature: OSType(0x5442524B), id: 2)
        RegisterEventHotKey(UInt32(kVK_ANSI_D), modifiers, id2, GetApplicationEventTarget(), 0, &ref2)
        hotkeyRefs.append(ref2)

        NSLog("[SoBreak] Registered global hotkeys: Cmd+Option+T (timer picker), Cmd+Option+D (debug preview)")
        #else
        NSLog("[SoBreak] Registered global hotkey: Cmd+Option+T (timer picker)")
        #endif
    }

    // MARK: - Debug Preview (Cmd+Option+D)

    #if DEBUG
    func cycleDebugPreview() {
        debugPreviewStep += 1
        if debugPreviewStep > 5 { debugPreviewStep = 0 }

        // Clean up before showing next state
        overlayController.dismiss()
        hideDim()
        confirmationWindow?.orderOut(nil)

        let stepName: String
        switch debugPreviewStep {
        case 0:
            stepName = "Break alert (first time)"
            snoozeCount = 0
            showBreakAlert()
        case 1:
            stepName = "Break alert (snoozed 3x, typing code)"
            snoozeCount = 3
            showBreakAlert()
        case 2:
            stepName = "Grace countdown"
            takeBreak()
        case 3:
            stepName = "Nag"
            showNag()
        case 4:
            stepName = "Pomodoro toast"
            overlayController.dismiss()
            hideDim()
            showConfirmationToast("\(settings.shortPomodoroMinutesInt) min timer started")
        case 5:
            stepName = "Dismissed"
            overlayController.dismiss()
            hideDim()
            // Restore normal working state
            phase = .working
            workStartTime = Date()
            activeWorkDuration = settings.workDuration
            activeAmberLeadTime = settings.amberLeadTime
            snoozeCount = 0
            snoozeUntil = nil
            graceStartTime = nil
            updateMenuBarDisplay()
        default:
            stepName = "Unknown"
        }

        NSLog("[SoBreak] Debug preview step \(debugPreviewStep): \(stepName)")
    }
    #endif

    func showConfirmationToast(_ text: String) {
        confirmationWindow?.orderOut(nil)

        let motivation = Messages.pomodoroStarted.randomElement()!
        let dogeEnum = DogeImage.forFocused
        let dogeImg = dogeEnum.nsImage

        let toastView = HStack(spacing: 14) {
            if let img = dogeImg {
                DogeEntranceView(
                    image: img,
                    animation: dogeEnum.entranceAnimation,
                    size: 48
                )
                .shadow(color: Palette.suiInk.opacity(0.08), radius: 4, y: 2)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(text)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundColor(Palette.suiInk)
                Text(motivation)
                    .font(.system(size: 12, weight: .regular, design: .rounded))
                    .foregroundColor(Palette.suiGray)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(Palette.suiPaper)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Palette.suiCyan, lineWidth: 2)
        )

        let size = NSSize(width: 300, height: 88)
        let hostingView = NSHostingView(rootView: toastView.frame(width: size.width, height: size.height))
        hostingView.frame = NSRect(origin: .zero, size: size)

        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main ?? NSScreen.screens.first!
        let origin = NSPoint(
            x: screen.frame.midX - size.width / 2,
            y: screen.visibleFrame.maxY - size.height - 8
        )

        let win = NSWindow(contentRect: NSRect(origin: origin, size: size),
                           styleMask: [.borderless], backing: .buffered, defer: false)
        win.contentView = hostingView
        win.isOpaque = false
        win.backgroundColor = .clear
        win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)))
        win.hasShadow = true
        win.isReleasedWhenClosed = false
        win.orderFrontRegardless()
        confirmationWindow = win

        if settings.soundEnabled {
            NSSound(named: "Blow")?.play()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.confirmationWindow?.orderOut(nil)
            self?.confirmationWindow = nil
        }
    }

    // MARK: - Pomodoro Timers

    @objc private func startPomodoroShort() {
        let minutes = settings.shortPomodoroMinutesInt
        if startPomodoro(minutes: minutes) {
            showConfirmationToast("\(minutes) min timer started")
        }
    }

    @objc private func startPomodoroLong() {
        let minutes = settings.longPomodoroMinutesInt
        if startPomodoro(minutes: minutes) {
            showConfirmationToast("\(minutes) min timer started")
        }
    }

    /// Starts a focus timer. The timer is a second, earlier deadline only — it
    /// never resets the break clock, and it can't be started once a break is due.
    @discardableResult
    func startPomodoro(minutes: Int) -> Bool {
        guard phase == .working else {
            NSLog("[SoBreak] Pomodoro request ignored — not in working phase")
            return false
        }
        pomodoroStartTime = Date()
        customWorkDuration = TimeInterval(minutes * 60)
        NSLog("[SoBreak] Started \(minutes) min pomodoro timer")
        updatePomodoroMenuItems()
        updateMenuBarDisplay()
        persistState()
        return true
    }

    // MARK: - Timer Picker (Cmd+Option+T)

    private var timerPickerWindow: NSWindow?
    private var timerPickerKeyMonitor: Any?
    private var timerPickerResignObserver: NSObjectProtocol?
    private var appBeforeTimerPicker: NSRunningApplication?

    func toggleTimerPicker() {
        if timerPickerWindow != nil {
            dismissTimerPicker()
        } else {
            showTimerPicker()
        }
    }

    @objc private func showTimerPickerFromMenu() {
        showTimerPicker()
    }

    private func showTimerPicker() {
        guard phase == .working else {
            NSLog("[SoBreak] Timer picker ignored — not in working phase")
            return
        }
        confirmationWindow?.orderOut(nil)

        let model = TimerPickerModel(
            shortMinutes: settings.shortPomodoroMinutesInt,
            longMinutes: settings.longPomodoroMinutesInt
        )
        model.onStart = { [weak self] minutes in
            guard let self = self else { return }
            self.dismissTimerPicker()
            if self.startPomodoro(minutes: minutes) {
                self.showConfirmationToast("\(minutes) min timer started")
            }
        }

        let size = TimerPickerView.size
        let hostingView = NSHostingView(rootView: TimerPickerView(model: model))
        hostingView.frame = NSRect(origin: .zero, size: size)

        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
            ?? NSScreen.main ?? NSScreen.screens.first!
        let origin = NSPoint(
            x: screen.visibleFrame.midX - size.width / 2,
            y: screen.visibleFrame.midY - size.height / 2 + screen.visibleFrame.height * 0.12
        )

        // A non-activating panel takes typing without activating So Break, so
        // the app you were in keeps focus once the picker closes.
        let win = TimerPickerPanel(contentRect: NSRect(origin: origin, size: size),
                                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        win.contentView = hostingView
        win.isOpaque = false
        win.backgroundColor = .clear
        win.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.floatingWindow)))
        win.hasShadow = true
        win.isReleasedWhenClosed = false
        win.isMovableByWindowBackground = true
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        timerPickerWindow = win

        timerPickerKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, event.window === self.timerPickerWindow else { return event }
            if event.keyCode == UInt16(kVK_Escape) {
                self.dismissTimerPicker()
                return nil
            }
            return event
        }
        timerPickerResignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: win, queue: .main
        ) { [weak self] _ in
            // Clicking elsewhere closes the picker.
            self?.dismissTimerPicker()
        }

        win.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self, weak win] in
            // Some apps keep the keyboard from a non-activating panel; activate
            // So Break then, and hand focus back when the picker closes.
            guard let self = self, let win = win, self.timerPickerWindow === win, !win.isKeyWindow else { return }
            self.appBeforeTimerPicker = NSWorkspace.shared.frontmostApplication
            NSApp.activate(ignoringOtherApps: true)
            win.makeKeyAndOrderFront(nil)
        }
    }

    private func dismissTimerPicker() {
        guard let win = timerPickerWindow else { return }
        timerPickerWindow = nil
        if let monitor = timerPickerKeyMonitor {
            NSEvent.removeMonitor(monitor)
            timerPickerKeyMonitor = nil
        }
        if let observer = timerPickerResignObserver {
            NotificationCenter.default.removeObserver(observer)
            timerPickerResignObserver = nil
        }
        win.orderOut(nil)
        if let previous = appBeforeTimerPicker, previous != NSRunningApplication.current {
            previous.activate()
        }
        appBeforeTimerPicker = nil
    }

    @objc private func cancelPomodoro() {
        pomodoroStartTime = nil
        customWorkDuration = nil
        NSLog("[SoBreak] Cancelled pomodoro, back to base work timer")
        updatePomodoroMenuItems()
        updateMenuBarDisplay()
        persistState()
    }

    private func updatePomodoroMenuItems() {
        guard let menu = statusItem.menu else { return }
        let hasCustom = customWorkDuration != nil
        let canStart = phase == .working
        menu.item(withTag: 200)?.title = "Start \(settings.shortPomodoroMinutesInt) min timer"
        menu.item(withTag: 201)?.title = "Start \(settings.longPomodoroMinutesInt) min timer"
        menu.item(withTag: 200)?.isHidden = hasCustom || !canStart
        menu.item(withTag: 201)?.isHidden = hasCustom || !canStart
        menu.item(withTag: 203)?.isHidden = !canStart
        menu.item(withTag: 202)?.isHidden = !hasCustom // "Cancel timer"
        menu.item(withTag: 300)?.isHidden = phase != .paused // "Resume reminders"
        if hasCustom {
            let mins = Int(customWorkDuration! / 60)
            menu.item(withTag: 202)?.title = "Cancel \(mins) min timer"
        }
    }

}

// MARK: - Timer Picker View

final class TimerPickerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class TimerPickerModel: ObservableObject {
    static let allowedMinutes = 1...180

    let shortMinutes: Int
    let longMinutes: Int
    @Published var minutesText: String
    var onStart: ((Int) -> Void)?

    init(shortMinutes: Int, longMinutes: Int) {
        self.shortMinutes = shortMinutes
        self.longMinutes = longMinutes
        self.minutesText = String(shortMinutes)
    }

    var customMinutes: Int? {
        guard let value = Int(minutesText.trimmingCharacters(in: .whitespaces)),
              Self.allowedMinutes.contains(value) else { return nil }
        return value
    }

    func start(_ minutes: Int) {
        onStart?(minutes)
    }

    func startCustom() {
        if let minutes = customMinutes { start(minutes) }
    }
}

struct TimerPickerView: View {
    static let size = NSSize(width: 300, height: 176)

    @ObservedObject var model: TimerPickerModel
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(spacing: 16) {
            Text("Start a focus timer")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(Palette.suiInk)

            HStack(spacing: 10) {
                PillButton(title: "\(model.shortMinutes) min", color: Palette.suiCyan, size: .compact) {
                    model.start(model.shortMinutes)
                }
                if model.longMinutes != model.shortMinutes {
                    PillButton(title: "\(model.longMinutes) min", color: Palette.suiCyan, size: .compact) {
                        model.start(model.longMinutes)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("", text: $model.minutesText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundColor(Palette.suiInk)
                    .multilineTextAlignment(.center)
                    .frame(width: 48)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Palette.suiPaperDark))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(fieldFocused ? Palette.suiCyan : Palette.suiInk.opacity(0.12), lineWidth: 1.5)
                    )
                    .focused($fieldFocused)
                    .onSubmit { model.startCustom() }
                    .accessibilityLabel("Minutes")
                Text("min")
                    .font(.system(size: 13, weight: .regular, design: .rounded))
                    .foregroundColor(Palette.suiGray)
                PillButton(title: "Start", color: Palette.suiPink, size: .compact) {
                    model.startCustom()
                }
                .disabled(model.customMinutes == nil)
                .opacity(model.customMinutes == nil ? 0.4 : 1)
            }
        }
        .padding(.horizontal, 20)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Palette.suiPaper)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Palette.suiCyan, lineWidth: 2)
        )
        .onAppear {
            DispatchQueue.main.async { fieldFocused = true }
        }
    }
}

// MARK: - App Delegate

class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = SoBreakController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.start()
        #if DEBUG
        if CommandLine.arguments.contains("--show-settings") {
            DispatchQueue.main.async { [controller] in
                controller.showSettingsForDebugVerification()
            }
        }
        #endif
    }
}

// MARK: - Main

#if TESTING
#else
@main
struct SoBreakAppMain {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
#endif
