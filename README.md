# Beckon

A small macOS menu bar app that calls a Bluetooth device back to this Mac.

AirPods and similar headphones drift between an iPhone, an iPad and a Mac. macOS only pulls them back when the Mac starts *playing* audio, so an app that only needs the microphone (dictation, a call that has not started yet) finds the headphones on another device. The usual fix is to open Bluetooth settings and reconnect by hand. Beckon replaces that with one click or one hotkey.

## Status

Stage 4: the menu lists your favourite headphones with their state and connects the one clicked, with a time limit and one retry. A settings window chooses favourites from the paired devices, picks the primary, records global hotkeys (none by default), sets whether each headphone becomes the Mac's sound input, output or both once it connects, and turns launch at login on or off. Connecting and switching sound to a real headphone have not been proven yet; see `docs/planning/roadmap.md` and `docs/planning/hardware-checks.md`.

## Building

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
scripts/check.sh        # generate the project, build, run the tests
open Beckon.xcodeproj   # after check.sh has generated it
```

Builds are ad hoc signed, so macOS asks for the Bluetooth permission again after each rebuild. To keep it, sign with your own Apple Development identity; see `Config/Signing.xcconfig`.

## What it does (first version)

- Lives in the menu bar, no Dock icon, and can start at login.
- Lists the paired devices you marked as favourites, with their connected state.
- Click a device, or press a global hotkey, to connect it to this Mac.
- Optionally makes the device the Mac's audio input and output once it connects.
- Says plainly when a device could not be reached.

## What it does not do

Battery levels, proximity pop-ups, listening modes, widgets, pairing new devices, or moving a Magic Trackpad or Magic Keyboard between Macs. See `docs/product/concept.md` for why.

## Requirements

macOS 14 or later.

## Documentation

Start at `docs/README.md`.

## Licence

MIT, copyright GoraLabs. Free to use and to build on; keep the copyright notice so the credit stays with it. See `LICENSE`.
