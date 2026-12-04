# Concept

## The problem

Headphones with automatic switching (AirPods, Beats with an Apple chip) move between the owner's iPhone, iPad and Mac. macOS pulls them back only when the Mac starts playing audio. An app that needs only the microphone does not trigger the switch, so dictation fails or records from the wrong microphone while the headphones sit on another device.

Today the ways back are:

- Play some audio on the Mac and wait for the switch.
- Open Bluetooth settings, then disconnect and reconnect.
- Open Control Center, then Sound, and click the device.

Each of these is several steps and breaks the flow of the thing the owner was about to do.

## Who it is for

The owner first: one person, several pairs of headphones, one Mac that should win when asked. Then anyone with the same annoyance, since the project is meant to be published as free, open source software with no paywall.

## What the first version does

**Menu bar menu**

- One icon in the menu bar. No Dock icon.
- The menu lists the favourite devices, each with its state: connected here, not connected, connecting, or failed.
- Clicking a device that is not connected calls it to this Mac. A connected device shows a tick and does nothing when clicked.
- Below the list: Settings and Quit.

**Hotkeys**

- One global hotkey for the primary device.
- Optionally one hotkey per favourite device.

**Audio routing**

- A per-device option: after the device connects, make it the Mac's audio input, output, or both. This matters because connecting headphones does not always make them the active microphone.

**Feedback**

- The menu bar icon shows that a connection is in progress and whether it worked.
- A failure states the reason in plain words in the menu, for example "Could not reach AirPods Pro. Are they in range and out of the case?"
- An attempt times out instead of hanging, and is retried once.

**Settings window**

- Choose favourites from the paired devices. Any device class can be a favourite.
- Choose the primary device.
- Record hotkeys.
- Set the audio routing option per device.
- Launch at login.

## What it leaves out

| Left out | Why |
| --- | --- |
| Battery levels, proximity pop-ups, listening modes, widgets | Other apps do these. They are not part of calling a device back |
| Pairing and unpairing | The system does this. Beckon only works with devices already paired to this Mac |
| Moving a Magic Trackpad or Magic Keyboard between Macs | These pair with one Mac at a time, so it needs unpairing, re-pairing and a helper on the other Mac. Out of the first version by decision |
| Showing where a device is right now | No public way to see a device that is connected to another host |
| Calling back automatically when an app opens the microphone | Possible later. The connection takes a couple of seconds, so the first words would be lost |

## Known limits

- Apple headphones signed in to the same Apple Account are the main case and the one expected to work best.
- Other headphones come back only if they accept a second connection (multipoint) or are idle. If the device refuses, Beckon reports the failure; it cannot force it.
- A device that is out of range, in its closed case or switched off cannot be called.

## What success looks like

The headphones are on the iPhone. The owner presses one hotkey on the Mac. Within a few seconds the headphones are connected to the Mac and are its microphone, and dictation works on the first try.
