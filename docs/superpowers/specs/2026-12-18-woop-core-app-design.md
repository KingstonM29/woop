# Woop core app: design

Date: 2026-12-18
Status: draft. The owner asked to move straight to setup, so this has not had
its review round and the owner has not approved it line by line.
Scope: part 1 of 4 (the core app). Parts 2 to 4 are outlined at the end and each gets its own design later.

## Intent

A personal iPhone app for one person who owns a WHOOP 4.0. It shows their own
sleep, recovery, steps and heart rate in an app they own and can extend, and it
connects to the strap over Bluetooth for live heart rate.

The owner wants their own app rather than only the WHOOP app because they intend
to add things WHOOP does not offer to other apps: a strap alarm they control and
wrist gestures (parts 2 and 3). Part 1 is the foundation those sit on. The owner
has not said more than this about why; the screens below are a proposal they
have seen as a sketch and did not correct.

Setup steps the owner does themselves need to be written out one click at a
time.

## Decided by the owner

- Native iPhone app with Bluetooth. A home-screen web app was rejected because
  web pages on iPhone cannot use Bluetooth.
- Free Apple ID. The app is reinstalled from the Mac every 7 days. No paid
  developer account for now.
- No server. Everything runs on the phone.
- The strap is a WHOOP 4.0.
- Metrics named: sleep including REM, heartbeat, steps.
- The project may later become a public GitHub repository, with none of the
  owner's personal data in it.

## Goals

1. Today screen: latest recovery, sleep stages, steps, resting heart rate, HRV.
2. Live screen: heart rate from the strap, updated about once a second, with a
   chart of the last 5 minutes and a clear connection state.
3. History screen: the last 30 days of sleep, recovery, steps and resting heart
   rate as trends, with a per-day detail view.
4. Works with the Mac off and away from home.
5. The repository is safe to make public at any point: no secrets, no health
   data, no personal identifiers committed.

## Non-goals for part 1

- Alarms of any kind (part 2).
- Writing anything to the strap, or touching its private Bluetooth service
  (part 2).
- Gestures, double-tap, raw motion data (part 3).
- Workouts, strain, Apple Health, widgets, notifications, Apple Watch, iPad
  layouts.
- More than one user, accounts, sync between devices.

## Anti-goals

- Anything that interferes with the official WHOOP app's connection to the
  strap. If that app stops syncing, the WHOOP API stops receiving new data and
  the Today and History screens go stale.
- Any secret, token, health reading or Apple team identifier in git history.
- A design that makes part 2 a rewrite. The Bluetooth layer must be able to take
  on a second service on the same strap later.

## Constraints

Apple, free account:
- Apps signed with a free Apple ID expire after 7 days. App data must survive a
  reinstall over the top (it does, as long as the app is not deleted first).
- No capabilities that need a paid account. In particular no Associated Domains,
  so no universal links; WHOOP sign-in must return through a custom URL scheme.
- Bluetooth does not exist in the iOS Simulator. Anything that needs the strap
  can only be confirmed on the owner's phone, by the owner.
- Xcode is not yet installed on the Mac (only the Command Line Tools). Nothing
  can be built until the owner installs it.

WHOOP API (from developer.whoop.com, read 2026-12-18):
- Base URL `https://api.prod.whoop.com/developer`.
- Auth URL `https://api.prod.whoop.com/oauth/oauth2/auth`, token URL
  `https://api.prod.whoop.com/oauth/oauth2/token`.
- Scopes needed: `read:recovery`, `read:cycles`, `read:sleep`, `offline`.
  `offline` is required to be given a refresh token.
- Redirect URLs must be registered in the WHOOP Developer Dashboard and match
  exactly. The docs give `whoop://example/redirect` as a valid form alongside
  https. They do not say whether other custom schemes are accepted.
- `state` must be eight characters.
- Access tokens are short lived (sample shows 3600 seconds). Refresh needs
  `grant_type=refresh_token`, `refresh_token`, `client_id`, `client_secret`,
  `scope=offline`, form-encoded. Refresh tokens rotate: each refresh returns a
  new refresh token and invalidates the old one. Two refreshes at once means
  the second fails.
- PKCE is not mentioned. Whether the first code-for-token exchange needs the
  client secret is not stated; assume it does.
- Endpoints used: `GET /v2/cycle`, `GET /v2/recovery`,
  `GET /v2/activity/sleep`. Collections take `limit` (max 25), `start`, `end`,
  `nextToken`.
- Limits: 100 requests a minute, 10,000 a day. A new developer app allows up to
  10 WHOOP members, which is fine for one person.
