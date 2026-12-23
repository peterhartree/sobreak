import Cocoa
import SwiftUI

// MARK: - Rotation

/// Draws at random without repeating until every option has had a turn, so a
/// favourite doge never shows up twice running while another waits.
struct Rotation {
    private var drawn: [String: [AnyHashable]] = [:]

    mutating func draw<T: Hashable>(_ key: String, from pool: [T]) -> T {
        precondition(!pool.isEmpty, "Rotation pool \(key) is empty")
        let seen = drawn[key] ?? []
        var fresh = pool.filter { !seen.contains(AnyHashable($0)) }
        if fresh.isEmpty {
            let last = seen.last
            drawn[key] = []
            fresh = pool.filter { AnyHashable($0) != last }
            if fresh.isEmpty { fresh = pool }
        }
        let pick = fresh.randomElement()!
        drawn[key, default: []].append(AnyHashable(pick))
        return pick
    }
}

// MARK: - Messages

struct Messages {
    static let firstAlert = [
        "much focus! break time?",
        "wow, solid stretch. your eyes and brain would love a break.",
        "very impressive streak. time to step away?",
        "such dedication! how about a break?",
        "you've been going strong. much work. break time?",
        "legs called. they miss you.",
        "such screen. outside also has pixels. very high res.",
        "brain full. please empty. much stroll.",
        "doge detects thirst. water time?",
        "wow. eyes have looked at 1 thing. try looking at far thing.",
        "tab limit reached (emotionally). break time?",
        "very sit. so long. maybe stand?",
    ]

    /// Hour-specific variants — only valid when elapsed ≈ 60 min.
    static let firstAlertHour = [
        "much focus! you've been at it for an hour. break time?",
        "wow, an hour already! your eyes and brain would love a break.",
        "one hour of solid work. very impressive. time to step away?",
        "such dedication! sixty minutes of focus. how about a break?",
        "you've been going strong for an hour. much work. break time?",
        "one hour! that is seven in doge hours. very break.",
        "sixty minutes. so many. trade five for a stretch?",
        "an hour of work has earned one (1) wander.",
        "hour complete. achievement unlocked: standing up.",
        "3,600-ish seconds. doge counted them all. break?",
    ]

    static let lateNight = [
        "so late. very moon. bed is also a break, fren.",
        "the owls are impressed. doge is not. sleep?",
        "tomorrow you is a better coder. much rest.",
        "stars are out. laptop can be in.",
    ]

    static let festive = [
        "ho ho hold on. break time?",
        "'tis the season to stand up.",
        "doge got you a present. it is a break. wow.",
        "santa paws says: step away from the keyboard.",
    ]

    static func firstAlertPool(elapsedMinutes: Int) -> [String] {
        if abs(elapsedMinutes - 60) <= 5 {
            return firstAlert + firstAlertHour
        }
        return firstAlert
    }

    /// One pool per snooze, in order. Later snoozes use `snoozeEscalationFallback`.
    static let snoozeEscalation = [
        [
            "still going? very determined. break whenever you're ready, fren.",
            "doge is back. as promised. such punctual.",
            "ok but now? break now? how about now?",
        ],
        [
            "such snooze. your future self would appreciate a stretch.",
            "two snoozes. doge is keeping a small list.",
            "the walk is not going to walk itself.",
        ],
        [
            "quite the streak! but seriously, a short break works wonders.",
            "very later. much soon. doge knows these words.",
            "your spine has filed a complaint. doge signed it.",
        ],
        [
            "many snooze. such stubborn. your chair is starting to worry.",
            "the chair has asked for some space.",
            "doge is not angry. doge is a bit angry.",
        ],
        [
            "very committed. wow. five minutes won't undo that.",
            "plot twist: the bug gets solved in the shower.",
            "you are now more chair than human. please rise.",
        ],
    ]

