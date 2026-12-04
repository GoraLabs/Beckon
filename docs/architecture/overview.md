# Architecture overview

This describes the intended shape. Stage 1 built the project skeleton and the Bluetooth service. Stage 2 built the call-back coordinator, the preferences store and the real menu with its icon states. Stage 3 built the settings window, global hotkeys and launch at login. Stage 4 built audio routing. Stage 5 built the release build and the icons. Stage 6 tested call-backs and audio routing on one reachable headphone. API names must be checked against current Apple documentation for the installed SDK before use.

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
| Audio routing service | After a device connects, find its audio device and make it the default input or output | Core Audio hardware properties: the device list (`kAudioHardwarePropertyDevices`), each device's UID, transport type and streams, and the default input and output device (`kAudioHardwarePropertyDefaultInputDevice`, `kAudioHardwarePropertyDefaultOutputDevice`) |
| Hotkeys | Register global hotkeys and report presses | Carbon hot key registration (`RegisterEventHotKey`), called directly. This route needs no Accessibility permission |
| Call-back coordinator | The only place with logic: start an attempt, time it out, retry once, apply audio routing, publish state | None. Plain Swift, testable without hardware |
| Menu bar menu | Show favourites and state, start a call-back | SwiftUI `MenuBarExtra` |
| Settings window | Favourites, primary device, hotkeys, options, launch at login | SwiftUI; `SMAppService` for launch at login |
| Preferences store | Persist settings | `UserDefaults` |

Each service sits behind a protocol so the coordinator can be tested with fakes.

## Behaviour of a call-back

1. The user clicks a device or presses a hotkey.
2. If the device is already shown as connected, do nothing (decision 10).
3. Otherwise mark it as connecting and ask the Bluetooth service to open a connection.
4. On the connect notification, apply audio routing, then mark it as connected.
5. If nothing happens within the timeout, try once more, then mark it as failed with a reason.

State changes come from system notifications. Nothing polls.

## Permissions and app configuration

- Bluetooth permission: the app declares a Bluetooth usage description and the system asks once.
- No Accessibility, microphone, network or notification permission in the first version.
- Menu bar only: the app is marked as an agent app so it has no Dock icon.
- Sandbox: none (decision 14). The release build has no entitlements at all.

## Resource budget

| Measure | Target |
| --- | --- |
| CPU while idle | 0% |
| Memory while idle | Under 40 MB physical footprint, measured idle after launch (decision 15). Stage 5 measured 21 MB. Known: 43 MB once the settings window has been opened and closed |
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

## What Stage 1 learned

Measured on the development Mac, macOS 27.2, Xcode 27.2, with the app ad hoc signed. No headphone was near the Mac, so nothing here shows a successful connection yet.

**Project layout.** `BeckonCore` is a framework with the Bluetooth service protocol, the IOBluetooth implementation and the temporary menu model. `Beckon` is the menu bar app. `BeckonCoreTests` tests the core without a host app, so the tests never touch Bluetooth.

**The connect call.** `IOBluetoothDevice.openConnection(_:withPageTimeout:authenticationRequired:)` with a target returns at once and later calls `connectionComplete(_:status:)` on the main run loop. On macOS 27 the system log shows IOBluetooth handing the request to CoreBluetooth's classic manager.

**How long a connection takes.**

| Case | Time | Result |
| --- | --- | --- |
| Paired headphone, not near the Mac | 16.3 s to 16.4 s over three attempts | `connectionComplete` with status 10. The menu shows a plain failure |
| Paired headphone that answers | Measured in Stage 6: 0.95 s to 1.69 s | See "What Stage 6 learned" below |

The page timeout passed to the call (about 5.1 s) did not shorten the failure: the system answered after about 16 s either way. Beckon keeps its own 30 second limit as a safety net, so an attempt can never hang even if the callback never comes. The first try used a 15 second limit, which fired just before the system's answer; that is why the limit is now longer than the system's own failure time. The system can still call back after Beckon has given up, so the service keeps the callback target alive until it does.

