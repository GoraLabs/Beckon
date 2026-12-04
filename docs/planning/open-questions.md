# Open questions

None of these blocks Stage 1. Each has a recommendation; none is a decision until it is recorded in `docs/decisions.md`.

| # | Question | Recommendation | Needed by |
| --- | --- | --- | --- |
| 1 | Which licence? The repository is public but has no licence file, so nobody else may legally reuse the code yet | MIT, the simplest for a small free utility | As soon as the owner decides |
| 2 | Should clicking a device that is already connected disconnect it? | No in the first version. Show a tick and do nothing, to keep the app to one action | Stage 2 |
| 3 | Should the app be sandboxed? | Decide from the Stage 1 findings. Sandboxing is only required for the Mac App Store, which is not planned | Stage 5 |
| 4 | Show a system notification on failure, or only the menu and icon? | Menu and icon only, which avoids another permission prompt | Stage 2 |
| 5 | What is the default hotkey for the primary device? | None. The user records one in settings, so nothing clashes out of the box | Stage 3 |
| 6 | Join the Apple Developer Program later for notarized releases? | Revisit once other people are installing it | After Stage 5 |
