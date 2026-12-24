# Stage Screen

iPhone and iPad stage timer: the clock fills the device with the controls over it, and a connected
display shows only the clock. The App Store name is **Stage Screen**; the repository, target,
module and bundle id (`dev.bence.stagetimer`, App Store Connect app 6815752916) still say Stage
Timer, and the bundle id can never change. SwiftUI on UIKit scenes, Swift 6 mode, iOS 17+, one
dependency (PostHog).

It is a small free tool for somebody running a room whose real job is something else. About half of
its use is without a second display. NOTES.md has what the design holds to and why.

README.md describes how external displays reach the app; read it before touching the scene code.

## Commands

Everything goes through the Makefile, so the laptop and CI run the same commands.

- `make test`: generate the project, build Debug for a simulator, run `Tests/` inside the app.
  `SIM="iPhone 18 Pro"` (or a UDID) picks the simulator; two runs on one simulator collide.
- `make core`: `swift test`, for the SwiftPM package at the root (`Sources/Core`, `Tests/Core`).
  No simulator, a few seconds, and it runs on Linux: a cloud session can run it before pushing.
- `make build`: Release build for a device, unsigned. It compiles what an archive would.
- `make archive`, `make upload`: the signed archive and the App Store Connect upload. Mac only.
- `make version`: the version and build that `project.yml` would upload next.

**A cloud session has no Xcode and cannot compile the app.** CI is where a change is first
compiled: push, open the pull request, and read the `CI` checks before merging. A green `core`
job alone says nothing about the app. Say so in the PR if something merged without a green `app`.

## Where the code lives

- `Sources/Core/`: the timer, with nothing of iOS in it. `TimerState` is the timer as a value
  (every question and every change takes `now`), `SavedState` is what a relaunch gets back,
  `TimerModel` is the observable object the views bind to. Root `Package.swift` builds this folder
  alone.
- `Sources/Clock/`: what a clock looks like, on every screen. `Digits` is the time as a shape,
  `Clock.swift` has the colours of a moment (`Look`), what it stands on (`Backdrop`), the time and
  the message (`Readout`) and a whole display of them (`RoomView`). `Palette.swift` has the colours
  and the few animations.
- `Sources/Controls/`: the operator's side. `ControlView` lays it out, `TopBar.swift` and
  `Deck.swift` are over and under the clock, `Sheets.swift` is what they put up, `Keys.swift` is
  the one key style.
- `Sources/App/`: the app delegate, the scenes, `Analytics`, `LockKeepalive`. `AppDelegate.swift`
  builds `TimerModel.shared` with the real store, PostHog and the keepalive.
