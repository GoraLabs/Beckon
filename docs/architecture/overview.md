# Architecture overview

This describes the intended shape. Nothing here is built yet, and the API names below must be checked against current Apple documentation for the installed SDK before use.

## Technology

Native Swift and SwiftUI, minimum macOS 14.

Why native: the app needs the system Bluetooth and audio frameworks either way, and a native menu bar app idles at zero CPU with a small memory footprint. A web-based shell (Electron, Tauri) would add weight and still need native code for Bluetooth.

The Xcode project is generated from `project.yml` with XcodeGen.

## Parts

```
Menu bar menu ─┐
Hotkeys ───────┼─▶ Call-back coordinator ─▶ Bluetooth service ─▶ system Bluetooth
Settings ──────┘            │
                            └─▶ Audio routing service ─▶ system audio
                 Preferences store (favourites, primary, hotkeys, options)
```

| Part | Job | System interface |
| --- | --- | --- |
| Bluetooth service | List paired devices, report connected state, open a connection, notify on connect and disconnect | `IOBluetooth` (`IOBluetoothDevice`: paired devices, `isConnected`, `openConnection`, connect and disconnect notifications) |
| Audio routing service | After a device connects, find its audio device and make it the default input or output | Core Audio hardware properties for the default input and output device |
| Hotkeys | Register global hotkeys and report presses | Carbon hot key registration, likely through the `KeyboardShortcuts` package. This route needs no Accessibility permission |
| Call-back coordinator | The only place with logic: start an attempt, time it out, retry once, apply audio routing, publish state | None. Plain Swift, testable without hardware |
| Menu bar menu | Show favourites and state, start a call-back | SwiftUI `MenuBarExtra` |
| Settings window | Favourites, primary device, hotkeys, options, launch at login | SwiftUI; `SMAppService` for launch at login |
| Preferences store | Persist settings | `UserDefaults` |

Each service sits behind a protocol so the coordinator can be tested with fakes.

## Behaviour of a call-back

1. The user clicks a device or presses a hotkey.
2. If the device is already connected, apply audio routing if configured and stop.
3. Otherwise mark it as connecting and ask the Bluetooth service to open a connection.
4. On the connect notification, apply audio routing, then mark it as connected.
5. If nothing happens within the timeout, try once more, then mark it as failed with a reason.

State changes come from system notifications. Nothing polls.

## Permissions and app configuration

- Bluetooth permission: the app declares a Bluetooth usage description and the system asks once.
- No Accessibility, microphone, network or notification permission in the first version.
- Menu bar only: the app is marked as an agent app so it has no Dock icon.
- Sandbox: undecided, see `docs/planning/open-questions.md`.

## Resource budget

| Measure | Target |
| --- | --- |
| CPU while idle | 0% |
| Memory while idle | Under 40 MB, measured in Stage 5 |
| Wake-ups | Only on a click, a hotkey or a system Bluetooth or audio notification |
| Network | None |

## Distribution

- Source on GitHub, in a public repository.
- No Developer ID and no notarization for now. A downloaded build is therefore blocked by Gatekeeper until the user approves it in System Settings, under Privacy & Security. The README must explain that step, and offer building from source as the other route.
- A Homebrew cask and notarized releases are possible later if the owner joins the Apple Developer Program.

## Risks

| Risk | What it would mean | When it is settled |
| --- | --- | --- |
| The connect call no longer pulls Apple headphones from an iPhone on macOS 27 | The core action needs another route, or the project stops | Stage 1 |
| Ad hoc signed builds lose the Bluetooth permission on every rebuild | Development is slow until a stable local signing identity is used | Stage 1 |
| The headphones connect but macOS does not expose their microphone at once | Audio routing must wait for the audio device to appear | Stage 4 |
| A global hotkey clashes with another app | The user picks another; the settings window must say when registration fails | Stage 3 |