    static func snoozeEscalationFallback(snoozeCount: Int) -> [String] {
        [
            "doge has asked nicely \(snoozeCount) times now. please take break.",
            "\(snoozeCount) snoozes. historians will study this. break?",
            "snooze number \(snoozeCount). doge is telling your mum.",
            "\(snoozeCount) times. wow. even doge sits less than this.",
        ]
    }

    static func snoozePool(snoozeCount: Int) -> [String] {
        snoozeCount <= snoozeEscalation.count
            ? snoozeEscalation[max(snoozeCount, 1) - 1]
            : snoozeEscalationFallback(snoozeCount: snoozeCount)
    }

    // Compact window: these must fit on one line.
    static let graceCountdown = [
        "wrapping up...",
        "good hooman. wow.",
        "much wrap. very up.",
        "save file. find shoes.",
        "last line, then legs.",
    ]

    static let nagMessage = [
        "still here? you said you'd take a break. such betrayal.",
        "wow. much disappoint. doge has been very patient.",
        "doge waited by the door. the whole time.",
        "that was the break? doge has questions.",
        "a promise is a promise. even to a doge.",
        "very typing for someone who is on a break.",
    ]
    static let nagSubtle = "your break is waiting for you."

    static let fiveMoreMinutesMessage = [
        "one more minute...",
        "ok. doge is counting.",
        "a tiny bit more. so final.",
    ]
    /// The first line names a minute, so it goes when the extension isn't one.
    static func extraTimePool(duration: TimeInterval) -> [String] {
        duration == 60 ? fiveMoreMinutesMessage : Array(fiveMoreMinutesMessage.dropFirst())
    }
    static let fiveMoreMinutesSubtitle = "then it's really break time, fren"

    static let pomodoroStarted = [
        "such focus. very productive. wow.",
        "much ambition. let's go.",
        "focus mode: activated. wow.",
        "deep work time. very serious.",
        "locked in. such determination.",
        "go time. much energy.",
        "one task. zero tabs. wow.",
        "doge will guard the door.",
        "brain: engaged. tail: wagging.",
        "to the moon. very thrust.",
        "clickety clack. so output.",
        "squirrels: ignored. for now.",
    ]
}

// MARK: - Doge Images

enum DogeImage: String, CaseIterable {
    // Happy (snoozeCount=0)
    case happy1Tea = "doge-happy-1-tea"
    case happy2Wave = "doge-happy-2-wave"
    case happy3Peek = "doge-happy-3-peek"
    case happy4Dance = "doge-happy-4-dance"
    case happy5Balloon = "doge-happy-5-balloon"
    case happy6Bubbles = "doge-happy-6-bubbles"
    // Nudge (snoozeCount 1-2)
    case nudge1Watch = "doge-nudge-1-watch"
    case nudge2Sign = "doge-nudge-2-sign"
    case nudge3Poke = "doge-nudge-3-poke"
    case nudge4Bell = "doge-nudge-4-bell"
    case nudge5Leash = "doge-nudge-5-leash"
    case nudge6Megaphone = "doge-nudge-6-megaphone"
    // Sassy (snoozeCount 3+)
    case sassy1Crossed = "doge-sassy-1-crossed"
    case sassy2Facepalm = "doge-sassy-2-facepalm"
    case sassy3Flopped = "doge-sassy-3-flopped"
    case sassy4SideEye = "doge-sassy-4-sideeye"
    case sassy5Tantrum = "doge-sassy-5-tantrum"
    case sassy6Melt = "doge-sassy-6-melt"
    // Stretch (grace countdown)
    case stretch1Bow = "doge-stretch-1-bow"
    case stretch2Yoga = "doge-stretch-2-yoga"
    case stretch3Reach = "doge-stretch-3-reach"
    case stretch4Walk = "doge-stretch-4-walk"
    // Focused (pomodoro toast)
    case focused1Headband = "doge-focused-1-headband"
    case focused2Flex = "doge-focused-2-flex"
    case focused3Typing = "doge-focused-3-typing"
    case focused4Rocket = "doge-focused-4-rocket"
    // Occasions, joining the happy doges on a first alert
    case night1Sleepy = "doge-night-1-sleepy"
    case festive1Santa = "doge-festive-1-santa"

