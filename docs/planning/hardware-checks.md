# Hardware checks

Checks that need a real headphone near the development Mac. A stage that merges without headphones available adds its deferred checks here. Stage 6 of the roadmap runs them and ticks them off, with the proof in its pull request.

Mark a check done only after watching it pass on real hardware.

## Agent checks

- [ ] Stage 1: clicking a paired headphone that is shown as disconnected connects it. Record how long it takes.
- [ ] Stage 1: the Bluetooth permission survives a rebuild with the signing used.

## Owner checks

No agent can run these, because they need the owner's other devices or apps.

- [ ] With the headphones playing on the iPhone or iPad, the hotkey on the Mac pulls them over.
- [ ] Dictation with FluentVoice works on the first try after a call-back.
