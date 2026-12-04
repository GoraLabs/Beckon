# Decisions

Decisions made by the owner. Add new entries at the bottom. Never rewrite an entry; supersede it with a new one that names it.

## 1. Build a small dedicated app (2026-12-03)

A script with a hotkey felt too hacky and too tied to one device. The paid apps do much more than is wanted. Beckon is a small custom menu bar app that does only the call-back.

## 2. Free and open source, no paywall (2026-12-03)

The owner intends to publish it so that others with the same annoyance can install it. Nothing is charged for. The licence is not chosen yet; see `planning/open-questions.md`.

## 3. Magic Trackpad and Magic Keyboard switching is out of the first version (2026-12-03)

Owner's answer: "out". These devices pair with one Mac at a time, which makes it a different mechanism. Keep the device model generic so it could be added later.

## 4. No Apple Developer Program for now (2026-12-03)

Owner's answer: "not for now". So there is no Developer ID signing and no notarization. Other users approve the app in System Settings or build from source.

## 5. Minimum macOS 14 (2026-12-03)

Owner's answer: "14 is fine".

## 6. Name: Beckon (2026-12-03)

Chosen by the owner from five candidates (Beckon, Hither, Callback, Podback, Boomerang). A web search found no existing Mac app with this name.

## 7. Native Swift, public frameworks only (2026-12-03)

Proposed in the first analysis and carried into the project by the owner's go-ahead. No private frameworks, no reverse-engineered protocols.

## 8. Public repository from the start (2026-12-03)

Asked whether the GitHub repository should be private or public, the owner chose public.

## 9. MIT licence, copyright GoraLabs (2026-12-03)

Owner's words: "it's open source, free", and anyone who uses it as a base should "give us credit, that's it". MIT fits: it allows any use and requires the copyright notice to stay with copies. The copyright holder is the GoraLabs organisation. This settles the licence that decision 2 left open.

## 10. Clicking a connected device does nothing (2026-12-03)

A connected device shows a tick. The first version has no disconnect action, to keep the app to one action. Accepted by the owner from the recommendation.

## 11. Failures show in the menu and icon only (2026-12-03)

No system notifications in the first version, which avoids another permission prompt. Accepted by the owner from the recommendation.

## 12. No default hotkey (2026-12-03)

The user records the hotkey in settings, so nothing clashes out of the box. Accepted by the owner from the recommendation.

## 13. Headphone proof may be deferred when no headphones are near the Mac (2026-12-03)

The owner is not always at the development Mac with headphones. When the owner has said none are available, a stage may merge with its headphone checks deferred, as `AGENTS.md` describes. The owner says when headphones are available again, and Stage 6 of the roadmap then runs every deferred check. The owner's other Bluetooth devices (keyboard, mouse, trackpad) may be read but not disconnected.

## 14. Not sandboxed (2026-12-03)

The owner left this to the Stage 5 agent: "pick the simpler option that works". Beckon is not sandboxed. The App Sandbox is required only for the Mac App Store, which is not planned, and every build so far has run without it. Sandboxing would add entitlements for Bluetooth and audio devices and a new round of checks on whether IOBluetooth connections, Carbon hotkeys and changing the default sound devices still work inside it, with nothing gained for a download from GitHub. Settles open question 1.

## 15. The memory budget applies to idle after launch (2026-12-03)

Owner's answer to the Stage 5 question, accepting the recommendation. The under 40 MB idle memory budget is measured idle after launch, where the release build uses 21 MB to 22 MB. After the settings window has been opened and closed, Beckon stays at about 43 MB, because SwiftUI keeps the closed settings window and macOS keeps what it loaded to draw it. That figure is known and accepted. The settings window is not rebuilt in AppKit to bring it down.