    /// Seconds each of the eight frames is held.
    var frameDurations: [Double] {
        switch self {
        case .happy1Tea: return [0.6, 0.6, 0.2, 0.5, 0.9, 0.7, 1.0, 0.7]
        case .happy2Wave: return Array(repeating: 0.15, count: 8)
        case .happy3Peek: return [0.6, 0.35, 0.6, 0.6, 0.2, 1.2, 0.35, 0.25]
        case .nudge1Watch: return [0.35, 0.2, 0.35, 0.2, 0.5, 0.7, 0.2, 0.2]
        case .nudge2Sign: return [0.18, 0.2, 0.45, 0.2, 0.18, 0.2, 0.45, 0.2]
        case .nudge3Poke: return [0.6, 0.12, 0.25, 0.12, 0.25, 0.4, 1.2, 0.3]
        case .sassy1Crossed: return [0.35, 0.2, 0.35, 0.3, 0.7, 0.3, 0.7, 0.2]
        case .sassy2Facepalm: return [0.8, 0.18, 0.7, 0.5, 0.9, 0.3, 0.3, 0.7]
        case .sassy3Flopped: return [1.0, 0.6, 0.6, 1.0, 0.25, 0.4, 0.35, 0.7]
        case .stretch1Bow: return [0.5, 0.2, 0.5, 0.9, 0.2, 0.2, 0.4, 0.4]
        case .stretch2Yoga: return [1.0, 0.25, 0.3, 0.18, 0.35, 0.25, 0.4, 1.0]
        case .focused1Headband: return [0.25, 0.14, 0.22, 0.12, 0.14, 0.22, 0.14, 0.4]
        case .focused2Flex: return [0.25, 0.14, 0.25, 0.4, 0.35, 0.35, 0.4, 0.3]
        case .happy4Dance: return Array(repeating: 0.21, count: 8)
        case .happy5Balloon: return [0.22, 0.24, 0.34, 0.24, 0.22, 0.24, 0.34, 0.24]
        case .happy6Bubbles: return [0.7, 0.35, 0.3, 0.3, 0.55, 0.8, 0.3, 1.0]
        case .nudge4Bell: return [0.15, 0.1, 0.15, 0.1, 0.15, 0.1, 0.15, 0.9]
        case .nudge5Leash: return [0.9, 0.12, 0.16, 0.5, 0.28, 0.4, 0.2, 0.2]
        case .nudge6Megaphone: return [0.4, 0.3, 0.16, 0.3, 0.16, 0.35, 1.1, 0.16]
        case .sassy4SideEye: return [0.9, 0.18, 0.7, 0.6, 1.3, 0.16, 0.9, 0.18]
        case .sassy5Tantrum: return Array(repeating: 0.14, count: 8)
        case .sassy6Melt: return [1.0, 0.3, 0.26, 0.26, 1.0, 0.2, 0.4, 0.3]
        case .stretch3Reach: return [0.4, 0.18, 0.2, 0.8, 0.55, 0.22, 0.55, 0.3]
        case .stretch4Walk: return Array(repeating: 0.13, count: 8)
        case .focused3Typing: return [0.12, 0.12, 0.12, 0.12, 0.12, 0.5, 0.12, 0.12]
        case .focused4Rocket: return Array(repeating: 0.11, count: 8)
        case .night1Sleepy: return [0.8, 0.5, 0.5, 0.8, 0.6, 0.9, 0.6, 1.0]
        case .festive1Santa: return [0.2, 0.12, 0.2, 0.14, 0.2, 0.12, 0.2, 0.14]
        }
    }

