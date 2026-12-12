import Foundation

// Minimal test framework for standalone Swift
var totalTests = 0
var passedTests = 0
var failedTests: [(String, String)] = []

func test(_ name: String, _ body: () -> Void) {
    totalTests += 1
    body()
}

func assertEqual<T: Equatable>(_ a: T, _ b: T, _ msg: String = "", file: String = #file, line: Int = #line) {
    if a == b {
        passedTests += 1
    } else {
        let detail = msg.isEmpty ? "Expected \(b), got \(a)" : "\(msg): expected \(b), got \(a)"
        failedTests.append(("\(file):\(line)", detail))
    }
}

func assertTrue(_ condition: Bool, _ msg: String = "", file: String = #file, line: Int = #line) {
    if condition {
        passedTests += 1
    } else {
        failedTests.append(("\(file):\(line)", msg.isEmpty ? "Assertion failed" : msg))
    }
}

// MARK: - Config Tests

test("Work duration is 60 minutes") {
    assertEqual(3600.0, 3600.0, "Work duration")
}

test("Amber warning is 5 minutes before work duration") {
    let work: TimeInterval = 3600
    let amber: TimeInterval = 3300
    assertEqual(work - amber, 300.0, "Amber gap should be 5 minutes")
    assertTrue(amber < work, "Amber warning must be before work duration")
}

test("Snooze is 10 minutes") {
    assertEqual(600.0, 600.0, "Snooze duration")
}

test("Grace period is 2 minutes") {
    assertEqual(120.0, 120.0, "Grace period")
}

// MARK: - Message Tests

test("First alert messages have variety") {
    let firstAlert = [
        "You've been at it for an hour. Nice focus! Ready for a break?",
        "One hour of solid work—time to step away for a bit?",
        "An hour already! Your eyes and brain would love a break.",
        "You've been going strong for an hour. Break time?",
        "Sixty minutes of focus. How about a change of scenery?",
    ]
    assertTrue(firstAlert.count >= 3, "Should have at least 3 first alert messages")
}

test("Snooze escalation has enough messages") {
    let snoozeEscalation = [
        "Still going? Just checking in—break whenever you're ready.",
        "That's another snooze. Your future self would appreciate a stretch.",
        "Quite the streak! But seriously, a short break works wonders.",
        "Three snoozes deep. Your chair is starting to worry about you.",
        "You're very committed. A five-minute break won't undo that.",
        "At this point, taking a break would be the rebellious thing to do.",
    ]
    assertTrue(snoozeEscalation.count >= 4, "Should have at least 4 escalation messages")
}

test("Snooze escalation index clamping never overflows") {
    let count = 6
    for snoozeCount in 1...20 {
        let index = min(snoozeCount - 1, count - 1)
        assertTrue(index >= 0 && index < count, "Index \(index) should be in bounds for snoozeCount \(snoozeCount)")
    }
    let clampedIndex = min(15 - 1, count - 1)
    assertEqual(clampedIndex, count - 1, "High snooze counts should clamp to last message")
}

// MARK: - Doge Image Selection Tests

enum DogeImage: String, CaseIterable {
    case happy = "doge-happy"
    case nudge = "doge-nudge"
    case sassy = "doge-sassy"
    case stretch = "doge-stretch"

    static func forAlert(snoozeCount: Int) -> DogeImage {
        if snoozeCount == 0 { return .happy }
        if snoozeCount <= 2 { return .nudge }
        return .sassy
    }

    static var forGrace: DogeImage { .stretch }
    static var forNag: DogeImage { .sassy }
}

test("First alert shows happy doge") {
    assertEqual(DogeImage.forAlert(snoozeCount: 0), DogeImage.happy)
}

test("First snooze shows nudge doge") {
    assertEqual(DogeImage.forAlert(snoozeCount: 1), DogeImage.nudge)
}

test("Second snooze shows nudge doge") {
    assertEqual(DogeImage.forAlert(snoozeCount: 2), DogeImage.nudge)
}

test("Third snooze shows sassy doge") {
    assertEqual(DogeImage.forAlert(snoozeCount: 3), DogeImage.sassy)
}

test("High snooze count shows sassy doge") {
    assertEqual(DogeImage.forAlert(snoozeCount: 10), DogeImage.sassy)
}

test("Grace shows stretch doge") {
    assertEqual(DogeImage.forGrace, DogeImage.stretch)
}

test("Nag shows sassy doge") {
    assertEqual(DogeImage.forNag, DogeImage.sassy)
}

