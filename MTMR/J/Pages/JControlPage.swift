// MTMR-J: the control center page. Ordered by reach: it opens from the right (next to the battery), so the
// sliders used most sit on the right, under the finger; sleep / display off / lock are rarely used and costly
// by mistake, so they are farthest away, on the left.
//   [ zzz  display  lock ]  [ dark  night shift ]  [ keyboard ━━  brightness ━━  volume ━━ ]
// Switches show their state (teal when on). Sliders show the system's own OSD while moving.
import AppKit

@MainActor final class JControlPage: NSObject, JPage {
    private(set) var parts: [NSView] = []
    let idleAfter: TimeInterval = 12
    private var toggles: [(button: NSButton, symbol: String, read: () -> Bool)] = []

    override init() {
        super.init()
        let power = [button("zzz") { spawnDetached("/usr/bin/pmset", ["sleepnow"]); JPageHost.shared.close() },
                     button("display") { spawnDetached("/usr/bin/pmset", ["displaysleepnow"]); JPageHost.shared.close() },
                     button("lock.fill") { Sys.lock(); JPageHost.shared.close() }]
        let looks = [toggle("circle.righthalf.filled", read: { Sys.dark }) { Sys.dark.toggle() },
                     toggle("sun.horizon.fill", read: { Sys.night }) { Sys.night.toggle() }]
        let sliders = [slider("light.min", "light.max", Sys.keyboard) { Sys.keyboard = $0; Sys.showOSD(.keyboard, $0) },
                       slider("sun.min", "sun.max", Sys.brightness) { let v = max($0, 0.02); Sys.brightness = v; Sys.showOSD(.brightness, v) },
                       slider("speaker.fill", "speaker.wave.3.fill", Sys.volume) { Sys.volume = $0; Sys.showOSD($0 < 0.001 ? .muted : .volume, $0) }]
        parts = [group(power), group(looks), group(sliders, spacing: 10)]
    }

    private func group(_ views: [NSView], spacing: CGFloat = 6) -> NSStackView {
        let g = NSStackView(views: views)
        g.spacing = spacing
        return g
    }

    // MARK: parts

    private var actions: [ObjectIdentifier: () -> Void] = [:]

    private func button(_ symbol: String, _ run: @escaping () -> Void) -> NSButton {
        let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: symbol)!, target: self, action: #selector(pressed(_:)))
        b.widthAnchor.constraint(equalToConstant: 56).isActive = true
        actions[ObjectIdentifier(b)] = run
        return b
    }

    private func toggle(_ symbol: String, read: @escaping () -> Bool, _ flip: @escaping () -> Void) -> NSButton {
        let b = button(symbol) { [weak self] in flip(); self?.paintToggles() }
        toggles.append((b, symbol, read))
        paint(b, symbol: symbol, on: read())
        return b
    }

    /// On: teal icon on a slightly lighter key. (Touch Bar buttons ignore contentTintColor: the icon is recoloured.)
    private func paint(_ b: NSButton, symbol: String, on: Bool) {
        guard let img = NSImage(systemSymbolName: symbol, accessibilityDescription: symbol) else { return }
        b.image = on ? img.withSymbolConfiguration(.init(paletteColors: [accent])) : img
        b.bezelColor = on ? NSColor(white: 0.36, alpha: 1) : nil
    }
    private func paintToggles() { for t in toggles { paint(t.button, symbol: t.symbol, on: t.read()) } }

    @objc private func pressed(_ b: NSButton) { JFeel.tap(); actions[ObjectIdentifier(b)]?() }

    private func slider(_ low: String, _ high: String, _ value: Float, _ set: @escaping (Float) -> Void) -> NSView {
        let s = NSSlider(value: Double(value), minValue: 0, maxValue: 1, target: self, action: #selector(slid(_:)))
        s.widthAnchor.constraint(equalToConstant: 120).isActive = true
        actions[ObjectIdentifier(s)] = { [weak s] in if let s { set(Float(s.doubleValue)) } }
        let icon = { (n: String) -> NSImageView in
            let v = NSImageView(image: NSImage(systemSymbolName: n, accessibilityDescription: n)!)
            v.contentTintColor = .secondaryLabelColor
            return v
        }
        let g = NSStackView(views: [icon(low), s, icon(high)])
        g.spacing = 4
        return g
    }

    @objc private func slid(_ s: NSSlider) { actions[ObjectIdentifier(s)]?() }
}
