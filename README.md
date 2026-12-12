# So Break

A menu bar break reminder for macOS. Nudges you to take a break after an hour of continuous work, with escalating persistence if you keep snoozing.

<p align="center">
  <img src="Resources/screenshot.jpg" alt="So Break break reminder dialog">
</p>

## Features

- **Hourly reminders** — after 60 minutes of screen time, a friendly doge appears suggesting a break
- **Snooze** — dismiss with a snooze that shortens each time: 10, 5, then 3 minutes, then 1 minute; messages escalate the longer you go
- **Grace period** — "Take a break" starts a 2-minute countdown to wrap up, then prompts you to lock your screen
- **Media-aware** — defers alerts while you're on a call (detected by microphone, camera or WebRTC use, so background-tab calls count) or watching something (video deferral capped at 3 hours past the deadline; calls are never interrupted)
- **Focus timers** — start short or long focused work timers via the menu bar or Cmd+Option+T; a focus timer can bring a break forward but never push it back
- **Screen lock detection** — the timer resets automatically after the screen has been locked for a few minutes
- **Configurable timings** — adjust session length, warnings, snoozes, wrap-up time, media deferral, sounds, and focus timer presets from Settings
- **Experimental WHOOP exercise breaks** — on selected home Wi-Fi networks, use live WHOOP heart rate to complete a short cumulative exercise bout instead of the normal break; enabled by default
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
ask for Bluetooth or Location permission again after code changes. Public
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

The app resets its timer once your screen has been locked for a few minutes, so taking a break is as simple as locking up and walking away.

### Experimental WHOOP setup

1. Enable **HR Broadcast** in the WHOOP app and keep wearing the band.
2. Open So Break Settings, confirm **Offer exercise breaks** is enabled, and leave `EXAMPLEWIFI` in the home-network field.
3. Select **Check setup** and allow Bluetooth and Location access. Location is required by macOS to read the current connected Wi-Fi name.
4. Wait for the current network and live BPM to appear, then save the settings.

Break alerts show **Start exercise break** on any network. Selecting it starts a two-minute countdown with a **Start exercise now** action; WHOOP connects when the countdown ends or that action is selected. **Force exercise breaks when at home** removes the ordinary **Take a break** action whenever the Mac is on a listed home Wi-Fi network (and a WHOOP is bound); off those networks, or when the network cannot be read, both actions appear as usual. The default bout completes on either tier: 60 cumulative seconds at or above 100 BPM (fast track), or 180 cumulative seconds at or above 75 BPM (steady—light movement such as dancing). Time above 100 BPM credits both tiers. Up to three bouts per local day. After 15 minutes, the session pauses and disconnects WHOOP while keeping earned progress in memory; the modal offers to resume, start a new work session or lock the screen. Completion plays a victory sound and leaves a success modal on screen through lock and wake. **Lock screen** and **Start new work session** both reset the work timer; the first action also locks the Mac. Ending or closing an exercise returns to the same normal break without credit.

HR Broadcast uses additional radio activity and may reduce WHOOP battery life. So Break limits its connection to eligible alert checks and active exercise sessions, and disconnects afterwards.

So Break stores the configured network allow-list, the bound Bluetooth identifier and the daily completed-bout count. Each completed exercise also adds an import-friendly summary to `~/Library/Application Support/SoBreak/exercise-history.json`, including its start and completion time, duration, time-weighted average BPM, sample coverage, completion tier and credited duration for both tiers. Raw heart-rate samples are discarded when the session ends. So Break does not store the observed current Wi-Fi name or nearby networks.

## Development

- `./build.sh` — release build; `./build.sh --debug` — 5-second work timer and short caps for testing (Cmd+Option+D debug preview exists in debug builds only)
- Tests: `swift Tests/SoBreakTests.swift`, and `swiftc -D TESTING -parse-as-library -target "$(uname -m)-apple-macosx13.0" -framework Cocoa -framework SwiftUI -framework Combine -framework IOKit -framework CoreBluetooth -framework CoreWLAN -framework CoreLocation -framework CoreAudio Sources/WhoopExercise.swift Sources/SoBreak.swift Tests/SettingsBehaviorTests.swift -o /tmp/settings-tests && /tmp/settings-tests`

## Note

The app is not Developer ID-signed or notarised. On first launch, right-click the app and choose "Open", or run:

```bash
xattr -cr /Applications/SoBreak.app
```

Ad-hoc development rebuilds may also cause macOS to ask for Bluetooth or Location permission again. Run `./setup-signing-identity.sh` to preserve permissions across builds on a development Mac.

## Licence

MIT
