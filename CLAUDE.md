# Woop

Personal iPhone app for one WHOOP 4.0 owner: sleep, recovery and steps from the
official WHOOP API, live heart rate over Bluetooth. Native Swift and SwiftUI,
no server, installed with a free Apple ID. This repository is public.

The design is `docs/superpowers/specs/2026-12-18-woop-core-app-design.md`. Read
it before building anything. It covers part 1 (the core app); parts 2 to 4
(strap alarm, gestures, public release) are outlined at its end and each needs
its own design first.

## Layout

- `WoopCore/` Swift package holding everything that is not a screen.
  - `Sources/WoopCore/Models/` shared types the lanes below agree on.
  - `Sources/WoopCore/WhoopAPI/` WHOOP sign-in and API client.
  - `Sources/WoopCore/Strap/` Bluetooth connection to the strap.
  - `Sources/WoopCore/Store/` what is saved on the phone: plain JSON files,
    not SwiftData, so it can be tested without Xcode.
  - `Sources/WoopCore/Display/` turning numbers into on-screen text.
  - `Tests/WoopCoreTests/` tests, in folders mirroring the sources.
- `App/` SwiftUI screens, one folder per tab.
- `Tools/` scripts run by hand. `swift Tools/AppIcon.swift` redraws the app
  icon into `App/Assets.xcassets`.
- `Config/` build settings. `Local.xcconfig` and `Secrets.xcconfig` are
  gitignored and filled in by the owner.
- `project.yml` XcodeGen definition. `Woop.xcodeproj` and `App/Info.plist` are
  generated and gitignored.

## Commands

- Test the core: `cd WoopCore && swift test` (uses Swift Testing, not XCTest;
  works with only the Command Line Tools installed).
- Regenerate the Xcode project after adding or moving app files: `xcodegen`
- Type-check the screens without Xcode (macOS SDK stands in for iOS). Run
  `swift build` in `WoopCore` first, then from the repository root:
  `swiftc -typecheck -parse-as-library -target arm64-apple-macosx14.0 -swift-version 6 -I WoopCore/.build/out/Products/Debug $(find App -name '*.swift')`
  Without Xcode this always reports "plugin for module 'SwiftUIMacros' not
  found" and "'PreviewsMacros' not found" for `@State` and `#Preview`. Those
  plugins ship only with Xcode. Any other error is real.

Building or running the iOS app needs full Xcode. Check with
`xcodebuild -version` before assuming it is there. Bluetooth does not exist in
the Simulator, so anything involving the strap can only be confirmed on the
owner's phone, by the owner.

## Parallel work lanes

Several sessions may work at once. Stay inside your lane's folders and build
against the shared types in `Models/`.

| Lane | Owns | Produces |
|------|------|----------|
| API | `WhoopAPI/` and its tests | sign-in, token refresh, fetching, `[DaySummary]` (merged, used by the app through `App/Model/WhoopSource.swift`) |
| Strap | `Strap/` and its tests | `StrapConnection`: `StrapState`, `StrapPrompt`, a stream of `HeartRateSample` (merged, held by `App/Model/AppModel.swift`; the Simulator gets `StrapConnection.simulated()`, launch with `-simulatedStrap <scenario>` to see the others, such as `charging`) |
| Store | `Store/` and its tests | saving and loading `DaySummary` and heart rate minutes (built, lives on `main`) |
| Screens | `App/`, `Display/` and its tests | Today, Live, History, Settings |

Shared files (`Models/`, `Package.swift`, `project.yml`, `Config/`, this file,
`README.md`) are touched by one session at a time. Say so before changing one,
and keep the change small.

## Rules

- Never commit secrets, tokens, real health data, an Apple team ID or anything
  that identifies the owner. Test fixtures use made-up numbers. Do not put
  absolute paths from this Mac in committed files.
- Do not read, print or copy the contents of `Config/Secrets.xcconfig`. The
  owner fills it in.
- Part 1 only reads from the strap: the standard Heart Rate service (0x180D)
  and the standard Battery service (0x180F), no writes, no other services.
- When part 2 begins: never send the strap's reboot, power-cycle, trim or
  forget-bonds commands, and do nothing that could disturb the official WHOOP
  app's connection.
- Write code fresh from documented facts. Do not copy from community WHOOP
  reverse-engineering projects; their licences restrict reuse.
- Verify WHOOP API details against https://developer.whoop.com before relying
  on them. The field names in the design came from a summary, not a live
  response.
- A full URL cannot go in an `.xcconfig` file: everything after `//` is a
  comment.
- Push only when the owner asks. Commits use the GitHub no-reply email already
  set in this repository's git config.
