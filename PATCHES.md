# MTMR-J patches to upstream files

MTMR-J keeps its own code in separate files and changes upstream files only where it must.
Every such change is marked `MTMR-J:` in the code and listed here, so upstream merges stay easy to check.

| File | Change | Why |
|---|---|---|
| `MTMR/AppDelegate.swift` | Sparkle updater is not started; the "Check for Updates…" menu item is hidden | Sparkle's feed is the official MTMR; an update would replace this fork with the official build. The fork follows upstream with git. |