- `Tests/Core/`: the timer's behaviour, on a clock the test moves by hand. `Tests/App/`: what only
  the built app can answer (Info.plist wiring, the digits' outlines), and the pictures.

## CI

`.github/workflows/ci.yml` runs on every pull request and every push to main:

- `app`, on GitHub's `xcode-27` image: `make test`, then `make build`. The repository variable
  `IOS_RUNS_ON` (JSON) points it at another image.
- `core`, on Linux in the `swift:6.4` container: `swift test`.

**The repository is public** (since 2026-11-26; private, the `app` job billed at about ten times
the Linux rate and ran the account out of minutes). CI minutes are free now. A change that touches
only `**.md` still starts no run and a newer push still cancels the run before it.

- **Everything here is read by strangers**: code, commit messages, pull requests, CI logs and the
  `screenshots` artifact. No credential, private hostname or other person's details in any of them.
  Secret scanning with push protection is on.
- **No self-hosted runner on this repository, and no `pull_request_target`.** A pull request from a
  fork runs its own copy of the workflow files: with no secrets and a read-only token that is
  harmless on GitHub's runners, and it is code from a stranger on the owner's Mac on a self-hosted
  one. `IOS_RUNS_ON` stays a GitHub image. Workflow runs for outside contributors wait for the
  owner's approval (Settings, Actions); don't loosen that.
- **Only the owner can upload.** The TestFlight release is `workflow_dispatch`, which needs write
  access, and the signing secrets never reach a fork's run. Don't give the release a trigger that
  an outsider can cause (a comment, a label, a fork's pull request).

**CI is also where the app is first seen.** `Tests/App/ScreenshotTests.swift` draws the real views
in the states a talk goes through into `build/screenshots/` during `make test`, and the `app` job
uploads the folder as the `screenshots` artifact. Nothing is compared; look at them after a change
to a view, and add a shot for a new state.

**A change that animates is filmed, and the film is read before it ships.** The same tests make one
change on a mounted view and keep the frames while it settles, in `build/screenshots/motion/<name>/`
(file names are milliseconds since the change; `Motion` is slowed 4 or 8 times meanwhile). Build
1.2 (9) went to TestFlight on stills alone, and the owner found three animation glitches in ten
minutes, each between two stills that looked right. An animation that does not come from `Motion`
is not slowed and is over in two frames. Still unseen: what a finger adds, what the system animates
at its own pace, and haptics.

**Liquid Glass is only drawn truly on the simulator's own screen**, because it is made from what is
behind it there. So `picture` moves a view across that screen and keeps a piece from each drawing,
and a still is of a stopped clock (`stopped`), or its pieces would show different times. A device
with `glass` off is drawn in one go: the display, which has none, and every film, whose glass is
therefore not to be judged.

CI cannot see a real external display, AirPlay, Stage Manager, the lock button or a device asleep.
A change to the scene code or `LockKeepalive`, or to what happens across a sleep, is unverified
until someone runs it on hardware, whatever CI says.

## Traps

- **`StageTimer.xcodeproj` and `Sources/Info.plist` are generated** by `xcodegen generate` from
  `project.yml`, and gitignored. Info.plist keys, build settings, versions and the package pin are
  edited in `project.yml` and nowhere else. A new file under `Sources/`, `Resources/` or `Tests/`
  needs no project edit, only a `make gen` before Xcode sees it.
- **It needs the iOS 27 SDK**, so Xcode 27: `ControlSceneDelegate` registers a
  `UISceneAccessory`, and an app built with that SDK gets no external-display scene without it.
  `scripts/select-xcode.sh` refuses an older Xcode in CI.
- **The tests run inside the app**, so `AppDelegate` runs first and would start PostHog with the
  real key. `make test` passes `POSTHOG_API_KEY=`, which leaves the SDK unstarted. Keep that on
  any new test command; a test run must not report a simulator as a user.
- **Every other build sends analytics, local Debug builds included.** The key is in `project.yml`
  on purpose. The PostHog project is shared with Line Bites; events carry `app=stage-timer`.
- **`Sources/Core` imports only Foundation and Observation.** One `import UIKit` or `SwiftUI` there
  and the `core` job stops compiling. Whatever the timer needs from outside comes in through
  `TimerModel.Dependencies`; tests build their own `TimerModel`, never `.shared`.
- **Every change to the timer's state goes through `TimerModel.update`.** It saves, moves `phase` on
  and reschedules the wake task; a property written around it is not saved and can leave a
  countdown that never notices it ended.
- **The time is read from `model.reading`, never from the date a `TimelineView` hands over.** A tick
  is only the reason to draw again. A tester's iPad on 1.2 (12) showed a run that stood still for
  as long as the iPad slept (2026-12-10); the timer counts on the wall clock and cannot lose a
  sleep, so the stale time can only have reached the screen through that date. Never reproduced,
  and whether 1.2 (13) cured it on the iPad is not known (NOTES.md). `resync` also starts the
  tickers over (`tickingSince`).
- **A run that is counting cannot be thrown away, and `TimerModel` is where that is kept.** `reset`
  refuses until the run is paused or past zero, `mode` and `duration` until it has been reset, and
  the controls for them are not on the screen. So nothing asks "are you sure". A reset can be
  undone until something else is started or set.
- **The mode is on the main screen**, over the clock, whenever there is no run. The owner did not
  find it when it was in a sheet.
- **The digits are a `Shape`, not a `Text`** (`Digits`). A new time is a new outline, which nothing
  can animate, while the space they fill can still grow and the plus past zero can grow in. As text they slid in at an angle whenever
  something else changed in the same moment, and a font size does not animate at all.
- **Text that has to grow with something is set anew for every size on the way**, by a view that is
  `Animatable` (`MessageCard`). In 2.0 (15) the message's bar grew and its words jumped.
- **Black out needs a connected screen**, in `TimerModel` and in the deck. A test or a picture of it
  has to call `displayConnected` first, or setting it does nothing.
- **The clock's colours are worked out from the time and never animated** (`Look`). As animations
  started by a tick they were once a cut and once went through green.
- **Colour belongs to the clock.** Amber is the last stretch and red is over, so no key is either; a
  key that is on or is the one to press is paper. (Tints inside sheets are the exception.)
- **A key does not animate what it says or whether it is lit**, and is the same size in every
  state. Words that changed under a fading fill could not be read halfway, and the Black out key
  once grew past the margin.
- **Gaps between keys are `Spacing`** (12 across, 16 down). At 8 the owner found the keys too
  densely packed.
- **The app is always dark and never follows the system appearance**: it is used in dimmed rooms.
- **Liquid Glass comes only from `onGlass`** (`Keys.swift`), which has the flat fill for iOS 17 and
  18 beside it. No simulator in CI runs those; the `flat-*` screenshots draw that path
  (`Glass.isOn` off).
- **Amber never starts before half of a countdown is gone** (`amberAt`). A one-minute countdown set
  to turn amber at a minute was amber from the start, and one minute is a common length.
- **Saved state decodes all or nothing** (`SavedState`, one JSON value in UserDefaults under
  `state`). A new field in `SavedState` or `TimerState` must be optional, or the update that adds
  it silently resets every user's settings. The property names and `TimerState.Mode` raw values are
  the format; `SavedStateTests` holds a value that 1.2 (13) stored.
- **A countdown with overtime off is not running once it reaches 0:00** (`isFinished`), but its
  clock is still counting underneath on purpose: turning overtime on shows how late it really is.
- **Once shipped, the keepalive runs whenever its setting is on and a display is connected,
  running timer or not.** Don't narrow it to "while counting": iOS may reclaim a suspended app,
  and the display showing a paused 5:00 between speakers goes with it.
- **`Tests/Core` is compiled twice**: by SwiftPM against the package module, and by Xcode into the
  hosted bundle against the app module. Its files import whichever exists (`#if canImport`).
  `Tests/App` is Xcode only and may use anything in the app.
- **Time in tests stays half a second off every boundary.** `start + 300 - start` is not exactly
  300 in floating point, and a remaining 0.0000001 s rounds up to 0:01.
- **"Keep running when locked" is in the code but not in the app.** `LockKeepalive.isAvailable`
  is false and `project.yml` declares no `UIBackgroundModes`: the owner wants an update through
  App Review before the one that adds background audio (2026-11-25). Turning it on is both edits
  in one change, its own release, and unverified until run on hardware with a display. A hosted
  test (`Tests/App/AppTests.swift`) fails if only one of the two is changed.
- **PostHog is pinned to an exact version.** `Package.resolved` lives inside the gitignored
  `.xcodeproj`, so a version range would resolve again on every fresh checkout, CI and a release
  archive included. Raising the pin is a change like any other: its own commit, through CI.
- **macOS ships GNU make 3.81**: no `.ONESHELL`, no `.SHELLFLAGS`. A recipe that pipes xcodebuild
  into xcbeautify must set `pipefail` itself, or a failed build exits 0.

## Releasing

Merging to main and uploading a build to TestFlight are pre-approved by the owner (2026-11-25:
"feel free to merge and release to test flight"). Submitting a build to App Review still needs
his explicit word.

The version and build live in `project.yml` (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`).
Raise the build for every upload, through a pull request like any other change: App Store Connect
refuses a build number it has seen. Then, from the merged commit on main, either:

- **From GitHub, no Mac:** run the `iOS TestFlight` workflow on main with `dry_run` off
  (`gh workflow run ios-testflight.yml -f dry_run=false`, or the GitHub tools' run-workflow call).
  It archives, signs, uploads and pushes the tag.
- **On the Mac:** `make upload`, then `git push origin v<version>-<build>`. `AUTH="…"` passes
  xcodebuild an App Store Connect API key instead of Xcode's account (see the Makefile).

Both refuse a build whose tag `v<version>-<build>` exists and both leave that tag on the commit
they uploaded. The tag is the only record of which commit a build was; builds up to 1.0 (7) have
none. If you upload any other way, push the tag by hand.

`.github/workflows/ios-testflight.yml`, with `dry_run` on (the default) or on a pull request that
changes it or `scripts/ci/`, does everything but the upload and the tag: do a dry run after
changing signing, the export options or the workflow.

- **The two paths sign differently.** The Mac signs automatically with Xcode's account
  (`scripts/export-testflight.plist`). GitHub signs manually with the profile named in
  `scripts/ci/ExportOptions.plist`, because the API key can't use cloud-managed signing;
  `scripts/ci/asc_profiles.py` creates or repairs that profile for the certificate the job holds.
- **The workflow's secrets come from the life repository's setup script**, run once by the owner
  at the Mac: `ios/scripts/setup-release.sh --hosted --repo underyx/stage-timer` in a checkout of
  underyx/life. It sets `ASC_API_KEY_P8`, `DIST_P12_BASE64`, `DIST_P12_PASSWORD` and the
  variables `ASC_KEY_ID`, `ASC_ISSUER_ID`, `IOS_RUNS_ON`. Run it again after the distribution
  certificate is renewed.
- **Signing settings on the xcodebuild line reach the PostHog package's targets too.** The
  workflow names the profile through `STAGE_PROFILE_<bundle id>` for that reason; a plain
  `PROVISIONING_PROFILE_SPECIFIER=` fails the package with "does not support provisioning
  profiles".
- **`scripts/ci/asc_profiles.py` is a copy** of the life repository's. Fix a bug in both.
- **`403 FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED` at the profile step is Apple's, not
  the key's or the script's.** The owner has an agreement to accept at developer.apple.com/account;
  nobody else can. It took effect about eight minutes after he accepted (2026-11-25): re-run the
  failed job, don't rotate the key or repeat the setup.

## Writing things down

Same split as the ops repository: this file is for what breaks, corrupts or wastes an hour if you
don't know it, and each entry stays short. Measurements, reasons and history go in `NOTES.md`,
behind a one-line pointer from here. Correct a
wrong note instead of appending to it.
