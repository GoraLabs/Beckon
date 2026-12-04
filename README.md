# Beckon

A small macOS menu bar app that calls a Bluetooth device back to this Mac.

AirPods and similar headphones drift between an iPhone, an iPad and a Mac. macOS only pulls them back when the Mac starts *playing* audio, so an app that only needs the microphone (dictation, a call that has not started yet) finds the headphones on another device. The usual fix is to open Bluetooth settings and reconnect by hand. Beckon replaces that with one click or one hotkey.

## Status

Stage 5: the first release build. The menu lists your favourite headphones with their state and connects the one clicked, with a time limit and one retry. A settings window chooses favourites from the paired devices, picks the primary, records global hotkeys (none by default), sets whether each headphone becomes the Mac's sound input, output or both once it connects, and turns launch at login on or off. Stage 6 checked it with a real headphone: a call-back connects in one to two seconds. The checks still open are listed in `docs/planning/hardware-checks.md`.

## Installing

Beckon is free and not notarized by Apple (the project has no Apple Developer Program membership), so macOS blocks it the first time you open it. You approve it once; after that it opens normally.

1. Download `Beckon-<version>.zip` from the project's Releases page on GitHub and double-click it to unzip it.
2. Move `Beckon.app` to your Applications folder.
3. Double-click Beckon. macOS says **"Beckon" Not Opened: Apple could not verify "Beckon" is free of malware…**. Click **Done**.
4. Open **System Settings** from the Apple menu, choose **Privacy & Security** in the sidebar and scroll down to **Security**. Next to the message that Beckon was blocked, click **Open Anyway**. The button is there for about an hour after you tried to open the app.
5. Enter your login password (or use Touch ID) and click **OK**. When macOS asks again, click **Open**.
6. When Beckon asks to use Bluetooth, click **Allow**. It needs that to see and connect your paired headphones.

Beckon has no Dock icon. Look for the headphones icon in the menu bar, and use its **Settings…** item to choose your favourites. If the icon is not there, open Beckon again from Finder or Spotlight: while it runs, that opens its settings window. Then check **System Settings > Menu Bar**, where Beckon must be turned on under **Allow in the Menu Bar** (macOS 27). A crowded menu bar can also hide icons, behind the camera notch or when the front app has many menus.

These steps follow Apple's [Safely open apps on your Mac](https://support.apple.com/en-us/102445) and [Open a Mac app from an unknown developer](https://support.apple.com/guide/mac-help/mh40616/mac), checked against macOS 27. The Control-click > Open shortcut in Finder no longer skips this check on macOS 15 and later.

**From Terminal instead.** If you trust the download, you can remove the quarantine mark that the browser put on it, and macOS then opens it without asking:

```sh
xattr -dr com.apple.quarantine /Applications/Beckon.app
open /Applications/Beckon.app
```

To uninstall, quit Beckon from its menu and move `Beckon.app` to the Trash. If you turned on launch at login, turn it off in Beckon's settings first.

## Building from source

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```sh
scripts/check.sh        # generate the project, build, run the tests
open Beckon.xcodeproj   # after check.sh has generated it
scripts/release.sh      # Release build, zipped to build/release/Beckon-<version>.zip
```

An app you build yourself carries no quarantine mark, so Gatekeeper does not block it. Copy `Beckon.app` from the zip (or from `build/ReleaseDerivedData/Build/Products/Release/`) to Applications.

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
