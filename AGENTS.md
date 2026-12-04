# Agent instructions

These apply to every coding or review agent working in this repository.

## Start here

1. Read `README.md` and `docs/README.md`.
2. Read `docs/product/concept.md` and `docs/architecture/overview.md`.
3. Read `docs/decisions.md`. A recorded decision is not reopened without the owner.
4. Check `docs/planning/open-questions.md`. Do not turn an open question into a commitment without adding an entry to `docs/decisions.md`.
5. Find the current stage and its exit gate in `docs/planning/roadmap.md`.

## Product boundaries

- Beckon does one thing: connect an already paired Bluetooth device to this Mac, from the menu bar or a hotkey. Anything that is not part of that action needs a recorded decision first.
- Out of scope by decision: battery levels, proximity detection, listening modes, widgets, pairing or unpairing, and moving Magic keyboards or trackpads between Macs.
- No accounts, analytics, network calls or hosted backend. The app never talks to the internet.
- Public Apple frameworks only. No private frameworks or reverse-engineered protocols.
- The interface is the menu bar menu and one small settings window. Do not add other windows.

## Engineering expectations

- Swift and SwiftUI, Swift 6 strict concurrency, minimum macOS 14.
- The Xcode project is generated: edit `project.yml`, then run `xcodegen generate`. Do not commit the generated `.xcodeproj`.
- Keep Bluetooth, audio routing and hotkeys behind protocols, so the logic that decides what to do can be tested without hardware.
- Event driven. No polling timers and no busy loops; idle CPU must stay at zero.
- Keep dependencies few. Each added package needs a one-line reason in the pull request.
- Verify API behaviour against current Apple documentation for the installed SDK. Do not rely on memory for Bluetooth or audio APIs.

## Device safety

The owner's keyboard, mouse and trackpad on the development Mac are Bluetooth devices.

- Never disconnect, unpair or change any device that is not headphones. Filter by device class before acting in any test or script.
- Input devices may be read: listing them, their class and their connected state is fine. They are not a valid connect test anyway, because they reconnect on their own.
- Never unpair anything, including headphones.
- Disconnecting headphones for a test interrupts the owner's audio. Keep it short and reconnect before you finish.
- Do not commit device names, Bluetooth addresses or serial numbers. Use placeholders in docs, tests and logs.

## Signing

- No Developer ID and no notarization for now (see `docs/decisions.md`).
- Local builds use ad hoc signing or the owner's personal Apple Development identity through an uncommitted local configuration file.
- Keep team identifiers and certificate names out of the repository.

## Proof

- `scripts/check.sh` generates the project, builds it and runs the tests. Stage 1 creates this script; from then on every change must pass it.
- Until `scripts/check.sh` exists, proof for a documentation change is a read-through of the rendered files, and proof for code is the build and run output pasted into the pull request.
- Bluetooth behaviour counts as proven only against a real paired headphone on the development Mac: show the device disconnected, run the action, show it connected. Code inspection and mocked tests are not proof of Bluetooth behaviour.
- Menu bar and settings behaviour counts as proven only by running the app and looking at it. Attach a screenshot when the change is visible.
- Pulling headphones away from an iPhone or iPad cannot be proven by an agent, because it needs the other device in use. List it in the report as a check for the owner; do not claim it.

### When no headphones are near the Mac

Headphones are available only when the owner has said so. If your brief says they are not, or does not say:

- Do not wait for them and do not report the task as blocked for that reason.
- Prove everything that does not need them: the build, the tests, the interface by running the app, reading the paired device list, and the failure path, since calling an unreachable headphone must end in a clean failure.
- Add each check you could not run to `docs/planning/hardware-checks.md` and list them in the pull request under "Deferred hardware checks".
- The stage may then merge. Stage 6 of the roadmap runs the deferred checks later.

Never mark a deferred check as passed, and never substitute a keyboard, mouse or trackpad for a headphone.

## Git

- Work on a branch and open a pull request into `main`. Do not push to `main` directly.
- The repository is public. Never commit anything private: device names, Bluetooth addresses, serial numbers, team identifiers, or names of the owner's other projects.