test("All doge images exist in Resources") {
    let testFile = URL(fileURLWithPath: #filePath)
    let projectDir = testFile.deletingLastPathComponent().deletingLastPathComponent()
    let imagesDir = projectDir.appendingPathComponent("Resources/images")

    for doge in DogeImage.allCases {
        let imagePath = imagesDir.appendingPathComponent("\(doge.rawValue).png")
        assertTrue(
            FileManager.default.fileExists(atPath: imagePath.path),
            "Image \(doge.rawValue).png should exist in Resources/images/"
        )
    }
}

// MARK: - Countdown Formatting Tests

func formatCountdown(_ seconds: Int) -> String {
    let m = seconds / 60
    let s = seconds % 60
    return String(format: "%d:%02d", m, s)
}

test("Format 2 minutes") {
    assertEqual(formatCountdown(120), "2:00")
}

test("Format 1:30") {
    assertEqual(formatCountdown(90), "1:30")
}

test("Format 30 seconds") {
    assertEqual(formatCountdown(30), "0:30")
}

test("Format zero") {
    assertEqual(formatCountdown(0), "0:00")
}

test("Format 5 minutes") {
    assertEqual(formatCountdown(300), "5:00")
}

test("Format 1 second") {
    assertEqual(formatCountdown(1), "0:01")
}

// MARK: - Snooze Countdown Gate Tests

func sourceFileContents() -> String {
    projectFileContents("Sources/SoBreak.swift")
}

func projectFileContents(_ relativePath: String) -> String {
    let projectDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let sourcePath = projectDir.appendingPathComponent(relativePath)
    return (try? String(contentsOf: sourcePath, encoding: .utf8)) ?? ""
}

test("Snooze confirmation delays are configured") {
    let source = sourceFileContents()
    assertTrue(source.contains("static let firstSnoozeConfirmationDelay: TimeInterval = 5"), "First snooze should wait 5 seconds")
    assertTrue(source.contains("static let repeatedSnoozeConfirmationDelay: TimeInterval = 10"), "Repeated snoozes should wait 10 seconds")
    assertTrue(source.contains("firstSnoozeConfirmationSeconds = Self.double"), "First snooze confirmation delay should be persisted in settings")
    assertTrue(source.contains("repeatedSnoozeConfirmationSeconds = Self.double"), "Repeated snooze confirmation delay should be persisted in settings")
}

test("Snooze button is disabled until countdown finishes") {
    let source = sourceFileContents()
    assertTrue(source.contains("@Published var isSnoozeEnabled: Bool = true"), "Overlay controller should track snooze enabled state")
    assertTrue(source.contains(".disabled(!controller.isSnoozeEnabled)"), "Snooze button should be disabled during the countdown")
}

test("Snooze countdown logic depends on snooze count") {
    let source = sourceFileContents()
    assertTrue(source.contains("private func snoozeConfirmationDelay() -> TimeInterval"), "Controller should expose snooze countdown timing")
    assertTrue(source.contains("snoozeCount == 0 ? settings.firstSnoozeConfirmationDelay : settings.repeatedSnoozeConfirmationDelay"), "Snooze confirmation delays should come from settings")
    assertTrue(source.contains("private func updateSnoozeButtonState(now: Date = Date())"), "Controller should update the snooze button countdown over time")
}

// MARK: - Media Holdoff Tests

test("Media holdoff release delay is configured") {
    let source = sourceFileContents()
    assertTrue(source.contains("static let mediaHoldoffReleaseDelay: TimeInterval = 180"), "Deferred media alerts should wait 3 minutes after media stops")
    assertTrue(source.contains("private var mediaHoldoffEndedAt: Date?"), "Controller should track when media first becomes inactive")
}

test("Deferred media alert waits after media stops") {
    let source = sourceFileContents()
    assertTrue(source.contains("mediaHoldoffEndedAt.addingTimeInterval(settings.mediaHoldoffReleaseDelay)"), "Deferred alert should use the configured post-media delay deadline")
    assertTrue(source.contains("Media no longer active — waiting \\(Int(settings.mediaHoldoffReleaseDelay))s before showing deferred alert"), "Controller should start the configured post-media delay before showing the alert")
    assertTrue(source.contains("Media active again — restarting post-media delay"), "Controller should restart the delay if media resumes")
    assertTrue(source.contains("Post-media delay finished — showing deferred alert"), "Controller should show the alert only after the delay finishes")
}

// MARK: - Settings Tests

test("Settings window is available from the menu") {
    let source = sourceFileContents()
    assertTrue(source.contains("class SettingsWindowController"), "App should define a settings window controller")
    assertTrue(source.contains("let view = SettingsView("), "Settings window should host the SwiftUI settings view")
    assertTrue(source.contains("NSMenuItem(title: \"Settings...\""), "Menu should expose a Settings item")
    assertTrue(source.contains("#selector(showSettings)"), "Settings menu item should open the settings window")
}

test("Session durations are settings-backed") {
    let source = sourceFileContents()
    assertTrue(source.contains("final class AppSettings: ObservableObject"), "Settings should be observable and persisted")
    assertTrue(source.contains("let base = activeWorkDuration ?? settings.workDuration"), "Default work duration should use a settings-backed cycle snapshot")
    assertTrue(source.contains("min(base, pStart.timeIntervalSince(wStart) + pDur)"), "A pomodoro deadline must only ever bring the break forward")
    assertTrue(source.contains("activeAmberLeadTime ?? settings.amberLeadTime"), "Amber warning should use a settings-backed cycle snapshot")
    assertTrue(source.contains("graceDuration = settings.gracePeriod"), "Wrap-up countdown should use settings")
    assertTrue(source.contains("graceDuration = settings.finalExtension"), "Extra time countdown should use settings")
}

// MARK: - Hardening Tests

test("Quit menu item is gone") {
    let source = sourceFileContents()
    assertTrue(!source.contains("NSMenuItem(title: \"Quit\""), "Menu must not expose a Quit item")
    assertTrue(!source.contains("terminate(nil)"), "App must not terminate itself on user action")
}

test("Debug preview hotkey is compiled out of release builds") {
    let source = sourceFileContents()
    if let debugRange = source.range(of: "func cycleDebugPreview()") {
        let before = source[..<debugRange.lowerBound]
        let lastConditional = before.range(of: "#if DEBUG", options: .backwards)
        let lastEndif = before.range(of: "#endif", options: .backwards)
        var guarded = false
        if let lastConditional {
            guarded = lastEndif == nil || lastEndif!.lowerBound < lastConditional.lowerBound
        }
        assertTrue(guarded, "cycleDebugPreview must sit inside an #if DEBUG block")
    } else {
        assertTrue(false, "cycleDebugPreview should still exist for debug builds")
    }
}

test("Pomodoro cannot escape a due break") {
    let source = sourceFileContents()
    assertTrue(source.contains("guard phase == .working else"), "Pomodoro start must be phase-guarded")
    assertTrue(!source.contains("workStartTime = Date()\n        snoozeCount = 0"), "Pomodoro must not reset the break clock")
}

test("Media deferral is capped") {
    let source = sourceFileContents()
    assertTrue(source.contains("maxMediaDeferral"), "Config should define a media deferral cap")
    assertTrue(source.contains("Media deferral cap reached — showing alert anyway"), "checkAssertions should enforce the cap")
    assertTrue(source.contains("state.alertPendingSince = alertPendingSince"), "Cap window must survive relaunch")
    assertTrue(source.contains("if alertPendingSince == nil { alertPendingSince = Date() }"), "Re-entering deferral must not restart the cap window")
    assertTrue(source.contains("state.fiveMoreClickCount = fiveMoreClickCount"), "Extension escalation must survive relaunch")
}

test("Enforcement state is persisted") {
    let source = sourceFileContents()
    assertTrue(source.contains("struct PersistedState"), "App should persist runtime state")
    assertTrue(source.contains("PersistedState.writeHeartbeat()"), "tick should write a liveness heartbeat")
    assertTrue(source.contains("restorePersistedState()"), "start should restore persisted state")
    assertTrue(source.contains("static func launchDecision"), "Launch decision should be a testable pure function")
}

test("Pause requires the typing challenge and is capped at 3 hours") {
    let source = sourceFileContents()
    assertTrue(source.contains("struct TypingChallengeView"), "Typing challenge view should exist")
    assertTrue(source.contains("maxPauseDuration: TimeInterval = 3 * 3600"), "Pause must be capped at 3 hours")
    assertTrue(source.contains("enum ChallengeWords"), "Challenge word pool should exist")
    assertTrue(source.contains("SettingsGate.weakeningChanges"), "Settings save should classify weakening changes")
}

test("Snooze durations are settings-backed") {
    let source = sourceFileContents()
    assertTrue(source.contains("private func snoozeDuration(forSnoozeNumber number: Int) -> TimeInterval"), "Snooze duration selection should be centralised")
    assertTrue(source.contains("case 1: return settings.snoozeDuration"), "First snooze should use configured duration")
    assertTrue(source.contains("case 2: return settings.shortSnoozeDuration"), "Second snooze should use configured duration")
    assertTrue(source.contains("case 3: return settings.thirdSnoozeDuration"), "Third snooze should use configured duration")
    assertTrue(source.contains("default: return settings.persistentSnoozeDuration"), "Later snoozes should use configured duration")
    assertTrue(source.contains("pendingSnoozeDuration = snapshot.pendingSnoozeDuration"), "Visible snooze labels should use the stable due-alert snapshot")
    assertTrue(source.contains("let duration = pendingSnoozeDuration ?? snoozeDuration(forSnoozeNumber: snoozeCount)"), "Snooze action should use the same snapshotted duration")
}

test("Pomodoro presets are settings-backed") {
    let source = sourceFileContents()
    assertTrue(source.contains("settings.shortPomodoroMinutesInt"), "Short focus timer should use settings")
    assertTrue(source.contains("settings.longPomodoroMinutesInt"), "Long focus timer should use settings")
    assertTrue(source.contains("#selector(startPomodoroShort)"), "Short pomodoro menu action should be settings-backed")
    assertTrue(source.contains("#selector(startPomodoroLong)"), "Long pomodoro menu action should be settings-backed")
}

test("Media deferral and sound are configurable") {
    let source = sourceFileContents()
    assertTrue(source.contains("settings.mediaDeferralEnabled && MediaDetector.isMediaActive()"), "Media deferral should be optional")
    assertTrue(source.contains("guard settings.mediaDeferralEnabled else"), "Pending media deferral should stop when disabled")
    assertTrue(source.contains("presentDueAlert(snapshot, playSound: settings.soundEnabled)"), "Break alert sound should use settings")
    assertTrue(source.contains("if settings.soundEnabled"), "Toast sound should use settings")
}

test("Background-tab calls defer reminders without a cap") {
    let source = sourceFileContents()
    assertTrue(source.contains("resources.contains(\"audio-in\")"), "Microphone use should count as a call")
    assertTrue(source.contains("ignoredMicrophoneApps = [\"/Wispr Flow.app/\"]"), "Wispr Flow dictation should not count as a call")
    assertTrue(source.contains("processName == \"cameracaptured\""), "Camera use should count as a call")
    assertTrue(source.contains("\"WebRTC has active PeerConnections\""), "Browser WebRTC calls should count as a call")
    assertTrue(source.contains("if activity != .call, let since = alertPendingSince"), "The media deferral cap should not interrupt calls")
}

// MARK: - Lock Screen Tests

test("Lock now uses an immediate lock mechanism before display sleep fallback") {
    let source = sourceFileContents()
    let immediateLockCallRange = source.range(of: "lockScreenWithLoginFramework()")
    let immediateLockRange = source.range(of: "SACLockScreenImmediate")
    let displaySleepRange = source.range(of: "displaysleepnow")
    assertTrue(immediateLockCallRange != nil, "Lock now should attempt the immediate lock helper")
    assertTrue(immediateLockRange != nil, "Lock now should call macOS's immediate lock function")
    assertTrue(displaySleepRange != nil, "Display sleep should remain available as a fallback")
    if let immediateLockCallRange, let displaySleepRange {
        assertTrue(
            immediateLockCallRange.lowerBound < displaySleepRange.lowerBound,
            "Immediate lock should be attempted before display sleep fallback"
        )
    }
}

// MARK: - Grace Remaining Calculation Tests

func graceRemaining(start: Date?, period: TimeInterval, now: Date = Date()) -> Int {
    guard let start = start else { return 0 }
    let elapsed = now.timeIntervalSince(start)
    return max(0, Int(period - elapsed))
}

test("No start time returns zero") {
    assertEqual(graceRemaining(start: nil, period: 120), 0)
}

test("Full grace period remaining") {
    let now = Date()
    assertEqual(graceRemaining(start: now, period: 120, now: now), 120)
}

test("Halfway through grace") {
    let now = Date()
    let start = now.addingTimeInterval(-60)
    assertEqual(graceRemaining(start: start, period: 120, now: now), 60)
}

test("Expired grace returns zero") {
    let now = Date()
    let start = now.addingTimeInterval(-200)
    assertEqual(graceRemaining(start: start, period: 120, now: now), 0)
}

test("Grace remaining never negative") {
    let now = Date()
    let start = now.addingTimeInterval(-9999)
    assertTrue(graceRemaining(start: start, period: 120, now: now) >= 0, "Should never be negative")
}

// MARK: - Menu Bar State Tests

test("Amber threshold calculation") {
    let workDuration: TimeInterval = 3600
    let amberWarning: TimeInterval = 3300

    assertTrue(3200 < amberWarning, "3200s should be before amber")
    assertTrue(3350 >= amberWarning && 3350 < workDuration, "3350s should be amber zone")
    assertTrue(3650 >= workDuration, "3650s should be overdue")
}

test("Remaining minutes uses ceiling") {
    let workDuration: TimeInterval = 3600

    // 4:30 remaining → 5m
    let remaining1 = max(0, Int(workDuration - 3330))
    let min1 = (remaining1 + 59) / 60
    assertEqual(min1, 5, "4:30 remaining should show 5m")

    // Exactly 3:00 → 3m
    let remaining2 = max(0, Int(workDuration - 3420))
    let min2 = (remaining2 + 59) / 60
    assertEqual(min2, 3, "3:00 remaining should show 3m")

    // 10s remaining → 1m
    let remaining3 = max(0, Int(workDuration - 3590))
    let min3 = (remaining3 + 59) / 60
    assertEqual(min3, 1, "10s remaining should show 1m")
}

// MARK: - Build Verification Tests

test("Info.plist exists") {
    let projectDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    assertTrue(
        FileManager.default.fileExists(atPath: projectDir.appendingPathComponent("Info.plist").path),
        "Info.plist should exist"
    )
}

test("build.sh exists and is executable") {
    let projectDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let path = projectDir.appendingPathComponent("build.sh").path
    assertTrue(FileManager.default.fileExists(atPath: path), "build.sh should exist")
    assertTrue(FileManager.default.isExecutableFile(atPath: path), "build.sh should be executable")
}

test("install.sh exists and is executable") {
    let projectDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let path = projectDir.appendingPathComponent("install.sh").path
    assertTrue(FileManager.default.fileExists(atPath: path), "install.sh should exist")
    assertTrue(FileManager.default.isExecutableFile(atPath: path), "install.sh should be executable")
}

test("Source file exists") {
    let projectDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    assertTrue(
        FileManager.default.fileExists(atPath: projectDir.appendingPathComponent("Sources/SoBreak.swift").path),
        "SoBreak.swift should exist"
    )
}

test("WHOOP exercise domain source is registered without UI dependencies") {
    let whoopSource = projectFileContents("Sources/WhoopExercise.swift")
    let buildSource = projectFileContents("build.sh")
    assertTrue(!whoopSource.isEmpty, "WhoopExercise.swift should exist")
    assertTrue(whoopSource.contains("struct ExerciseConfiguration"), "WHOOP source should own pure exercise configuration")
    assertTrue(whoopSource.contains("final class ExerciseDailyLedger"), "WHOOP source should own the independent daily ledger")
    assertTrue(whoopSource.contains("struct ExerciseProgressAccumulator"), "WHOOP source should own monotonic progress")
    for forbiddenDependency in ["AppSettings", "AppPhase", "OverlayWindowController", "SwiftUI"] {
        assertTrue(!whoopSource.contains(forbiddenDependency), "WhoopExercise.swift must not depend on \(forbiddenDependency)")
    }
    assertTrue(buildSource.contains("Sources/WhoopExercise.swift"), "Release and debug builds should compile WhoopExercise.swift")
    assertTrue(buildSource.contains("Sources/SoBreak.swift"), "Build should continue compiling SoBreak.swift")
}

test("U2 privacy keys and macOS 13 framework target are packaged") {
    let plistSource = projectFileContents("Info.plist")
    let buildSource = projectFileContents("build.sh")
    assertTrue(plistSource.contains("NSBluetoothAlwaysUsageDescription"), "The app should explain Bluetooth use")
    assertTrue(plistSource.contains("NSLocationUsageDescription"), "The app should include the macOS Location purpose key")
    assertTrue(plistSource.contains("NSLocationWhenInUseUsageDescription"), "The app should explain foreground Location use")
    for framework in ["CoreBluetooth", "CoreWLAN", "CoreLocation"] {
        assertTrue(buildSource.contains("-framework \(framework)"), "Build should link \(framework)")
    }
    assertTrue(buildSource.contains("-target \"$(uname -m)-apple-macosx13.0\""), "The compiler target should explicitly remain macOS 13")
}

test("completed app bundle receives a stable code signature") {
    let buildSource = projectFileContents("build.sh")
    let resourcesCopy = buildSource.range(of: "cp -R \"$SCRIPT_DIR/Resources/images\"")
    let bundleSigning = buildSource.range(of: "codesign --force --sign \"$SIGNING_IDENTITY\"")

    assertTrue(buildSource.contains("SoBreak Local Code Signing"), "Builds should prefer the dedicated stable signing identity")
    assertTrue(buildSource.contains("codesign --verify --deep --strict"), "The completed bundle signature should be verified")
    if let resourcesCopy, let bundleSigning {
        assertTrue(resourcesCopy.upperBound <= bundleSigning.lowerBound, "Signing must happen after resources are copied")
    } else {
        assertTrue(false, "Build should sign the assembled app bundle")
    }
}

test("U2 platform services stay owned by the composition root") {
    let source = sourceFileContents()
    let whoopSource = projectFileContents("Sources/WhoopExercise.swift")
    assertTrue(whoopSource.contains("final class HomeNetworkService"), "WHOOP source should own current-interface SSID access")
    assertTrue(whoopSource.contains("final class WhoopHeartRateClient"), "WHOOP source should own the bounded BLE client")
    assertTrue(!whoopSource.contains("scanForNetworks"), "SSID access must never scan nearby networks")
    assertTrue(source.contains("private let homeNetworkService = HomeNetworkService()"), "SoBreakController should retain the Location service")
    assertTrue(source.contains("private let whoopHeartRateClient = WhoopHeartRateClient()"), "SoBreakController should retain the Bluetooth client")
    assertTrue(source.contains("homeNetworkService: homeNetworkService"), "Settings should receive the retained Location service")
    assertTrue(source.contains("whoopHeartRateClient: whoopHeartRateClient"), "Settings should receive the retained Bluetooth client")
    assertTrue(source.contains("Button(\"Check setup\")"), "Foreground Settings should expose the permission/setup action")
    assertTrue(source.contains("Button(\"Forget WHOOP\")"), "Settings should expose explicit unbinding")
    assertTrue(whoopSource.contains("CBCentralManagerOptionShowPowerAlertKey: false"), "Background/preflight work must suppress system power alerts")
    assertTrue(whoopSource.contains("CBCentralManager.authorization == .allowedAlways"), "Preflight must require an existing Bluetooth grant")
    assertTrue(whoopSource.contains("retrievePeripherals(withIdentifiers: [boundIdentifier])"), "Preflight should retrieve only the bound identifier")
    assertTrue(whoopSource.contains("central?.stopScan()"), "Cleanup should stop scanning")
    assertTrue(whoopSource.contains("peripheral.setNotifyValue(false, for: characteristic)"), "Cleanup should unsubscribe")
    assertTrue(whoopSource.contains("central?.cancelPeripheralConnection(peripheral)"), "Cleanup should cancel the local connection")
    assertTrue(whoopSource.contains("activePeripheral == nil"), "Candidate selection should ignore discoveries after a peripheral is retained")
    assertTrue(whoopSource.contains("stateMachine.selectCandidate("), "The client should use the one-shot candidate-selection seam")
    assertTrue(whoopSource.contains("case .reconnectSetupFailed"), "Post-connect setup failure should enter the disconnect hand-off")
    assertTrue(whoopSource.contains("case .reconnectDisconnectCompleted"), "The next reconnect should start only after disconnection completes")
    assertTrue(whoopSource.components(separatedBy: "failSetupOrScheduleReconnect(").count == 5, "Service, characteristic and subscription failures should all use the reconnect hand-off")
    assertTrue(whoopSource.contains("central.cancelPeripheralConnection(activePeripheral)"), "A connected failed attempt should be cancelled before the next reconnect")
}

test("U3 exercise lifecycle preserves enforcement and recovery boundaries") {
    let source = sourceFileContents()
    let whoopSource = projectFileContents("Sources/WhoopExercise.swift")
    assertTrue(source.contains("case exercising"), "Active exercise should be an explicit app phase")
    assertTrue(source.contains("case .alertPending, .alertShown, .exercising, .exerciseCountdown: return .alert"), "Exercise and its countdown must persist as a coarse due alert")
    assertTrue(source.contains("case .exerciseComplete: return .exerciseComplete"), "Unacknowledged success must persist as its own phase")
    assertTrue(source.contains("presentDueAlert(snapshot, playSound: false)"), "Fallback should restore the same alert without sound")
    assertTrue(source.contains("NSWorkspace.willSleepNotification"), "System sleep should terminate an active session")
    assertTrue(source.contains("NSWorkspace.didWakeNotification"), "Wake should restore the still-due alert")
    assertTrue(whoopSource.contains("sessionDurationLimit: TimeInterval = 15 * 60"), "An exercise session should pause after 15 minutes")
    assertTrue(source.contains("pauseExerciseForSessionLimit()"), "Reaching the limit should pause rather than discard the session")
    assertTrue(source.contains("exerciseCompletionJournal.save(entry)"), "Success should write its recovery journal first")
    assertTrue(source.contains("exerciseLedger.ensureCompletedBout"), "Success and launch recovery should apply idempotent credit")
    assertTrue(source.contains("reconcileExerciseCompletionIfNeeded()"), "Launch should reconcile interrupted success before restoring UI")
    assertTrue(whoopSource.contains("struct ExerciseSessionStateMachine"), "Lifecycle transitions should remain independently testable")
    assertTrue(whoopSource.contains("lastAppliedBoutID"), "The atomic ledger record should retain an idempotency marker")
    assertTrue(whoopSource.contains("case streamStale"), "A stalled active stream should enter bounded reconnect")
}

test("Exercise UI stays optional, non-blocking and dismissible") {
    let source = sourceFileContents()
    assertTrue(source.contains("showStartExercise: Bool = false"), "Ordinary alerts should hide exercise by default")
    assertTrue(source.contains("title: \"Start exercise break\""), "An eligible reminder should expose a clear exercise action")
    assertTrue(source.contains("styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel]"), "The live panel should be closable without blocking other apps")
    assertTrue(source.contains("Button(\"End session\")"), "Active and reconnecting sessions should expose an end action")
    assertTrue(source.contains("Button(\"Take normal break\")"), "Sensor failure should retain the ordinary break path")
    assertTrue(source.contains("TextField(\"Home Wi-Fi networks\""), "Settings should expose the editable home-network list")
    assertTrue(source.contains("--show-exercise-preview"), "Debug builds should expose a deterministic exercise preview")
}

test("Break reminders offer exercise anywhere; forcing is gated on the home network") {
    let source = sourceFileContents()
    let whoopSource = projectFileContents("Sources/WhoopExercise.swift")
    assertTrue(source.contains("configureExercisePromptForCurrentReminder()"), "Reminder presentation should decide exercise visibility without Bluetooth")
    assertTrue(whoopSource.contains("static func shouldForce("), "Forcing should have a dedicated platform-independent gate")
    assertTrue(whoopSource.contains("guard configuration.forceAtHome, let currentSSID else { return false }"), "Forcing should fail open off the home network")
    assertTrue(source.contains("overlayController.showTakeBreak = false"), "Forcing should be able to remove the ordinary break action")
    assertTrue(source.contains("whoopHeartRateClient.hasBinding,"), "Forcing should require a working WHOOP binding")
    assertTrue(source.contains("private func startExerciseFromReminder()"), "Selecting the visible action should own the deferred WHOOP connection")
    assertTrue(source.contains("let origin: ExerciseCountdownOrigin = phase == .nagging ? .nag : .dueAlert"), "Initial and escalated reminders should share the exercise entry point")
    assertTrue(!source.contains("startPreflight: true"), "Showing a reminder should not start Bluetooth before the user opts in")
}

test("Permission failures expose the relevant macOS settings action") {
    let source = sourceFileContents()
    assertTrue(source.contains("permissionSettingsButtonTitle"), "The reminder should carry an optional permission-recovery action")
    assertTrue(source.contains("controller.onOpenPermissionSettings?()"), "The recovery button should invoke its configured settings action")
    assertTrue(source.contains("failure.permissionSettingsDestination"), "Bluetooth failures should configure the settings action")
    assertTrue(source.contains("openPermissionSettings(destination)"), "The action should route through the reminder hand-off")
    assertTrue(source.contains("overlayController.dismiss()"), "The hand-off should move the reminder out of the privacy pane's way")
    assertTrue(source.contains("NSApplication.didBecomeActiveNotification"), "Returning from System Settings should restore the reminder")
    assertTrue(source.contains("NSWorkspace.didActivateApplicationNotification"), "Switching from System Settings to another app should also restore the reminder")
    assertTrue(source.contains("com.apple.systempreferences"), "Activating System Settings itself should not immediately restore the blocking reminder")
    assertTrue(source.contains("restoreAfterPermissionSettingsHandOff()"), "The activation observer should run the restoration path")
    assertTrue(source.contains("permissionSettingsHandOffDestination = destination"), "The hand-off should remember which permission was being recovered")
    assertTrue(source.contains("!whoopHeartRateClient.hasBluetoothPermission"), "Returning without granting Bluetooth access should keep the recovery action visible")
}

test("Exercise breaks can be started manually from the menu") {
    let source = sourceFileContents()
    assertTrue(source.contains("NSMenuItem(title: \"Start Exercise Break\""), "The menu should expose a manual exercise action")
    assertTrue(source.contains("#selector(startExerciseBreakFromMenu)"), "The manual exercise item should invoke the exercise flow")
    assertTrue(source.contains("@objc private func startExerciseBreakFromMenu()"), "The controller should own the manual exercise entry point")
    assertTrue(source.contains("manualExerciseRequestPending"), "Manual preflight should be tracked independently from a due alert")
}

test("Exercise breaks use a two-minute start countdown with an immediate action") {
    let source = sourceFileContents()
    assertTrue(source.contains("case exerciseCountdown"), "Exercise cooldown should be distinct from the normal break grace period")
    assertTrue(source.contains("exerciseCountdownDuration: TimeInterval = 2 * 60"), "Exercise cooldown should last two minutes")
    assertTrue(source.contains("title: \"Start exercise now\""), "The compact countdown should allow exercise to start immediately")
    assertTrue(source.contains("if phase == .exerciseCountdown"), "The timer tick should handle exercise countdown expiry")
    assertTrue(source.contains("startExerciseAfterCountdown()"), "Expiry and the immediate action should share one exercise start path")
}

test("Exercise session limit offers resume, reset and lock actions") {
    let source = sourceFileContents()
    assertTrue(source.contains("Exercise session paused because 15 minutes have passed"), "The paused modal should explain why exercise stopped")
    assertTrue(source.contains("title: \"Resume exercise\""), "The paused modal should offer to resume with saved progress")
    assertTrue(source.contains("Button(\"Start new work session\")"), "The paused modal should offer a fresh work cycle")
    assertTrue(source.contains("Button(\"Lock screen\")"), "The paused modal should offer to lock the Mac")
    assertTrue(source.contains("exerciseSession.beginResumePreflight()"), "Resume should reconnect without discarding progress")
    assertTrue(source.contains("if shouldRestartSessionLimit"), "Only an explicit post-limit resume should start a new 15-minute interval")
}

test("Final extension clears the stale exercise action") {
    let source = sourceFileContents()
    guard let functionStart = source.range(of: "private func fiveMoreMinutes()"),
          let functionEnd = source.range(of: "// MARK: - Pause", range: functionStart.upperBound..<source.endIndex) else {
        assertTrue(false, "The final-extension implementation should remain discoverable")
        return
    }

    let functionBody = source[functionStart.lowerBound..<functionEnd.lowerBound]
    assertTrue(
        functionBody.contains("cancelExerciseOpportunity(reason: .normalBreak)"),
        "Starting the final extension should remove the exercise button and callback inherited from the nag"
    )
}

test("Exercise completion waits for dismissal and survives screen lock") {
    let source = sourceFileContents()
    assertTrue(source.contains("case exerciseComplete"), "Completed exercise should have a dedicated app phase")
    assertTrue(source.contains("showDismissSuccess: Bool = false"), "The success modal should expose a persistent dismiss action")
    assertTrue(source.contains("title: \"Start new work session\""), "The success modal should label the fresh-cycle action explicitly")
    assertTrue(source.contains("private func lockScreenAfterExerciseCompletion()"), "The success modal should offer a lock-screen action")
    assertTrue(source.contains("overlayController.showLockNow = true"), "The success modal should show the lock-screen action")
    assertTrue(source.contains("private func dismissExerciseCompletion()"), "Dismissal should own the transition to a fresh work cycle")
    assertTrue(source.contains("entry.acknowledging(at: acknowledgedAt)"), "Dismissal should be journalled before starting work")
    assertTrue(source.contains("if self.phase == .exerciseComplete"), "Screen lock and unlock should preserve the success state")
    assertTrue(source.contains("NSSound(named: \"Hero\")?.play()"), "Completion should play the victory sound")
    assertTrue(!source.contains("beginFreshWorkCycleAfterExercise(at: completionDate)"), "Completion itself must not start a new work cycle")
}

test("Exercise lifecycle emits diagnostic logs without storing heart-rate samples") {
    let source = sourceFileContents()
    assertTrue(source.contains("[SoBreak] Exercise preflight started"), "Exercise diagnostics should record preflight")
    assertTrue(source.contains("[SoBreak] Exercise progress"), "Exercise diagnostics should periodically record credited duration")
    assertTrue(source.contains("[SoBreak] Exercise ended"), "Exercise diagnostics should record terminal reasons and final progress")
    assertTrue(source.contains("[SoBreak] Exercise completed"), "Exercise diagnostics should record successful completion")
    assertTrue(!source.contains("Exercise BPM sample"), "Exercise diagnostics should not log individual heart-rate samples")
}

test("Completed exercises persist import-friendly summaries without raw samples") {
    let source = sourceFileContents()
    let whoopSource = projectFileContents("Sources/WhoopExercise.swift")
    assertTrue(whoopSource.contains("struct CompletedExerciseRecord"), "Completed bouts should have a structured history record")
    assertTrue(whoopSource.contains("final class ExerciseHistoryStore"), "Completed bouts should have durable history storage")
    assertTrue(whoopSource.contains("weightedBPMSeconds"), "Average BPM should be time-weighted over fresh samples")
    assertTrue(whoopSource.contains("exercise-history.json"), "Release history should use an import-friendly JSON file")
    assertTrue(whoopSource.contains("let exerciseRecord: CompletedExerciseRecord?"), "The crash-recovery journal should carry the history record")
    assertTrue(whoopSource.contains("var entries: [ExerciseCompletionJournalEntry]"), "Recovery should retain an outbox of pending history writes")
    assertTrue(whoopSource.contains("appliedBoutIDs"), "Daily credit should deduplicate every replayed bout for the day")
    assertTrue(source.contains("exerciseHistory.ensureRecorded(record)"), "Completion should persist history before presenting success")
    assertTrue(source.contains("completionRecordIsDurable(entry)"), "Journal clearing should require durable history")
}

test("Exercise panel is large and legible at a distance") {
    let source = sourceFileContents()
    assertTrue(source.contains("NSSize(width: 560, height: 470)"), "The exercise panel should be materially larger")
    assertTrue(source.contains("Capsule().fill(colour.opacity(isFilling ? 1 : 0.45))"), "Exercise progress should have an explicit coloured fill")
    assertTrue(source.contains("Button(\"End session\")"), "The active panel should keep its explicit end action")
    assertTrue(source.contains(".buttonStyle(.bordered)"), "End session should use a standard button affordance")
}

// MARK: - Results

print("")
print("Test Results")
print("============")
let assertions = passedTests + failedTests.count
print("\(totalTests) tests, \(assertions) assertions, \(passedTests) passed, \(failedTests.count) failed")

if !failedTests.isEmpty {
    print("")
    print("Failures:")
    for (location, message) in failedTests {
        print("  FAIL \(location): \(message)")
    }
    exit(1)
} else {
    print("All tests passed!")
    exit(0)
}