Status 10 is not one of the Bluetooth HCI error codes Beckon maps to "unreachable" (page timeout 0x04, connection timeout 0x08, host timeout 0x10). It shows as a generic failure for now. Stage 2's coordinator should decide how to word it once a reachable headphone has been tried.

**Bluetooth permission and signing.** With ad hoc signing the permission does not survive a rebuild: the system asked again after each of two rebuilds. Each ad hoc build has a new code signature, which the permission is tied to. A stable identity should keep it; `Config/Signing.xcconfig` explains how to point the build at a personal Apple Development identity through the uncommitted `Config/Signing.local.xcconfig`. That case is still to be checked.

**Menu bar.** On macOS 27 the status item is drawn by the system, not in the app's own windows, so it does not appear in the app's accessibility tree. The icon and menu were checked by running the app and looking at them.

**Idle cost.** After the failed attempt the app sat at 0.0% CPU. Memory was about 87 MB resident with the menu built once, over the 40 MB target; Stage 5 measured it properly (see below).

## What Stage 2 learned

Measured on the same Mac, macOS 27.2, ad hoc signed.

**Shape.** `CallBackCoordinator` in `BeckonCore` owns the favourites' state, the time limit, the retry and the failure wording. `PreferencesStore` keeps the favourites, in the order they were added, and the primary in `UserDefaults`. `BluetoothService` gained `observeConnections`, which `IOBluetoothService` backs with `registerForConnectNotifications:selector:` and a per-device `registerForDisconnectNotification:selector:`. The connect notification is documented for new connections only, so devices already connected at launch get their disconnect notification registered directly. Registering only reads; it never opens or closes a connection.

**Time limit and retry.** The Bluetooth service ends a try after 30 s if the system has not answered; the coordinator's own 35 s limit is only a backstop in case the service never returns. A connect notification for the device also ends a try, as connected. A failure that might pass on a second try (unreachable, timed out, any system status) is retried once; a refusal (not paired, not a headphone) is not. IOBluetooth has no way to cancel a page, so while the system has not answered an earlier request for the same device (for up to 60 s) the service does not send a second one: the retry ends at once as timed out, and a late success still shows up through the connect notification.

**What the system did this time.** The owner had said no headphone was near the Mac, and none had been in Stage 1. During this stage one paired headphone turned out to be reachable for a while:

| Case | Time | Result |
| --- | --- | --- |
| Headphone not answering, first build (20 s coordinator limit) | 21.3 s to 42.5 s, four runs | No `connectionComplete` within 30 s. Menu showed "Could not reach … Are they in range and out of the case?" and the warning icon |
| Same build, a headphone that did answer | Success after 27.0 s | The coordinator had already shown the failure at 21 s. The connect notification then turned the row into a tick and the icon into the connected icon |

That 27 s success is why the limits are now 30 s and 35 s instead of 20 s. It is one observation, not the Stage 6 proof, so the hardware checks stay open. After Beckon was quit and relaunched the headphone showed as disconnected, then reconnected on its own a minute later, and the menu followed both changes. Whether quitting Beckon closes a connection it opened is not known yet. Stage 1 saw status 10 after about 16 s instead of silence; why is also not known.

**Failure wording.** Unreachable, timed out and every system status share one message, because so far they have all meant "not in range". Status 10 is still unexplained; see `planning/hardware-checks.md`.

**Choosing favourites before Stage 3.** A temporary "Choose Favourites" submenu lists paired headphones, ticks the favourites, and has a "Primary" section. The settings window replaces it in Stage 3.

**Idle cost.** After two failed call-backs the app sat at 0.0% CPU with 28 MB of memory, as reported by `top`.

## What Stage 3 learned

Measured on the same Mac, macOS 27.2, ad hoc signed. No headphone was available.

**Shape.** `HotkeyController` in `BeckonCore` keeps the recorded hotkeys registered and turns a press into a call-back: the primary hotkey calls whichever favourite is the primary at the time, and a favourite's own hotkey calls that favourite. `CarbonHotkeyService` registers them; `LaunchAtLoginController` wraps `SMAppService.mainApp`. Both sit behind protocols and are tested with fakes. The preferences store keeps the hotkeys as JSON in `UserDefaults`. The settings window replaces the temporary "Choose Favourites" submenu.

