# So Break

A menu bar break reminder for macOS. Nudges you to take a break after an hour of continuous work, with escalating persistence if you keep snoozing.

<p align="center">
  <img src="Resources/demo.webp" width="400" alt="So Break reminder: an animated doge holding a leash asks for a walk">
</p>

## Features

- **Hourly reminders** — after 60 minutes of screen time, a friendly doge appears suggesting a break
- **28 animated doges** — each a little eight-frame loop, with a sleepy one after 10pm and a festive one in December. Nothing repeats until every doge in the mood has had a turn. Click the doge to pat it
- **Snooze** — dismiss with a snooze that shortens each time: 10, 5, then 3 minutes, then 1 minute; messages escalate the longer you go
- **Snoozing gets harder** — every snooze or extra minute counts towards the same total. The button's unlock countdown doubles each time (5, 10, 20, 40 seconds, up to 3 minutes), and from the fourth you also have to type a random code backwards, starting at 10 characters and growing to 20. Only a real break or an emergency pause resets it
- **Grace period** — "Take a break" starts a 2-minute countdown to wrap up, then prompts you to lock your screen
- **Media-aware** — defers alerts while you're on a call (detected by microphone, camera or WebRTC use, so background-tab calls count) or watching something (video deferral capped at 3 hours past the deadline; calls are never interrupted)
- **Focus timers** — start a short, long or custom-length focus timer from the menu bar or with Cmd+Option+T; a focus timer can bring a break forward but never push it back
- **Screen lock detection** — the timer resets automatically after the screen has been locked for a few minutes
- **Configurable timings** — adjust session length, warnings, snoozes, wrap-up time, media deferral, sounds, and focus timer presets from Settings
- **Hard to dodge** — break state survives quitting, killing, and relaunching the app; there is no Quit menu item. Pausing (up to 3 hours) and any settings change that weakens enforcement require typing a sequence of random words accurately first

## Install

```bash
brew install --cask peterhartree/sobreak/sobreak
```

Or build from source:

```bash
git clone https://github.com/peterhartree/sobreak.git
cd sobreak
./setup-signing-identity.sh  # once per development Mac
./build.sh
open build/SoBreak.app
```

The setup command creates a dedicated local code-signing identity in the login
keychain. This keeps macOS privacy permissions attached to So Break across
rebuilds. Without it, development builds use an ad-hoc signature and macOS may
ask for privacy permissions again after code changes. Public
releases require the stable identity and will refuse to build without it.

## Update

```bash
brew upgrade --cask sobreak
```

## Requirements

macOS 13.0 or later.

## How it works

So Break lives in your menu bar. The icon changes to show your current state:

- **●** — working normally
- **5m** (orange) — five minutes until break reminder
- **●** (red) — break is overdue
- **2:00** (cyan) — grace period countdown

The app resets its timer once your screen has been locked for a few minutes, so taking a break is as simple as locking up and walking away. Press Enter on a break reminder to lock the screen.

## Development

- `./build.sh` — release build; `./build.sh --debug` — 5-second work timer and short caps for testing (Cmd+Option+D debug preview exists in debug builds only)
- Tests: `swift Tests/SoBreakTests.swift`, and `swiftc -D TESTING -parse-as-library -target "$(uname -m)-apple-macosx13.0" -framework Cocoa -framework SwiftUI -framework Combine -framework IOKit -framework CoreAudio Sources/SoBreak.swift Sources/Doge.swift Tests/SettingsBehaviorTests.swift -o /tmp/settings-tests && /tmp/settings-tests`

## Note

The app is not Developer ID-signed or notarised. On first launch, right-click the app and choose "Open", or run:

```bash
xattr -cr /Applications/SoBreak.app
```

Ad-hoc development rebuilds may also cause macOS to ask for privacy permissions again. Run `./setup-signing-identity.sh` to preserve permissions across builds on a development Mac.

## Licence

MIT
