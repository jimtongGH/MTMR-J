// MTMR-J: every page, by name. Widgets open one with `"page": "<name>"` in the preset (j.symbol) or in code;
// other programs with `tbcore open <name>`. A page that has nothing to show returns nil and does not open.
import AppKit

@MainActor enum JPages {
    static let all: [String: () -> JPage?] = [
        "weather": { Weather.read().map { JWeatherPage($0) } },
        "control": { JControlPage() },
    ]
}
