# Existing apps

Researched on 2026-12-03 from product pages, reviews and repositories. None of these apps was installed or tested for this document.

## Summary

| App | Type | What it does | Borrow | Skip |
| --- | --- | --- | --- | --- |
| ToothFairy | Paid, closed source | A menu bar icon per paired device; click or hotkey to connect or disconnect | Per-device hotkey, icon that shows connected state, launch at login, no Dock icon | Battery indicator, scripts on connect, AppleScript |
| AirBuddy 2 | Paid, closed source | Full AirPods companion: proximity window, battery, listening modes, Magic Handoff | "Connect my favourite device" hotkey; Shortcuts actions (later) | Proximity engine, widgets, listening modes |
| Wechsel | Open source | Generic ToothFairy alternative built on the system Bluetooth framework | Closest code reference | Maintenance status not checked |
| BluetoothConnector | Open source, command line | Connect or disconnect one device by address | Reference for the connect call | No interface |
| blueutil | Open source, command line | General Bluetooth control from the terminal | Reference for the connect call | No interface; needs scripting to be useful here |
| Blue Switch, MonkeySwitcher | Open source | Move Magic keyboards and trackpads between Macs by unpairing and re-pairing | Reference only if that case is ever added | Out of scope |

Also seen, not reviewed: Sharptooth, Perculia, Toothpicks (menu bar Bluetooth utilities), and a Raycast extension named Toothpick.

## What this means for Beckon

- The core action is well trodden. ToothFairy, Wechsel, BluetoothConnector and blueutil all connect a paired device through the public system Bluetooth framework. Beckon needs nothing private for it.
- The gap Beckon fills is not capability but size: a free, open source app that does only the call-back, with audio routing as the one extra that the dictation case needs.
- AirBuddy's proximity features depend on decoding Apple's Bluetooth Low Energy broadcasts. That is the part to stay away from: it is the bulk of that app's complexity and is not a public interface.
- Moving Magic input devices is a different mechanism (one host at a time, unpair and re-pair, a helper on both Macs). The apps that do it are separate tools for that reason.

## Not yet verified

- That the connect call still pulls Apple headphones away from an iPhone on macOS 27. Stage 1 of the roadmap exists to prove this before anything else is built.
- Whether Wechsel builds and runs on current macOS.

## Sources

- ToothFairy: https://c-command.com/toothfairy/ and https://apps.apple.com/app/toothfairy/id1191449274
- AirBuddy 2: https://www.macstories.net/?p=65109 and https://9to5mac.com/2022/01/20/airbuddy-2-5-update-brings-shortcuts-integration-improved-magic-handoff-more/
- Wechsel: https://www.github.com/friedrichweise/wechsel
- BluetoothConnector: https://github.com/lapfelix/bluetoothconnector
- Magic devices on several Macs: https://tomfran.github.io/posts/pair-unpair
- MonkeySwitcher: https://gyptazy.com/blog/monkey-switcher-released-v1-2-switch-magic-keyboard-mouse-airpods-between-multiple-macs/
- Blue Switch: https://mac.softpedia.com/get/Utilities/Blue-Switch.shtml