    /// The frame shown alone when Reduce Motion is on.
    var posterFrame: Int {
        switch self {
        case .happy6Bubbles, .night1Sleepy, .happy3Peek: return 5
        case .sassy2Facepalm, .stretch1Bow, .focused1Headband, .focused2Flex, .nudge2Sign: return 2
        case .sassy4SideEye: return 4
        case .stretch3Reach, .nudge6Megaphone: return 3
        case .nudge5Leash: return 2
        default: return 0
        }
    }

    /// Doges in mid-air bob; the rest breathe, with their feet planted.
    var isAirborne: Bool { self == .happy5Balloon || self == .focused4Rocket }

    static let sheetColumns = 4
    static let sheetRows = 2

    func loadFrames() -> [NSImage] {
        guard let sheet = Self.load(rawValue + "-sheet")?
            .cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        let width = sheet.width / Self.sheetColumns
        let height = sheet.height / Self.sheetRows
        return (0..<Self.sheetColumns * Self.sheetRows).compactMap { index in
            let cell = CGRect(
                x: index % Self.sheetColumns * width,
                y: index / Self.sheetColumns * height,
                width: width,
                height: height
            )
            return sheet.cropping(to: cell).map { NSImage(cgImage: $0, size: NSSize(width: width, height: height)) }
        }
    }

    private static func load(_ name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "webp", subdirectory: "images") {
            return NSImage(contentsOf: url)
        }
        // Fallback: check relative to executable
        let contents = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
        return NSImage(contentsOf: contents.appendingPathComponent("Resources/images/\(name).webp"))
    }

    /// The entrance animation style for this doge image
    enum EntranceAnimation {
        case bounce    // happy
        case slide     // nudge
        case dramatic  // sassy/nag
        case wiggle    // stretch
        case rise      // balloon
        case fly       // rocket
    }

    var entranceAnimation: EntranceAnimation {
        switch self {
        case .happy5Balloon: return .rise
        case .focused4Rocket: return .fly
        case _ where Self.nudgeImages.contains(self): return .slide
        case _ where Self.sassyImages.contains(self): return .dramatic
        case _ where Self.stretchImages.contains(self): return .wiggle
        default: return .bounce
        }
    }

    /// Lines written for this particular picture.
    var captions: [String] {
        switch self {
        case .happy1Tea: return ["kettle's on. very tea. such break."]
        case .happy2Wave: return ["hello! doge is here about the break."]
        case .happy3Peek: return ["psst. is now a good time? it is break time."]
        case .happy4Dance: return ["the break dance. get it. wow."]
        case .happy5Balloon: return ["up, up and away from the desk."]
        case .happy6Bubbles: return ["pop! that was the sound of your break starting."]
        case .nudge1Watch: return ["doge checked the watch. twice. it says break."]
        case .nudge2Sign: return ["please see sign."]
        case .nudge3Poke: return ["tap tap. hello in there? it is doge."]
        case .nudge4Bell: return ["ding ding. round over. return to your corner."]
        case .nudge5Leash: return ["walkies? doge brought the leash and everything."]
        case .nudge6Megaphone: return ["BORK. this is a public service announcement."]
        case .sassy1Crossed: return ["doge will wait. doge has nowhere else to be."]
        case .sassy2Facepalm: return ["doge is not mad. just very disappoint."]
        case .sassy3Flopped: return ["doge cannot go on. please go outside for both of us."]
        case .sassy4SideEye: return ["hmm. \"just finishing something\". hmm."]
        case .sassy5Tantrum: return ["no more snooze! doge wants break NOW!"]
        case .sassy6Melt: return ["doge has waited so long that doge is now liquid."]
        default: return []
        }
    }

    /// Classic doge mutterings that pop up around the picture.
    var mutterings: [String] {
        switch self {
        case .happy1Tea: return ["so tea", "much sip", "wow"]
        case .happy4Dance: return ["such moves", "very groove", "wow"]
        case .happy5Balloon: return ["so float", "very up", "wow"]
        case .happy6Bubbles: return ["many bubble", "such pop", "wow"]
        case .nudge1Watch: return ["so o'clock", "very tick", "wow"]
        case .happy2Wave: return ["hi", "such hello", "wow"]
        case .happy3Peek: return ["psst", "so sneak", "wow"]
        case .nudge2Sign: return ["pls read", "such sign", "wow"]
        case .nudge3Poke: return ["tap tap", "so poke", "hello?"]
        case .nudge4Bell: return ["ding", "very ding", "wow"]
        case .nudge5Leash: return ["walk?", "much walk?", "pls"]
        case .nudge6Megaphone: return ["BORK", "so loud", "wow"]
        case .sassy1Crossed: return ["hmph", "such wait", "very tap"]
        case .sassy2Facepalm: return ["why", "much sigh", "so snooze"]
        case .sassy4SideEye: return ["such later", "hmm", "very sip"]
        case .sassy5Tantrum: return ["no", "NO", "much no"]
        case .sassy6Melt: return ["so liquid", "help", "very puddle"]
        case .sassy3Flopped: return ["so flop", "very floor", "sigh"]
        case .night1Sleepy: return ["so sleep", "very yawn", "much bed"]
        case .festive1Santa: return ["much merry", "so jolly", "ho ho wow"]
        default: return []
        }
    }

    static let happyImages: [DogeImage] = [.happy1Tea, .happy2Wave, .happy3Peek, .happy4Dance, .happy5Balloon, .happy6Bubbles]
    static let nudgeImages: [DogeImage] = [.nudge1Watch, .nudge2Sign, .nudge3Poke, .nudge4Bell, .nudge5Leash, .nudge6Megaphone]
    static let sassyImages: [DogeImage] = [.sassy1Crossed, .sassy2Facepalm, .sassy3Flopped, .sassy4SideEye, .sassy5Tantrum, .sassy6Melt]
    static let stretchImages: [DogeImage] = [.stretch1Bow, .stretch2Yoga, .stretch3Reach, .stretch4Walk]
    static let focusedImages: [DogeImage] = [.focused1Headband, .focused2Flex, .focused3Typing, .focused4Rocket]
    static let nagImages: [DogeImage] = [.sassy3Flopped, .sassy1Crossed, .sassy4SideEye, .sassy5Tantrum, .sassy6Melt]

    static func alertPool(snoozeCount: Int, date: Date = Date(), calendar: Calendar = .current) -> [DogeImage] {
        if snoozeCount > 2 { return sassyImages }
        if snoozeCount > 0 { return nudgeImages }
        if isLateNight(date, calendar) { return [.night1Sleepy] + happyImages }
        if calendar.component(.month, from: date) == 12 { return [.festive1Santa] + happyImages }
        return happyImages
    }

    static func isLateNight(_ date: Date, _ calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= 22 || hour < 5
    }
}

