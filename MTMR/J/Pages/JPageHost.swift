// MTMR-J: full-width pages shown inside MTMR itself (the weather page, ...).
// A page replaces the content of MTMR's own bar in place, the way MTMR's groups do, and closing it brings the
// main bar back without rebuilding it. No second process, no second system bar: nothing of the system's own
// bar shows through while a page opens or closes.
// Every page opens from the spot that was touched (Motion.unfold) and folds back into it when it closes.
import AppKit

/// What a page provides: its parts, left to right after the close button.
@MainActor protocol JPage: AnyObject {
    var parts: [NSView] { get }
    /// Seconds without a touch before the page closes by itself
    var idleAfter: TimeInterval { get }
}

@MainActor final class JPageHost: NSObject, NSTouchBarDelegate {
    static let shared = JPageHost()
    private let pageID = NSTouchBarItem.Identifier("mtmr-j.page")
    private var page: JPage?
    private var shown: [NSView] = []
    private var origin: CGFloat = 0
    private var idle: Timer?
    private var closing = false
    private var sources: [String: Weak] = [:]
    private struct Weak { weak var view: NSView? }

    private override init() {
        super.init()
        // `tbcore open <name>`: open from the widget that offers that page, if it is on the bar
        Signal.observe(Signal.openPage) { [weak self] n in
            MainActor.assumeIsolated { if let name = n.object as? String { self?.open(name) } }
        }
    }

    /// A widget offering page `name` (where it unfolds from when opened by name).
    func offer(_ name: String, from view: NSView) { sources[name] = Weak(view: view) }

    /// Open a page by name (JPages); from `source`, else from the widget that offers it, else the bar's middle.
    func open(_ name: String, from source: NSView? = nil) {
        guard let make = JPages.all[name] else { Log.named("pages")("no page named \(name)"); return }
        guard let page = make() else { return }
        open(page, from: source ?? sources[name]?.view)
    }

    /// Open `page`, unfolding from `source` (the widget that was touched).
    func open(_ page: JPage, from source: NSView?) {
        guard let bar = TouchBarController.shared.touchBar else { return }
        idle?.invalidate()
        origin = source.map { $0.convert(NSPoint(x: $0.bounds.midX, y: 0), to: nil).x } ?? 540
        self.page = page
        closing = false
        bar.delegate = self
        bar.defaultItemIdentifiers = []
        bar.defaultItemIdentifiers = [pageID]
        resetIdle()
    }

    /// Fold the page back into where it came from, then show the main bar again.
    func close() {
        guard page != nil, !closing else { return }
        closing = true
        idle?.invalidate()
        Motion.fold(shown, to: origin) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.closing else { return }
                self.page = nil; self.shown = []; self.closing = false
                TouchBarController.shared.closeGroup()
            }
        }
    }

    private func resetIdle() {
        idle?.invalidate()
        guard let page else { return }
        let t = Timer(timeInterval: page.idleAfter, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
        t.tolerance = 0.5
        RunLoop.main.add(t, forMode: .common)
        idle = t
    }

    nonisolated func touchBar(_: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        MainActor.assumeIsolated {
            guard id == pageID, let page else { return nil }
            let close = NSButton(image: NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")!,
                                 target: self, action: #selector(closeTapped))
            close.widthAnchor.constraint(equalToConstant: 56).isActive = true
            shown = [close] + page.parts
            let row = JPageRow(views: shown)
            row.orientation = .horizontal
            row.spacing = 16
            row.alignment = .centerY
            let watcher = JTouchWatcher { [weak self] in self?.resetIdle() }
            row.addGestureRecognizer(watcher)
            let item = NSCustomTouchBarItem(identifier: id)
            item.view = row
            let views = shown, from = origin
            row.onShown = { Motion.unfold(views, from: from) }          // once it is really on the bar
            return item
        }
    }

    @objc private func closeTapped() { JFeel.tap(); close() }
}

/// The page's row: tells when it is on the bar and laid out (animations added earlier would be lost).
final class JPageRow: NSStackView {
    var onShown: (@MainActor () -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil, let run = onShown else { return }
        onShown = nil
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.layoutSubtreeIfNeeded(); run() }
        }
    }
}

/// Sees every touch on a page (to keep it open while used) without taking any away from the page's controls.
final class JTouchWatcher: NSGestureRecognizer {
    private let onTouch: @MainActor () -> Void
    init(_ onTouch: @escaping @MainActor () -> Void) {
        self.onTouch = onTouch
        super.init(target: nil, action: nil)
        allowedTouchTypes = .direct
        delaysPrimaryMouseButtonEvents = false
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func touchesBegan(with event: NSEvent) {
        MainActor.assumeIsolated { onTouch() }
        state = .failed
    }
}
