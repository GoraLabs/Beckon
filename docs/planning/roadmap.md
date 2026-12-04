# Roadmap

Stages run in order. A stage is done only when its exit gate is met with proof as defined in `AGENTS.md`. The stages touch the same files, so they are not run in parallel.

## Stage 1: Project skeleton and connect spike

Prove the core action before building around it.

- `project.yml` for XcodeGen, an agent app (no Dock icon) for macOS 14 or later, with a menu bar icon and a Quit item.
- `scripts/check.sh` that generates the project, builds it and runs the tests.
- `.gitignore` entries so the generated project and build output are not committed.
- A Bluetooth service behind a protocol that lists paired devices with their class and connected state, and opens a connection to one.
- A temporary menu that lists paired headphones and connects the one clicked.
- A note in `docs/architecture/overview.md` on what was learned: how long a connection takes, and whether the Bluetooth permission survives a rebuild with the signing used.

Exit gate: `scripts/check.sh` passes, and on the development Mac a paired headphone that is shown as disconnected becomes connected after clicking it in the menu. The pull request records the timing.

If the connect call does not work on this macOS, stop here and report what was tried. Do not continue to Stage 2.

## Stage 2: Favourites, state and feedback

- The call-back coordinator with timeout, one retry and a failure reason.
- A preferences store for favourites and the primary device.
- The real menu: favourites with their state, kept current from connect and disconnect notifications.
- Menu bar icon states for idle, connecting, connected and failed.
- Tests for the coordinator using fake services.

Exit gate: with two paired headphones as favourites, the menu shows the right state for each, updates when one connects or disconnects outside the app, and shows a plain failure message for a device that is switched off.

## Stage 3: Settings, hotkeys and launch at login

- The settings window: choose favourites from all paired devices, choose the primary, record hotkeys, launch at login.
- A global hotkey for the primary device and an optional one per favourite.
- A visible message when a hotkey cannot be registered.

Exit gate: with the app in the background and another app focused, the primary hotkey connects the primary headphone. After logging out and in, the app is running.

## Stage 4: Audio routing

- The audio routing service behind a protocol.
- The per-device option to make the device the default input, output, or both after it connects.
- Waiting for the audio device to appear before switching, with a timeout.

Exit gate: with a built-in or other microphone as the default input, calling back a headphone with the option on makes it the default input and output, shown by the system's own sound settings.

## Stage 5: Packaging and first release build

- A script that produces a release build as a zipped app.
- README install instructions, including the Gatekeeper approval step and building from source.
- Measured idle CPU and memory against the budget in `docs/architecture/overview.md`.
- App icon and menu bar icon in final form.

Exit gate: the zipped app, copied to a fresh location and opened as a new user would, runs after the documented approval step. Idle CPU is 0% and memory is within budget, with the measurements in the pull request.

Publishing a release on GitHub is the owner's step and is not part of this stage.

## Owner checks

These cannot be proven by an agent. Each stage report lists the ones that apply.

- With the headphones playing on the iPhone or iPad, the hotkey on the Mac pulls them over (Stages 1 and 3).
- Dictation with FluentVoice works on the first try after a call-back (Stage 4).

## Later, not planned

- A Shortcuts action or URL scheme so other tools can trigger a call-back.
- Automatic call-back when an app opens the microphone.
- Notarized releases and a Homebrew cask.
- Magic Trackpad and Magic Keyboard switching.
