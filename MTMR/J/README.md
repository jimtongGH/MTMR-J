# MTMR-J

MTMR-J is this fork's own layer on top of MTMR. Upstream files are touched only at the few points in
[PATCHES.md](../../PATCHES.md); everything else lives here.

| Folder | What | Compiled into |
|---|---|---|
| `Base/` | `JPlugins` (preset parsing for `"type": "j.*"`), `JConfig` (typed, clamped settings), startup diagnostics | MTMR and the unit tests |
| `Items/` | The widgets and their registry (`JPluginItems.swift`: one line per widget) | MTMR |
| `Core/` | Logic shared with the helper programs in [`JHelpers/`](../../JHelpers): storage, signals, timers, battery and clock text, media cache, Dock pins / usage / ordering | MTMR, the helpers (`Core/Shared` also the unit tests) |

- A widget is a `CustomButtonTouchBarItem` subclass (or any `NSTouchBarItem`) so preset `actions`,
  `width`, `bordered` and `align` keep working.
- Widgets update on events, not by polling, and stop work while the Touch Bar is not visible.
- Logs: `~/Library/Application Support/MTMR/Extras/.touchbar.log` (`[tag]` per module). Snapshot: `tbcore diag`.
- Tests: `MTMRTests/J` (run with the upstream suite) and `JHelpers/Main/tests.swift` (run by `JHelpers/build.sh`).

## Widgets

| Type | What it shows | Tap / long press / swipe |
|---|---|---|
| `j.clock` | time, or the date | switch time ↔ date / timers, or Calendar |
| `j.battery` | level, or time left | switch / Smart Battery panel |
| `j.countdown` | running timers (hidden when none) | pause or manage / timers page |
| `j.media.play` | ⏸ / ▶ for what the title shows | play / pause |
| `j.media.title` | music: song over artist; Safari video: scrubber + speed | next / previous; swipe a long line; drag the scrubber (ratchet ticks), swipe the speed |
| `j.dock` | running and pinned apps, smart order | open / pin or manage pins |
| `j.symbol` | any SF Symbol button | the preset's actions |
| `j.weather` | icon + temperature over the place name (in the local language) | weather page (24 hours, 10 days, feels like, sunrise / sunset) / Weather app |

Self-drawn widgets give haptics through `JFeel` (MTMR's own feedback, so its menu switch applies).