// MARK: - Doge Picker

/// Chooses a doge and something for it to say.
struct DogePicker {
    struct Pick {
        let doge: DogeImage
        let message: String
    }

    private var rotation = Rotation()

    mutating func alert(snoozeCount: Int, elapsedMinutes: Int, date: Date = Date(), calendar: Calendar = .current) -> Pick {
        let pool = DogeImage.alertPool(snoozeCount: snoozeCount, date: date, calendar: calendar)
        let doge = rotation.draw(snoozeCount == 0 ? "happy" : snoozeCount <= 2 ? "nudge" : "sassy", from: pool)
        let lines: [String]
        switch doge {
        case .night1Sleepy: lines = Messages.lateNight
        case .festive1Santa: lines = Messages.festive
        default:
            lines = snoozeCount == 0
                ? Messages.firstAlertPool(elapsedMinutes: elapsedMinutes)
                : Messages.snoozePool(snoozeCount: snoozeCount)
        }
        return Pick(doge: doge, message: line(for: doge, key: "alert-\(min(snoozeCount, 6))", general: lines))
    }

    mutating func nag() -> Pick {
        let doge = rotation.draw("nag", from: DogeImage.nagImages)
        return Pick(doge: doge, message: rotation.draw("nag-line", from: Messages.nagMessage))
    }