**Hotkeys without a package.** The `KeyboardShortcuts` package was the likely route, but it does not report when the system refuses a registration, and the stage needs a visible message for that. Calling `RegisterEventHotKey` directly is about a hundred lines, needs no Accessibility permission and adds no dependency.

**When a hotkey cannot be registered.** There are three cases, and only the first two can be detected:

| Case | How Beckon finds out | Message |
| --- | --- | --- |
| Another app claimed it exclusively | `RegisterEventHotKey` with `kEventHotKeyExclusive` returns `eventHotKeyExistsErr` (-9878). Checked with a helper process holding the same shortcut | "Another app already uses this shortcut. Choose another." |
| macOS uses it (Keyboard settings shortcuts) | `CopySymbolicHotKeys` lists it as enabled | "macOS already uses this shortcut. Choose another." |
| Another app registered it without the exclusive flag | Not detectable: Carbon lets several apps register the same shortcut and notifies all of them | None |

A shortcut that another app or macOS holds also never reaches the recorder, because the system delivers it to the holder first. So these failures show up mostly at launch, for a shortcut that worked when it was recorded. The menu then says "A hotkey is not working. Choose another in Settings." and the settings window shows the reason under that hotkey. Recording a shortcut Beckon already uses for another device is refused and not saved.

**Settings window from a menu bar app.** `openSettings()` opens the window but does not reliably bring it in front: activation is only a request on macOS 14 and later, and the window sometimes opened behind the focused app. Beckon also orders the window to the front itself, every time Settings is chosen, including when the window is already open.

**Launch at login.** Off until the user turns it on. `SMAppService.mainApp.register()` worked with the ad hoc signed build, and the app appeared under Open at Login in System Settings. Turning it off unregisters it; the system keeps a disabled record of the app, as it does for every app that was ever registered.

**Hotkey timing.** With Finder focused, pressing the primary hotkey started the connect within the same second, and the icon showed connecting. The headphone did not answer and the call-back ended as timed out after about 32 s, as in Stage 2.

**Menu bar icon after launch.** On this Mac the icon took up to about 35 s to appear after a relaunch during this stage. Stage 5 found the cause; see below.

## What Stage 4 learned

Checked against the macOS 27.2 SDK headers and on the development Mac. No headphone was available, so switching to a real headphone is not proven yet.

**Shape.** `AudioRouter` in `BeckonCore` decides what to do: it finds the headphone's audio devices, waits for them if they are not there yet, and sets the default input, output or both. `CoreAudioService` is the only code that talks to Core Audio, behind the `AudioService` protocol, and the tests use a fake. The coordinator applies the route after a call-back connects, before the device shows as connected, so the menu says "Connecting…" until the sound settings are switched. The option is stored per device in the preferences store and set in the settings window under each favourite headphone. It is off until the user turns it on.

**Finding a headphone's audio device.** With a Bluetooth headphone connected, Core Audio listed two devices with transport type `kAudioDeviceTransportTypeBluetooth`: one with UID `<address>:input` and only input streams, one with UID `<address>:output` and only output streams. The address is the same six hex pairs IOBluetooth uses for the paired device. Beckon matches the part of the UID before the first colon to the Bluetooth address, ignoring case and separators, and only for Bluetooth or Bluetooth LE transport. It picks a device with input streams for the input and one with output streams for the output, so a single device with both also works.

**Waiting without polling.** The audio device can appear after the Bluetooth connection. `CoreAudioService` listens to the device list with `AudioObjectAddPropertyListenerBlock` on the main queue, and to the stream list of each Bluetooth device, because a microphone may be published after its device. The router waits for those notifications, with a 10 s limit. When the limit passes, it switches the side that did appear and the menu says which did not ("… connected, but its microphone did not appear. The input was not changed."). A failed or refused change does not mark the call-back as failed: the headphone is connected, and the icon shows that.

