# Hardware checks

Checks that need a real headphone near the development Mac. A stage that merges without headphones available adds its deferred checks here. Stage 6 of the roadmap runs them and ticks them off, with the proof in its pull request.

Mark a check done only after watching it pass on real hardware.

## Agent checks

- [x] Stage 1: clicking a paired headphone that is shown as disconnected connects it. Record how long it takes.
  Stage 6: 1.69 s from the connect request to the system's answer, and 0.95 s on a second click. The menu showed the tick.
- [x] Stage 1: the Bluetooth permission survives a rebuild when the app is signed with a personal Apple Development identity. Stage 1 found that ad hoc signing does not keep it (see `docs/architecture/overview.md`). This check needs the owner's local signing file rather than a headphone.
  Stage 6: rebuilt with a new code signature; the log shows Bluetooth approved 1.25 s after launch and no permission prompt request.
- [x] Stage 1: a reachable headphone's connect call ends with a success status, and the menu shows it connected with the time taken.
  Stage 6: `connectionComplete` with success in all five call-backs to the reachable headphone, 0.95 s to 1.69 s from request to answer, as Beckon's log records it; the menu showed the tick. The menu has no time display; the time comes from the log, as the Stage 1 exit gate asks.
- [ ] Stage 2: with two paired headphones as favourites, the menu state of each updates when it connects or disconnects outside Beckon (for example from Control Center), without reopening the app. Include a headphone that was already connected when Beckon started, then disconnect it.
  Stage 6, not ticked: only one paired headphone was reachable. With that one, which was connected when Beckon started, the menu followed a disconnect outside Beckon within 4 s and a connect outside Beckon within 0.1 s. The second favourite was out of range, so its own updates were not seen.
- [x] Stage 2: calling back a disconnected favourite shows "Connecting…" and the connecting icon, then a tick and the connected icon.
  Stage 6: in one call-back started by the primary hotkey, the row read "Connecting…" with the connecting icon 0.5 s after the press, then the connected icon after 2.1 s and the tick after 2.9 s.
- [ ] Stage 2: a reachable headphone that fails to connect shows the plain failure message. Note the status code from the log, so the wording for it can be settled.
  Stage 6, not ticked: the reachable headphone never failed. The out of range one showed the plain failure message; the system gave no answer within 30 s, so there was no status code (timed out, then the retry was skipped as in Stage 2).
- [x] Stage 3: with Beckon in the background and another app focused, the primary hotkey connects the primary headphone, shown disconnected before and connected after. Record how long it takes.
  Stage 6: connect started 16 ms after the press and the system answered 1.26 s later; the icon showed connected 2.1 s after the press, with both sound defaults set. The headphone was shown disconnected before the press. The front app did not change.
- [x] Stage 3: a favourite's own hotkey connects that headphone while another app is focused.
  Stage 6: connect started 14 ms after the press and the system answered 0.97 s later. The front app did not change.
- [ ] Stage 4: with another microphone as the default input and "Sound after connecting" set to "Use as input and output", calling back the disconnected headphone makes it the default input and output, shown in System Settings, Sound, before and after. Read the defaults first and put them back afterwards.
  Stage 6, not ticked: the development Mac has no other microphone, so the setup could not be built. With the headphone disconnected the Mac had no default input. With "Use as input and output", Beckon set both defaults to the headphone 0.5 s after the connection.
- [ ] Stage 4: with "Use as input" only, the input switches to the headphone and the output stays where it was; with "Use as output" only, the reverse.
  Stage 6, not ticked: Beckon changed only the side asked for (its log shows one "default … set" line), but macOS itself moved the other side to the headphone as it connected, in the same instant. See "What Stage 6 learned" in `docs/architecture/overview.md`.
- [x] Stage 4: record how long the headphone's input and output audio devices take to appear after the connection, and whether both appear within the 10 s limit. If the microphone comes later than that, note it, so the limit can be changed.
  Stage 6: input and output appeared together, 0.51 s to 0.58 s after the connection in four call-backs, well within 10 s.
- [ ] Stage 4: with "Leave unchanged", a call-back does not change the default input or output.
  Stage 6, not ticked: Beckon made no change (no audio routing in its log), but macOS itself made the headphone the default input and output as it connected.
- [x] Stage 5: the release build from `scripts/release.sh`, unzipped to a fresh folder and approved, calls back a disconnected favourite headphone and shows it connected. Record how long it takes.
  Stage 6: from a fresh folder, approved with the documented Terminal step, the primary hotkey connected it, 1.60 s from request to answer, and the menu showed the tick and the connected icon. The menu item could not be pressed: the menu bar item was hidden by the front app's menus.

## Owner checks

No agent can run these, because they need the owner's other devices or apps.

- [ ] With the headphones playing on the iPhone or iPad, the hotkey on the Mac pulls them over.
- [ ] Dictation with FluentVoice works on the first try after a call-back.
