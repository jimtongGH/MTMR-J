// MTMR-J widget "j.symbol": a button showing an SF Symbol, drawn by the system at Touch Bar size
// (no pre-rendered PNG to generate or keep in sync). What it does: "page" opens that page (JPages), unfolding
// from this button; otherwise the preset's "actions".
// Settings: "symbol" (SF Symbol name, required), "size" (points, default 18), "weight" ("regular", "medium", ...),
// "page" (e.g. "control").
import AppKit

@MainActor final class JSymbolItem: JButtonItem {
    init(identifier: NSTouchBarItem.Identifier, config: JConfig) {
        super.init(identifier: identifier)
        hidesEmptyOutput = false
        let name = config.string("symbol", "questionmark.circle")
        let size = CGFloat(config.number("size", 18, in: 8...28))
        let weights: [String: NSFont.Weight] = ["ultralight": .ultraLight, "thin": .thin, "light": .light, "regular": .regular,
                                                "medium": .medium, "semibold": .semibold, "bold": .bold]
        let symbol = NSImage.SymbolConfiguration(pointSize: size, weight: weights[config.string("weight", "regular")] ?? .regular)
        if let img = NSImage(systemSymbolName: name, accessibilityDescription: name)?.withSymbolConfiguration(symbol) {
            img.isTemplate = true
            image = img
        } else {
            Log.named("plugins")("j.symbol: unknown SF Symbol \(name)")
            title = "?"
        }
        let page = config.string("page", "")
        if !page.isEmpty {
            JPageHost.shared.offer(page, from: view)
            setDefaultGestures(tap: { [weak self] in JPageHost.shared.open(page, from: self?.view) }, longTap: nil)
        }
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