- There is no heart rate time series in the API, only per-cycle and per-workout
  average and max, and resting heart rate on recovery.
- Steps are `step_count` on the cycle itself, beside `score`, not inside it. A
  WHOOP cycle runs from falling asleep to falling asleep again, not midnight
  to midnight: the sleep that starts a cycle belongs to it.

Strap:
- With "Broadcast Heart Rate" switched on in the WHOOP app, a WHOOP 4.0
  advertises the standard Bluetooth Heart Rate service (0x180D) and notifies
  Heart Rate Measurement (0x2A37). With it off, other apps cannot find the
  strap. WHOOP's support pages warn the setting can switch itself off after app
  or firmware updates.

## Approaches

Three ways of getting the data were considered.

1. Official WHOOP API for sleep, recovery and steps, plus standard Bluetooth
   heart rate broadcast for live heart rate. Every metric the owner named, with
   WHOOP's own numbers, through supported routes. Costs: daily numbers appear
   only after the WHOOP app has synced, and the WHOOP app and membership stay
   necessary.
2. Bluetooth only, through the strap's private protocol. No WHOOP cloud, but
   the strap does not hold sleep stages or recovery, so those would have to be
   invented and would not match WHOOP's. Fragile and outside WHOOP's terms.
3. Apple Health as the source. Loses recovery and other WHOOP-specific numbers.

Chosen: 1. It was recommended and the owner went with it. The private protocol
from approach 2 comes back in parts 2 and 3, for things the official routes
cannot do at all (buzzing the strap, gestures), not for health numbers.

Two ways of delivering it were considered: a home-screen web app with a hosted
server, or a native app. The owner chose native because Bluetooth requires it.

## The app as the owner meets it

```
 TODAY                   LIVE                    HISTORY
 ───────────────         ───────────────         ───────────────
 Recovery    68%         ● Connected             Last 30 days
 Sleep     7h 12m
   REM     1h 40m             72                 Sleep    ▂▅▇▅▃▆▇
   Deep    1h 25m             bpm                Recovery ▅▃▆▇▅▂▆
   Light   3h 50m                                Steps    ▃▆▅▇▂▅▆
   Awake      17m        ╱╲╱╲_╱╲╱╲_╱╲            Resting  ▅▅▄▅▆▅▄
 Steps     8,412         last 5 minutes
 Resting HR   54                                 tap a day for
 HRV          61         [ Disconnect ]          its details
```

Three tabs, plus a Settings screen reached from Today.

### First run

1. The app opens on a welcome screen with one button, "Connect WHOOP".
2. That opens WHOOP's own sign-in page in the system sign-in sheet. The owner
   signs in and approves. The app never sees the password.
3. Back in the app, Today loads.
4. The Live tab shows "Find my strap". Tapping it asks for Bluetooth permission
   and scans. If no strap is found within 15 seconds, it explains how to switch
   on Broadcast Heart Rate in the WHOOP app and offers to try again.

### Today

- Shows the most recent cycle, even if WHOOP has not finished scoring it.
- Recovery as a percentage. Sleep total and the four stages. Steps. Resting
  heart rate. HRV in milliseconds.
- "Deep" is WHOOP's slow wave sleep. The sleep total is REM plus deep plus
  light. Naps are not counted in the main sleep figures.
- If WHOOP has not finished scoring (`score_state` is `PENDING_SCORE`), the
  affected rows say "WHOOP is still processing". If `UNSCORABLE`, they show a
  dash.
- Steps are labelled "since you woke", because they follow the WHOOP cycle.
- Refreshes when the app comes to the front and on pull-to-refresh. Shows
  "Updated 9:41" under the title. When offline or on an error it keeps showing
  the last saved numbers with that time.

### Live

- States: Bluetooth off, permission denied, searching, connecting, connected,
  reconnecting. Each has one line saying what to do.
- Connected: large current heart rate, a line chart of the last 5 minutes.
- The app remembers the strap. On later launches it reconnects by itself, and
  it reconnects after the strap goes out of range and comes back.
- It keeps receiving heart rate while the app is in the background. If iOS
  ends the app, heart rate stops until the app is opened again; the screen
  does not promise otherwise.
- "Disconnect" stops the connection and forgets the strap until the owner taps
  "Find my strap" again.

### History

- Four small charts for the last 30 cycles: sleep total, recovery, steps,
  resting heart rate. A missing day is a gap, not a zero.
- Below them, a list of days, newest first. Tapping a day shows that day in the
  same layout as Today.
