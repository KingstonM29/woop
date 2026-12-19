# Woop

A personal iPhone app for a WHOOP 4.0. It shows your sleep, recovery, steps and
live heart rate in an app you own and can extend.

Not affiliated with or endorsed by WHOOP. Early work in progress: the app
opens to three placeholder screens and nothing is connected yet.

## What it does (planned)

- **Today:** recovery, sleep stages (REM, deep, light, awake), steps, resting
  heart rate and HRV, from the official WHOOP API.
- **Live:** heart rate straight from the strap over Bluetooth, with today's
  average, lowest and highest, heart rate zones, and the strap's battery
  level.
- **History:** the last 30 days as trends.

Later, as experiments: a strap alarm and wrist gestures.

The full design is in
[docs/superpowers/specs/2026-12-18-woop-core-app-design.md](docs/superpowers/specs/2026-12-18-woop-core-app-design.md).

## What you need

- A WHOOP 4.0 with an active membership, and the WHOOP app.
- A Mac with Xcode, and an iPhone on iOS 17 or later.
- An Apple ID. A free one works, but the app then has to be reinstalled from
  your Mac every 7 days.
- Your own WHOOP developer app from <https://developer.whoop.com>. Keys are
  never shared through this repository.

## Setup

1. Install Xcode from the Mac App Store and open it once.
2. Install XcodeGen: `brew install xcodegen`
3. Copy the two example settings files and fill them in:
   - `Config/Local.example.xcconfig` to `Config/Local.xcconfig`
   - `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig`
4. Run `xcodegen` in this folder, then open `Woop.xcodeproj`.
5. Plug in your iPhone, pick it as the run destination, and press Run.
6. In the WHOOP app, switch on Broadcast Heart Rate in the device settings.

## Working on the code

Logic lives in the `WoopCore` Swift package and can be built and tested without
Xcode or a phone:

```bash
cd WoopCore && swift test
```

Screens live in `App/`. The Xcode project is generated from `project.yml` and
is not committed.

## Your data

Health data, WHOOP sign-in tokens and developer keys stay on your phone or in
gitignored files. None of it belongs in this repository.