**Already connected.** Clicking a connected device still does nothing (decision 10), so routing only runs after a call-back that connected the device. A headphone that connects on its own, outside Beckon, leaves the sound settings alone.

**Debug launch for screenshots.** Debug builds read two environment variables. `BECKON_DEMO=1` uses placeholder headphones and in-memory preferences, and never touches Bluetooth or the sound settings. `BECKON_OPEN_SETTINGS=1` opens the settings window behind other windows without taking focus, for `screencapture -l <window id>`. Release builds have neither.


## What Stage 5 learned

Measured on the same Mac, macOS 27.2, Xcode 27.2, with the Release build that `scripts/release.sh` zips, unzipped to a new folder. No headphone was available.

**Release build.** `scripts/release.sh` generates the project, builds the Release configuration for Apple silicon and Intel, checks the signature with `codesign --verify --deep --strict`, and zips the app with `ditto` to `build/release/Beckon-<version>.zip`, without extended attributes so nothing from the build Mac goes into the zip. The app is ad hoc signed and has no entitlements: Release builds leave out `get-task-allow`, and the app is not sandboxed (decision 14).

**What Gatekeeper says.** With the quarantine attribute a browser download gets, `spctl --assess --type execute` answers "rejected", and `syspolicy_check distribution` names the reasons: ad hoc signed, and no notarization ticket. Opening it shows "“Beckon” Not Opened. Apple could not verify “Beckon” is free of malware that may harm your Mac or compromise your privacy." with Move to Trash and Done. The approval routes are in the README. Removing the quarantine attribute with `xattr -dr com.apple.quarantine` lets it open with no dialog.

**Slow menu bar icon.** Stage 3 saw the icon take up to 35 s to appear; this stage saw 68 s and 192 s. The system log showed why: the first IOBluetooth call loads a coordinator that asks the system for the Bluetooth permission and blocks the main thread until it answers. The app model made that call while the app was starting, before SwiftUI had asked the menu bar for the icon, so the icon waited for the answer. On first launch that is until the user answers the prompt. On the development Mac the answer took 25 s to 3 min after each rebuild, while the log showed the user's privacy service (`tccd`) unavailable. Beckon now starts the Bluetooth side from the menu bar label, one second after it appears. The icon is asked for 0.07 s after launch and shows while the permission check is still waiting; the menu answers once the check is done.

**Hidden icon.** During the tests the icon was sometimes missing from a menu bar crowded by the front app's menus. Opening Beckon again while it runs (from Finder, Spotlight or Launchpad) now opens the settings window, so there is always a way in.

**Idle cost.** Release build from the fresh folder, sampled every 2 s for 5 minutes with `top`, and read with `ps`, `footprint` and `vmmap --summary`:

| Measure | Left alone after launch | After the settings window was opened and closed once | Budget |
| --- | --- | --- | --- |
| CPU while idle | 0.0% in 146 of 150 samples, the others 0.1%; 0.02 s of CPU time in 5 min 22 s | 0.0% in 148 of 150 samples, the others 0.1% and 0.8%; 0.03 s of CPU time in 5 min 22 s | 0% |
| Memory (physical footprint) | 21 MB, peak 22 MB | 43 MB, peak 44 MB | Under 40 MB |
| Resident size (`ps` RSS) | 75 MB to 90 MB | 114 MB to 119 MB | Not a budget: it counts shared system frameworks |

Stage 1's 87 MB was resident size, which counts pages of system frameworks shared with every other app. Physical footprint is what the app itself costs, and what Activity Monitor shows as Memory.

Opening the settings window once adds about 16 MB to 22 MB that stays after the window closes. `heap` shows where: the ColorSync colour conversion tables macOS builds to draw a window grow from 15 to 36 blocks of 272 KB, and the rest is SwiftUI and AppKit state for the window and Swift metadata, which SwiftUI keeps for the life of the app. Removing the settings view from the closed window freed only 1 MB, so that change was not kept. The menu bar menu does not add memory: the system draws it. The budget applies to idle after launch, and the 43 MB after the settings window has been used is known and accepted (decision 15).