    mutating func grace() -> Pick {
        let doge = rotation.draw("stretch", from: DogeImage.stretchImages)
        return Pick(doge: doge, message: rotation.draw("grace", from: Messages.graceCountdown))
    }

    mutating func extraTime(duration: TimeInterval) -> Pick {
        let doge = rotation.draw("stretch", from: DogeImage.stretchImages)
        return Pick(doge: doge, message: rotation.draw("extra", from: Messages.extraTimePool(duration: duration)))
    }

    mutating func focus() -> Pick {
        let doge = rotation.draw("focused", from: DogeImage.focusedImages)
        return Pick(doge: doge, message: rotation.draw("focus-line", from: Messages.pomodoroStarted))
    }

    /// Half the time a doge with its own caption uses it; otherwise it says
    /// something from the general pool.
    private mutating func line(for doge: DogeImage, key: String, general: [String]) -> String {
        if !doge.captions.isEmpty && Bool.random() {
            return rotation.draw("caption-\(doge.rawValue)", from: doge.captions)
        }
        return rotation.draw(key, from: general)
    }
}

// MARK: - Doge Stage

/// A doge with its entrance, idle movement, ground shadow and mutterings.
/// Clicking it earns a hop and some hearts.
struct DogeStageView: View {
    let doge: DogeImage
    let frames: [NSImage]
    let size: CGFloat
    var showsMutterings = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var entered = false
    @State private var idling = false
    @State private var hop: CGFloat = 0
    @State private var isHovered = false
    @State private var bursts: [Burst] = []
    @State private var pats = 0

    struct Burst: Identifiable {
        let id: Int
        let start: Date
    }

    var body: some View {
        ZStack {
            if !doge.isAirborne {
                Ellipse()
                    .fill(Palette.suiInk.opacity(0.13))
                    .frame(width: size * 0.46 * (1 - hop * 0.25), height: size * 0.055)
                    .blur(radius: size * 0.018)
                    .offset(y: size * 0.435)
                    .opacity(entered ? 1 : 0)
            }

            // A button so the window's drag-anywhere background leaves clicks alone.
            Button(action: pat) {
                DogeSpriteView(doge: doge, frames: frames)
                    .frame(width: size, height: size)
                    .scaleEffect(x: 1 - breath * 0.4, y: 1 + breath, anchor: .bottom)
                    .offset(y: doge.isAirborne && idling ? -5 : 0)
                    .scaleEffect(isHovered ? 1.03 : 1, anchor: .bottom)
                    .offset(y: -hop * size * 0.1)
                    .modifier(EntranceModifier(animation: doge.entranceAnimation, entered: entered))
                    .contentShape(Rectangle().inset(by: size * 0.12))
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityLabel("Pat the doge")
            .accessibilityHidden(reduceMotion)
            .allowsHitTesting(!reduceMotion)
            .onHover { hovering in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { isHovered = hovering }
            }

            if doge == .night1Sleepy && !reduceMotion {
                SnoreView(size: size)
            }

            if showsMutterings {
                MutteringsView(words: doge.mutterings, size: size)
            }

            ForEach(bursts) { burst in
                HeartBurstView(start: burst.start, seed: burst.id, size: size)
            }
        }
        .frame(width: size, height: size)
        .onAppear(perform: enter)
    }

    private var breath: CGFloat { !doge.isAirborne && idling ? 0.018 : 0 }

    private func enter() {
        guard !reduceMotion else {
            entered = true
            return
        }
        withAnimation(doge.entranceAnimation.spring) { entered = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) { idling = true }
        }
    }

