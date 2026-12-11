// MTMR-J widget "j.dock": the smart Dock row, drawn here instead of as one image button per app.
// - Order: pinned apps first (dimmed when not running), then running apps in tbdock's ranking (order.json).
//   tbdock keeps recording use and ranking; with j.dock in the preset it no longer rewrites items.json,
//   so changes never reload the whole bar.
// - Updates on app launch / quit, ranking or pin changes, and at midnight (calendar date). Only the row is
//   rebuilt, icons come from a small in-memory cache. Nothing runs while idle.
// - Tap: open the app. Double tap: pin / unpin. Long press: pinned → the pins page (reorder, quit, unpin);
//   not pinned → quit it normally (like ⌘Q: unsaved work is still asked about).
// - Layout: "align": "left". The row is as wide as its icons and shrinks (then scrolls) when the bar is full.
import AppKit

@MainActor final class JDockItem: NSCustomTouchBarItem {
    private let stack = NSStackView()
    private let scroll = NSScrollView()
    private var widthConstraint: NSLayoutConstraint!
    private var shown: [String] = []                 // bundle + dim keys of the current row
    private var icons: [String: NSImage] = [:]       // bounded: rebuilt from the visible row each time
    private var watches: [JFileWatch] = []
    private var observers: [NSObjectProtocol] = []
    private var pending: DispatchWorkItem?
    private var midnight: Timer?
    private var activityToken: JToken?
    private static let slot: CGFloat = 34, icon: CGFloat = 26

    init(identifier: NSTouchBarItem.Identifier, config _: JConfig) {
        super.init(identifier: identifier)
        stack.orientation = .horizontal
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = stack
        scroll.hasHorizontalScroller = false
        scroll.drawsBackground = false
        scroll.horizontalScrollElasticity = .allowed
        scroll.verticalScrollElasticity = .none
        // Width: as wide as the icons, but the first thing to give way when the bar is full, so the items
        // beside it (weather, time…) are never pushed off; the rest of the row scrolls. (MTMR's own centre
        // area doesn't show this view, so j.dock stays in the left group.)
        widthConstraint = scroll.widthAnchor.constraint(equalToConstant: 0)
        widthConstraint.priority = .init(740)          // just below the other items' compression resistance (750)
        widthConstraint.isActive = true
        scroll.widthAnchor.constraint(greaterThanOrEqualToConstant: JDockItem.slot * 3).isActive = true
        scroll.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentView.bottomAnchor),
        ])
        view = scroll

        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.soon() } })
        }
        watches = [JFileWatch(ORDER_FILE) { [weak self] in self?.soon() },
                   JFileWatch(Pins.path) { [weak self] in self?.soon() }]
        activityToken = JActivity.shared.observe { [weak self] active in if active { self?.rebuild() } }
        armMidnight()
        rebuild()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        midnight?.invalidate()
    }

    /// Several launches at once (login, a project opening) → one rebuild.
    private func soon() {
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.rebuild() }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: w)
    }

    private func armMidnight() {
        guard let next = Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: 0, minute: 0, second: 1),
                                                   matchingPolicy: .nextTime) else { return }
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.icons.removeAll(); self?.rebuild(); self?.armMidnight() } }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        midnight = t
    }

    private func key(_ a: DockApp) -> String { a.bundle + (a.dim ? "#off" : "") + (a.bundle == CALENDAR ? "#" + todayKey() : "") }

    private func rebuild() {
        let smart = Store.readJSON(ORDER_FILE, as: [String].self) ?? []
        let row = dockRow(pins: Pins.read(), running: runningApps(), smart: smart)
        let keys = row.map(key)
        guard keys != shown else { return }          // same row: touch nothing
        shown = keys
        var kept: [String: NSImage] = [:]
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (app, k) in zip(row, keys) {
            let img = icons[k] ?? renderIcon(app, date: Date()).map { rep -> NSImage in
                let i = NSImage(size: NSSize(width: JDockItem.icon, height: JDockItem.icon)); i.addRepresentation(rep); return i
            } ?? NSImage()
            kept[k] = img
            stack.addArrangedSubview(JDockButton(bundle: app.bundle, image: img, slot: JDockItem.slot))
        }
        icons = kept
        Motion.resize(widthConstraint, to: CGFloat(row.count) * JDockItem.slot, in: scroll)
        JDockItem.log("row \(row.count) apps, \(row.filter(\.dim).count) dimmed, width \(Int(widthConstraint.constant))")
    }
    private static let log = Log.named("dock")
}

/// One icon: tap opens the app, long press pins it (or opens the pins page).
@MainActor private final class JDockButton: NSView {
    private let bundle: String

    init(bundle: String, image: NSImage, slot: CGFloat) {
        self.bundle = bundle
        super.init(frame: NSRect(x: 0, y: 0, width: slot, height: 30))
        let iv = NSImageView(image: image)
        iv.imageScaling = .scaleProportionallyUpOrDown
        iv.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iv)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: slot),
            iv.centerXAnchor.constraint(equalTo: centerXAnchor), iv.centerYAnchor.constraint(equalTo: centerYAnchor),
            iv.widthAnchor.constraint(equalToConstant: 26), iv.heightAnchor.constraint(equalToConstant: 26),
        ])
        // a single tap opens at once (no waiting to see if a second tap comes); a double tap also pins:
        // its first tap has opened the app already, which does no harm
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = .direct
        let double = NSClickGestureRecognizer(target: self, action: #selector(doubleTapped))
        double.numberOfClicksRequired = 2
        double.allowedTouchTypes = .direct
        addGestureRecognizer(double)
        let hold = NSPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.allowedTouchTypes = .direct
        hold.minimumPressDuration = 0.5
        addGestureRecognizer(tap)
        addGestureRecognizer(hold)
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func tapped() {
        JFeel.tap()
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    @objc private func doubleTapped() {
        JFeel.hold()
        Pins.toggle(bundle)
    }

    /// Long press: pinned → the pins page; else quit the app the normal way (like ⌘Q). Not running: nothing.
    @objc private func held(_ g: NSPressGestureRecognizer) {
        guard g.state == .began else { return }
        if Pins.isPinned(bundle) { JFeel.hold(); Pins.manage(); return }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
        guard !apps.isEmpty else { return }
        JFeel.hold()
        apps.forEach { $0.terminate() }
    }
}
