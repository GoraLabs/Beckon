# Roadmap

Stages run in order. A stage is done only when its exit gate is met with proof as defined in `AGENTS.md`. The stages touch the same files, so they are not run in parallel.

Some exit gates need a real headphone near the development Mac. When the owner has said none are available, those parts are deferred as `AGENTS.md` describes, recorded in `hardware-checks.md`, and run in Stage 6. Each gate below marks them with "Needs a headphone".

## Stage 1: Project skeleton and connect spike

Prove the core action before building around it.

- `project.yml` for XcodeGen, an agent app (no Dock icon) for macOS 14 or later, with a menu bar icon and a Quit item.
- `scripts/check.sh` that generates the project, builds it and runs the tests.
- `.gitignore` entries so the generated project and build output are not committed.
- A Bluetooth service behind a protocol that lists paired devices with their class and connected state, and opens a connection to one.
- A temporary menu that lists paired headphones and connects the one clicked.
- A note in `docs/architecture/overview.md` on what was learned: how long a connection takes, and whether the Bluetooth permission survives a rebuild with the signing used.

Exit gate:

- `scripts/check.sh` passes.
- The menu lists the paired headphones with the right connected state.
- Clicking a headphone that cannot be reached ends in a clean failure, not a hang.
- Needs a headphone: clicking one that is shown as disconnected connects it, and the pull request records the timing.

If the connect call is tried against a reachable headphone and does not work, stop and report what was tried. Do not continue to the next stage.

## Stage 2: Favourites, state and feedback

- The call-back coordinator with timeout, one retry and a failure reason.
- A preferences store for favourites and the primary device.
- The real menu: favourites with their state, kept current from connect and disconnect notifications. A connected device shows a tick and does nothing when clicked.
- Menu bar icon states for idle, connecting, connected and failed. Failures show in the menu and icon only.
- Tests for the coordinator using fake services.

Exit gate:

- The coordinator tests pass.
- The menu shows favourites with the right state, and a plain failure message for a device that cannot be reached.
- Needs a headphone: with two paired headphones as favourites, the state of each updates when it connects or disconnects outside the app.

## Stage 3: Settings, hotkeys and launch at login

- The settings window: choose favourites from all paired devices, choose the primary, record hotkeys, launch at login.
- A global hotkey for the primary device and an optional one per favourite. No hotkey is set by default.
- A visible message when a hotkey cannot be registered.

Exit gate:

- With the app in the background and another app focused, the primary hotkey starts a call-back, shown by the icon state.
- Launch at login is registered with the system, shown in the system's login items.
- Needs a headphone: that hotkey connects the primary headphone.

## Stage 4: Audio routing

- The audio routing service behind a protocol.
- The per-device option to make the device the default input, output, or both after it connects.
- Waiting for the audio device to appear before switching, with a timeout.

Exit gate:

- The routing logic is covered by tests with a fake audio service.
- Needs a headphone: with another microphone as the default input, calling back a headphone with the option on makes it the default input and output, shown by the system's own sound settings.

## Stage 5: Packaging and first release build

- A script that produces a release build as a zipped app.
- README install instructions, including the Gatekeeper approval step and building from source.
- Measured idle CPU and memory against the budget in `docs/architecture/overview.md`.
- App icon and menu bar icon in final form.

Exit gate: the zipped app, copied to a fresh location and opened as a new user would, runs after the documented approval step. Idle CPU is 0% and memory is within budget, with the measurements in the pull request.

Publishing a release on GitHub is the owner's step and is not part of this stage.

## Stage 6: Hardware verification

Runs only after the owner has said headphones are near the development Mac.

- Run every unticked agent check in `hardware-checks.md` on a real headphone.
- Fix what fails, then run the check again.
- Tick each check that passed and record the measured connection time in `docs/architecture/overview.md`.

Exit gate: every agent check in `hardware-checks.md` is ticked, with the proof in the pull request. If the connect call itself does not work, stop and report; that is the project's main risk and the owner decides what happens next.

## Owner checks

These cannot be proven by an agent. They are listed in `hardware-checks.md`, and the final report repeats the ones still open.

- With the headphones playing on the iPhone or iPad, the hotkey on the Mac pulls them over.
- Dictation with FluentVoice works on the first try after a call-back.

## Later, not planned

- A Shortcuts action or URL scheme so other tools can trigger a call-back.
- Automatic call-back when an app opens the microphone.
- Notarized releases and a Homebrew cask.
- Magic Trackpad and Magic Keyboard switching.