    private func pat() {
        guard !reduceMotion else { return }
        pats += 1
        let burst = Burst(id: pats, start: Date())
        bursts.append(burst)
        withAnimation(.spring(response: 0.2, dampingFraction: 0.7)) { hop = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { hop = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + HeartBurstView.duration) {
            bursts.removeAll { $0.id == burst.id }
        }
    }
}

/// Plays the frames of a doge, or shows its poster frame with Reduce Motion on.
struct DogeSpriteView: View {
    let doge: DogeImage
    let frames: [NSImage]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame = 0

    var body: some View {
        if !frames.isEmpty {
            Image(nsImage: frames[min(reduceMotion ? doge.posterFrame : frame, frames.count - 1)])
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .task(id: doge) {
                    frame = 0
                    let durations = doge.frameDurations
                    guard !reduceMotion, frames.count > 1 else { return }
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: UInt64(durations[frame % durations.count] * 1_000_000_000))
                        if Task.isCancelled { return }
                        frame = (frame + 1) % frames.count
                    }
                }
        }
    }
}

extension DogeImage.EntranceAnimation {
    var spring: Animation {
        switch self {
        case .bounce, .wiggle: return .spring(response: 0.5, dampingFraction: 0.6)
        case .slide: return .spring(response: 0.5, dampingFraction: 0.7)
        case .dramatic: return .spring(response: 0.7, dampingFraction: 0.65)
        case .rise: return .spring(response: 1.1, dampingFraction: 0.8)
        case .fly: return .spring(response: 0.6, dampingFraction: 0.7)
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
        case .rise:
            content
                .offset(y: entered ? 0 : 90)
                .rotationEffect(.degrees(entered ? 0 : -6))
                .opacity(entered ? 1 : 0)
        case .fly:
            content
                .offset(x: entered ? 0 : -50, y: entered ? 0 : 40)
                .scaleEffect(entered ? 1.0 : 0.6)
                .opacity(entered ? 1 : 0)
        }
    }
}

// MARK: - Mutterings

/// The classic scattered words, popping in one at a time. Decorative only.
struct MutteringsView: View {
    let words: [String]
    let size: CGFloat

    private struct Slot {
        let x: CGFloat, y: CGFloat, tilt: Double, color: Color
    }

    private static let slots = [
        Slot(x: -0.72, y: -0.24, tilt: -9, color: Palette.suiPink),
        Slot(x: 0.74, y: -0.32, tilt: 8, color: Palette.suiCyan),
        Slot(x: 0.76, y: 0.16, tilt: -6, color: Palette.suiPurple),
    ]

    var body: some View {
        ZStack {
            ForEach(Array(zip(words, Self.slots).enumerated()), id: \.offset) { index, pair in
                MutteringView(text: pair.0, color: pair.1.color, tilt: pair.1.tilt, delay: 0.9 + Double(index) * 0.55)
                    .offset(x: pair.1.x * size, y: pair.1.y * size)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct MutteringView: View {
    let text: String
    let color: Color
    let tilt: Double
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var drifting = false

    var body: some View {
        Text(text)
            .font(.custom("Comic Sans MS", fixedSize: 15).weight(.bold))
            .foregroundColor(color)
            .fixedSize()
            .rotationEffect(.degrees(tilt + (drifting ? 2.5 : -2.5)))
            .offset(y: drifting ? -3 : 3)
            .scaleEffect(shown ? 1 : 0.3)
            .opacity(shown ? 1 : 0)
            .onAppear {
                guard !reduceMotion else {
                    shown = true
                    return
                }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.55).delay(delay)) { shown = true }
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true).delay(delay)) { drifting = true }
            }
    }
}

// MARK: - Particles

/// Repeatable pseudo-random value in 0..<1, so particles need no stored state.
private func scatter(_ index: Int, _ salt: Int) -> Double {
    let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
    return value - value.rounded(.down)
}

/// Hearts for a patted doge.
struct HeartBurstView: View {
    static let duration = 1.1
    let start: Date
    let seed: Int
    let size: CGFloat