**Icons.** The app icon is drawn by `scripts/make-icon.swift` with plain paths: headphones with an arrow calling them in, on a blue square. SF Symbols may not be used in app icons, so the symbol set is not used there. The menu bar keeps SF Symbols (`headphones`, `arrow.triangle.2.circlepath`, `headphones.circle.fill`, `exclamationmark.triangle`): they are template images, follow the menu bar's light and dark appearance and match the system's own icons. That is their final form.

## What Stage 6 learned

Measured on the development Mac, macOS 27.2, with one pair of Apple headphones near the Mac and connected to it at the start. The app was signed with the owner's Apple Development identity through the uncommitted local signing file. A second paired headphone was out of range the whole time. The pointer was never used: menu items were pressed through accessibility, and hotkeys were posted as one synthetic key event each.

**The connect call works.** `openConnection` with a target called back `connectionComplete` with success in all five call-backs to the reachable headphone.

| How the call-back started | Build | Connected after | Sound route |
| --- | --- | --- | --- |
| Menu click | Debug | 1.69 s | Leave unchanged |
| Menu click | Debug | 0.95 s | Input and output |
| Primary hotkey, another app in front | Debug | 1.26 s | Input and output |
| The headphone's own hotkey, another app in front | Debug | 0.97 s | Input only |
| Primary hotkey, another app in front | Release, from a fresh folder | 1.60 s | Output only |

The time is from the connect request to the system's answer, as Beckon logs it. A hotkey press reached Beckon within 16 ms. With a sound route set, the connected state waits for the route: in the hotkey run the icon showed connected 0.83 s after the system's answer, and in a menu click run the tick was visible by 1.49 s (the first read that saw it) (the audio devices themselves appeared 0.51 s to 0.58 s after it). The 27 s success seen in Stage 2 did not happen again; the 30 s and 35 s limits stay, since they only matter when the system is slow to answer.

**Out of range.** The headphone that was out of range ended as timed out after 30.9 s: the system did not answer within the service's limit, so there was no status code. The retry was skipped because the first request was still with the system, and the menu showed the plain failure message. Stage 1's status 10 was not seen.

**Audio devices.** The headphone's input and output Core Audio devices appeared together, 0.51 s to 0.58 s after the connection, in four call-backs. The 10 s limit is ample. Beckon set the asked-for defaults about 0.5 s after the connection.

**macOS switches sound to the headphone on its own.** When the headphone connected, macOS made it the default output, and the default input too, whatever Beckon's option was. With "Leave unchanged" Beckon changed nothing and both defaults still moved. With "Use as input" only, Beckon set the input and macOS moved the output. With "Use as output" only, Beckon set the output and macOS moved the input. (This Mac has no other microphone, so with the headphone gone it had no default input at all.) Beckon's option therefore only adds to what macOS does; it cannot keep a side where it was. Whether Beckon should put the other side back is a question for the owner; the Stage 4 checks that expect a side to stay put are left open in `planning/hardware-checks.md`.

**State after a disconnect outside Beckon.** The menu followed a connect made outside Beckon within 0.1 s, and a disconnect within 4 s: the disconnect notification arrives a moment after the link drops. A hotkey pressed in that gap does nothing, because Beckon still shows the device as connected (decision 10). Seen once, 0.45 s after a disconnect; the same hotkey pressed again after the menu had caught up connected the headphone (the 1.26 s row above).

**Bluetooth permission with a stable identity.** Signed with an Apple Development identity, a rebuild with a new code signature kept the permission: the log shows the system's "approved" 1.25 s after launch and no permission prompt request. The release build signed the same way was approved too. Launched with `open`, Beckon asks for the permission itself; launched by a tool, the system attributes the request to that tool (Stage 5).

**Hidden menu bar item.** While an app with many menus was in front, Beckon's menu bar item was hidden and its menu could not be read or pressed through accessibility. The hotkeys kept working.
