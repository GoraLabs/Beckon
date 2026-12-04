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

## Owner checks

No agent can run these, because they need the owner's other devices or apps.

- [ ] With the headphones playing on the iPhone or iPad, the hotkey on the Mac pulls them over.
- [ ] Dictation with FluentVoice works on the first try after a call-back.
