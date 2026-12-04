# Hardware checks

Checks that need a real headphone near the development Mac. A stage that merges without headphones available adds its deferred checks here. Stage 6 of the roadmap runs them and ticks them off, with the proof in its pull request.

Mark a check done only after watching it pass on real hardware.

## Agent checks

- [ ] Stage 1: clicking a paired headphone that is shown as disconnected connects it. Record how long it takes.
- [ ] Stage 1: the Bluetooth permission survives a rebuild when the app is signed with a personal Apple Development identity. Stage 1 found that ad hoc signing does not keep it (see `docs/architecture/overview.md`). This check needs the owner's local signing file rather than a headphone.
- [ ] Stage 1: a reachable headphone's connect call ends with a success status, and the menu shows it connected with the time taken.
- [ ] Stage 2: with two paired headphones as favourites, the menu state of each updates when it connects or disconnects outside Beckon (for example from Control Center), without reopening the app. Include a headphone that was already connected when Beckon started, then disconnect it.
- [ ] Stage 2: calling back a disconnected favourite shows "Connecting…" and the connecting icon, then a tick and the connected icon.
- [ ] Stage 2: a reachable headphone that fails to connect shows the plain failure message. Note the status code from the log, so the wording for it can be settled.
- [ ] Stage 3: with Beckon in the background and another app focused, the primary hotkey connects the primary headphone, shown disconnected before and connected after. Record how long it takes.
- [ ] Stage 3: a favourite's own hotkey connects that headphone while another app is focused.
- [ ] Stage 4: with another microphone as the default input and "Sound after connecting" set to "Use as input and output", calling back the disconnected headphone makes it the default input and output, shown in System Settings, Sound, before and after. Read the defaults first and put them back afterwards.
- [ ] Stage 4: with "Use as input" only, the input switches to the headphone and the output stays where it was; with "Use as output" only, the reverse.
- [ ] Stage 4: record how long the headphone's input and output audio devices take to appear after the connection, and whether both appear within the 10 s limit. If the microphone comes later than that, note it, so the limit can be changed.
- [ ] Stage 4: with "Leave unchanged", a call-back does not change the default input or output.
- [ ] Stage 5: the release build from `scripts/release.sh`, unzipped to a fresh folder and approved, calls back a disconnected favourite headphone and shows it connected. Record how long it takes.

## Owner checks

No agent can run these, because they need the owner's other devices or apps.

- [ ] With the headphones playing on the iPhone or iPad, the hotkey on the Mac pulls them over.
- [ ] Dictation with FluentVoice works on the first try after a call-back.