- A day is a WHOOP cycle, labelled with the local date the owner woke up (the
  end of the cycle's main sleep, never a nap), using the cycle's own timezone
  offset. A cycle starts the evening before, so its start date would usually
  be one day early. If there is no wake time, the label falls back to the
  local date the cycle started. The charts place each day the same way.

### Settings

- WHOOP: connected or not, "Disconnect WHOOP" (revokes access with
  `DELETE /v2/user/access` and deletes saved tokens).
- Strap: name of the remembered strap, "Forget strap".
- "Delete all saved data" clears the local store.

## How it is built

These are the designer's calls unless marked as the owner's.

- Swift and SwiftUI, native iOS. (Owner chose native; Swift is the designer's
  call.) Minimum iOS 17, so SwiftData and Swift Charts are available. Raise it
  if the owner's phone allows and a newer API helps.
- No third-party dependencies in part 1.
- Three parts with narrow edges between them, so each can be tested alone:
  - WHOOP API client: sign-in, token storage and refresh, the three
    collection calls, decoding. Knows nothing about screens.
  - Strap connection: owns the Bluetooth peripheral and its lifecycle, and
    hands out features. Part 1 has one feature, heart rate. Part 2 adds a
    second feature on the strap's private service to the same connection.
    Screens never talk to CoreBluetooth directly.
  - Store: local persistence of cycles, recoveries, sleeps and heart rate
    minutes. Screens read from the store; the API client and strap connection
    write to it.
- A simulated strap and canned WHOOP data, selectable in debug builds, so every
  screen can be exercised in the Simulator without a strap or a WHOOP account.

### WHOOP sign-in without a server

- `ASWebAuthenticationSession` with a custom callback scheme. First choice of
  redirect URL is `woop://oauth/callback`. If the WHOOP dashboard refuses a
  non-`whoop` scheme, use `whoop://woop/callback`; the sign-in session
  intercepts the callback itself, so the official WHOOP app also claiming
  `whoop://` does not matter.
- The client ID and client secret come from an untracked `Secrets.xcconfig`
  that the owner fills in, surfaced to the app through the Info.plist. A
  committed `Secrets.example.xcconfig` shows the shape. The app shows a plain
  "WHOOP key missing, see README" screen if they are empty.
- The secret lives in the app on the owner's phone. WHOOP's guidance says not
  to ship the secret in a mobile app; that guidance is about apps distributed
  to others. The owner was told this and did not object. It is the reason each
  person who builds the project must use their own WHOOP developer app, and
  the README must say so.
- Tokens are stored in the Keychain. All refreshes go through one serialised
  path so two calls can never refresh at once; the new refresh token is saved
  before the new access token is used.
- A 401 triggers one refresh and one retry. If refresh fails, Today shows
  "Reconnect WHOOP" and keeps the saved numbers visible.
- A 429 keeps saved numbers and retries no sooner than a minute later.

### Loading data

- On refresh, fetch cycles, recoveries and sleeps for the last 30 days (two
  pages each at `limit=25`) and upsert by id. Join recovery and sleep to their
  cycle by `cycle_id`.
- Fields used:
  - Cycle: `id`, `start`, `end`, `timezone_offset`, `score_state`,
    `step_count` (on the cycle, not under `score`).
  - Recovery: `cycle_id`, `sleep_id`, `score_state`, `score.recovery_score`,
    `score.resting_heart_rate`, `score.hrv_rmssd_milli`.
  - Sleep: `id`, `cycle_id`, `nap`, `score_state`, `start`, `end` (the wake
    time, taken from the main sleep),
    `score.stage_summary.total_in_bed_time_milli`,
    `total_awake_time_milli`, `total_light_sleep_time_milli`,
    `total_slow_wave_sleep_time_milli`, `total_rem_sleep_time_milli`.
- Field names come from a summary of the API reference. The builder confirms
  them against `developer.whoop.com/api` and a real response before relying on
  them, especially where `step_count` sits.

### Bluetooth

- Scan for peripherals advertising service 0x180D. If more than one is found,
  prefer one whose name starts with "WHOOP"; if still ambiguous, let the owner
  pick from a list.
- Subscribe to 0x2A37 and parse it per the Bluetooth Heart Rate Measurement
  format (flags byte, 8 or 16 bit value, optional RR intervals). RR intervals
  are parsed but not shown in part 1.
- Remember the peripheral's identifier. Reconnect with a pending connection
  request rather than rescanning. Use the `bluetooth-central` background mode
  and CoreBluetooth state restoration.
- Read the standard Battery Level (0x2A19 in service 0x180F) when the strap
  links, and subscribe to it if the strap notifies. Show the percentage only
  while the strap is connected. A strap without the service still works.
- A WHOOP 4.0 offers nothing but the level in that service, so the app does
  not show charging. Guessing it from the level rising was tried and ran
  minutes late in both directions. The real signal is in WHOOP's own service,
  which is part 2's to design.
- Part 1 only reads. It discovers no services other than 0x180D and 0x180F
  and writes nothing to the strap.

### Heart rate storage

- The last 5 minutes are kept in memory at full rate for the chart.
- One row per minute (minimum, average, maximum, sample count) is saved.
  Rows older than 30 days are deleted. Nothing in part 1 displays the saved
  minutes; they are kept so later parts and a later history view have them.

### Ready to be public

- `.gitignore` covers `Secrets.xcconfig`, a `Local.xcconfig` holding the
  development team and bundle identifier, Xcode user data and build output.
- Test fixtures use made-up numbers, never the owner's real responses.
- A README explains what each person needs: a WHOOP 4.0, a Mac with Xcode, a
  free Apple ID, their own WHOOP developer app, and the weekly reinstall.
- Commits use a no-reply email address.
- Code is written fresh from documented facts. Nothing is copied from the
  community reverse-engineering projects, whose licences (PolyForm
  Noncommercial, AGPL) restrict reuse.

## Testing

- Unit tests: heart rate measurement parsing (8 bit, 16 bit, with and without
  RR intervals, malformed input); decoding each API response from fixtures,
  including `PENDING_SCORE`, `UNSCORABLE`, a null `step_count` and a nap;
  joining cycles, recoveries and sleeps; the per-minute heart rate roll-up;
  token refresh (rotation is saved, concurrent callers share one refresh, a
  failed refresh surfaces "reconnect"); 401 and 429 handling.
- Simulator: every screen and every state walked through with the simulated
  strap and canned data.
- On the owner's phone, with a written checklist: sign in to WHOOP; Today
  matches the WHOOP app; find the strap; heart rate matches the WHOOP app
  within a few beats; walk out of range and back and see it reconnect; lock
  the phone for 10 minutes and confirm readings continued; reinstall over the
  top and confirm data and sign-in survive.

## What the owner has to do themselves

Written out step by step in the plan when the time comes:

1. Install Xcode from the Mac App Store and open it once.
2. Add their Apple ID to Xcode.
3. On the iPhone: switch on Developer Mode, and trust the developer profile
   after the first install.
4. Create a WHOOP developer app at developer.whoop.com with the scopes and
   redirect URL above, and paste its client ID and secret into
   `Secrets.xcconfig`. The assistant does not handle these values.
5. Switch on Broadcast Heart Rate in the WHOOP app.
6. Plug the phone in and reinstall once a week.

## Left to the builder

- How the Xcode project is created and laid out, and whether logic lives in a
  local Swift package.
- Naming, file structure, view composition, visual styling within the sketch.
- The exact persistence schema.
- Whether `step_count` and the other field paths match the live API, and
  adjusting if not.
- Which redirect scheme the WHOOP dashboard accepts.
- Whether the code-for-token exchange needs the client secret.

## Open risks

- The WHOOP dashboard may reject every custom redirect scheme. Then sign-in
  cannot finish without a hosted page, which reopens the "no server" decision
  with the owner.
- Broadcast Heart Rate may switch itself off after WHOOP updates. The Live
  screen's "strap not found" help covers this.
- The name "Woop" is close to WHOOP's trademark. Fine for a private app; to be
  settled before the repository is made public.
- The GitHub repository is already public, so everything pushed is visible
  from the first push. The rules under "Ready to be public" apply from day
  one, not from part 4.

## Later parts, each with its own design

2. Strap buzz and strap alarm. Uses the WHOOP 4.0 private service
   (`61080001-8d6d-82b8-614a-1c8cb0f8dcc6`), which community projects have
   partly documented: commands to run a haptic pattern, set, read, run and
   disable a single strap-held alarm. Experimental, may break on a strap
   update, outside WHOOP's terms. Never sends reboot, power-cycle, trim or
   forget-bonds commands. Must not disturb the official app's sync.
3. Gestures. First the strap's built-in double-tap event, then an attempt at
   pinch detection from raw accelerometer and gyroscope data. Pinch is research
   and may not be reliable.
4. Public release. Secret and history audit, naming, licence, README, then
   the owner decides whether the private-protocol parts are published.