    private static let colors = [Palette.suiPink, Palette.suiOrange, Palette.suiPurple]

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, canvas in
                let progress = min(max(timeline.date.timeIntervalSince(start) / Self.duration, 0), 1)
                for index in 0..<7 {
                    let angle = -Double.pi / 2 + (Double(index) / 6 - 0.5) * 2.2 + (scatter(index, seed) - 0.5) * 0.3
                    let reach = size * (0.42 + 0.22 * scatter(index, seed + 7)) * (1 - pow(1 - progress, 3))
                    let point = CGPoint(
                        x: canvas.width / 2 + cos(angle) * reach,
                        y: canvas.height * 0.48 + sin(angle) * reach
                    )
                    context.opacity = progress < 0.55 ? 1 : (1 - progress) / 0.45
                    context.draw(
                        Text(Image(systemName: "heart.fill"))
                            .font(.system(size: size * (0.06 + 0.05 * scatter(index, seed + 3))))
                            .foregroundColor(Self.colors[index % 3]),
                        at: point
                    )
                }
            }
        }
        .frame(width: size * 1.7, height: size * 1.7)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Zs drifting up from a dozing doge.
private struct SnoreView: View {
    let size: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { context, canvas in
                let time = timeline.date.timeIntervalSinceReferenceDate / 3.6
                for index in 0..<3 {
                    let progress = (time + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                    context.opacity = sin(progress * .pi) * 0.8
                    context.draw(
                        Text("z")
                            .font(.system(size: size * (0.07 + 0.08 * progress), weight: .bold, design: .rounded))
                            .foregroundColor(Palette.suiPurple),
                        at: CGPoint(
                            x: canvas.width * (0.72 + 0.14 * progress) + sin(progress * 7) * 4,
                            y: canvas.height * (0.32 - 0.3 * progress)
                        )
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A light snowfall behind the festive doge.
struct SnowfallView: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { context, canvas in
                let time = timeline.date.timeIntervalSinceReferenceDate
                for index in 0..<34 {
                    let speed = 0.05 + 0.05 * scatter(index, 1)
                    let fall = (scatter(index, 2) + time * speed).truncatingRemainder(dividingBy: 1)
                    let sway = sin(time * 0.7 + Double(index)) * 8
                    let radius = 1.6 + 2.4 * scatter(index, 3)
                    let flake = CGRect(
                        x: scatter(index, 4) * canvas.width + sway,
                        y: fall * (canvas.height + 12) - 6,
                        width: radius * 2,
                        height: radius * 2
                    )
                    context.fill(Path(ellipseIn: flake), with: .color(Color(red: 0.62, green: 0.80, blue: 0.88).opacity(0.5)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One pop of confetti, for choosing the break.
struct ConfettiView: View {
    private static let duration = 1.8
    private static let colors = [Palette.suiPink, Palette.suiYellow, Palette.suiCyan, Palette.suiPurple, Palette.suiOrange]
    @State private var start = Date()
    @State private var finished = false

    var body: some View {
        Group {
            if !finished {
                TimelineView(.animation) { timeline in
                    Canvas { context, canvas in
                        let time = max(timeline.date.timeIntervalSince(start), 0)
                        context.opacity = min(1, max(0, (Self.duration - time) / 0.5))
                        for index in 0..<36 {
                            let angle = -Double.pi * (0.08 + 0.55 * scatter(index, 1))
                            let speed = 110 + 190 * scatter(index, 2)
                            var piece = context
                            piece.translateBy(
                                x: 52 + cos(angle) * speed * time,
                                y: canvas.height * 0.7 + sin(angle) * speed * time + 170 * time * time
                            )
                            piece.rotate(by: .radians(time * 9 * (scatter(index, 3) - 0.5)))
                            piece.fill(
                                Path(roundedRect: CGRect(x: -3, y: -2, width: 6, height: 4), cornerRadius: 1),
                                with: .color(Self.colors[index % Self.colors.count])
                            )
                        }
                    }
                }
            }
        }
        .onAppear {
            start = Date()
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration) { finished = true }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
