// MTMR-J widget "j.countdown": one timer at a time, in the manage page's order (newest on the left).
//   [‹1  ⏱ 04:59  2›]  small grey counts with narrow arrows = timers hidden to the left / right (none: nothing).
//   Swipe, or tap an arrow side: switch timer (a tick per step, the time slides over). Tap the time: pause / resume;
//   overdue (red): open its reminder. Long press: the timers page. A newly added timer is shown at once.
// Hidden (slides shut) with no timers. Re-reads timers.json only when it changes; ticks once a second only while
// the shown countdown moves, on the second boundary; nothing while paused, empty or idle.
import AppKit

@MainActor final class JCountdownItem: NSCustomTouchBarItem {
    private let row = NSStackView()
    private let leftCount = JCountdownItem.countLabel(), rightCount = JCountdownItem.countLabel()
    private let time = NSTextField(labelWithString: "")
    private var widthConstraint: NSLayoutConstraint!
    private var entries: [Entry] = []
    private var timers: [TimerInfo] = []
    private var shownID: String?
    private var knownIDs: Set<String> = []
    private var watch: JFileWatch?
    private var timer: Timer?
    private var activityToken: JToken?
    private var panStart = 0, lastStep = 0
    private static let step: CGFloat = 36        // swipe distance per timer

    init(identifier: NSTouchBarItem.Identifier, config _: JConfig) {
        super.init(identifier: identifier)
        time.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        time.textColor = .white
        row.setViews([leftCount, time, rightCount], in: .center)
        row.orientation = .horizontal
        row.spacing = 4
        row.edgeInsets = NSEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        row.translatesAutoresizingMaskIntoConstraints = false
        widthConstraint = row.widthAnchor.constraint(equalToConstant: 0)
        widthConstraint.isActive = true
        row.heightAnchor.constraint(equalToConstant: 30).isActive = true
        view = row
        let pan = NSPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped(_:)))
        let hold = NSPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.5
        for g in [pan, tap, hold] as [NSGestureRecognizer] { g.allowedTouchTypes = .direct; row.addGestureRecognizer(g) }
        watch = JFileWatch(TIMERS) { [weak self] in self?.reload() }
        activityToken = JActivity.shared.observe { [weak self] active in
            if active { self?.render() } else { self?.timer?.invalidate(); self?.timer = nil }
        }
        reload()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { timer?.invalidate() }

    private static func countLabel() -> NSTextField { NSTextField(labelWithString: "") }

    /// The side counts read as a note, not as time: small rounded type, raised like a superscript, dimmer.
    private static let countFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 9, weight: .semibold)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 9) } ?? base
    }()
    private static func count(_ s: String) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: countFont, .foregroundColor: NSColor(white: 1, alpha: 0.45), .baselineOffset: 5])
    }

    // MARK: state

    private func reload() {
        entries = loadEntries()
        let ids = entries.map(\.id)
        // a timer that wasn't there before: show it (the one just added)
        if let added = ids.first(where: { !knownIDs.contains($0) }), !knownIDs.isEmpty || shownID == nil { shownID = added }
        knownIDs = Set(ids)
        render()
    }

    private var index: Int? { timers.firstIndex { $0.id == shownID } }

    private func render() {
        let now = Date().timeIntervalSince1970
        let oldIndex = index
        timers = timerInfos(entries, now: now, isAlive: { alive($0) })
        if index == nil {                       // the shown one is gone: stay at the same place
            shownID = timers.isEmpty ? nil : timers[min(oldIndex ?? 0, timers.count - 1)].id
        }
        guard let i = index else {
            Motion.resize(widthConstraint, to: 0, in: row)
            timer?.invalidate(); timer = nil
            return
        }
        let t = timers[i]
        let part = countdownPart(t)
        let text = NSAttributedString(string: part.text, attributes: [.font: time.font!, .foregroundColor: part.overdue ? NSColor.systemRed : .white])
        if time.attributedStringValue != text { time.attributedStringValue = text }
        leftCount.attributedStringValue = JCountdownItem.count(i > 0 ? "‹\(i)" : "")
        rightCount.attributedStringValue = JCountdownItem.count(i < timers.count - 1 ? "\(timers.count - 1 - i)›" : "")
        leftCount.isHidden = i == 0
        rightCount.isHidden = i == timers.count - 1
        Motion.resize(widthConstraint, to: naturalWidth, in: row)
        schedule(t, now: now)
    }

    /// Width of what is shown (not the row's fitting size: its own width constraint is part of that).
    private var naturalWidth: CGFloat {
        let parts = [leftCount, time, rightCount].filter { !$0.isHidden }
        let content = parts.reduce(0) { $0 + ceil($1.intrinsicContentSize.width) } + row.spacing * CGFloat(max(parts.count - 1, 0))
        return content + row.edgeInsets.left + row.edgeInsets.right
    }

    /// Next update: when the shown seconds change. Paused or none: no timer.
    private func schedule(_ t: TimerInfo, now: Double) {
        timer?.invalidate(); timer = nil
        guard JActivity.shared.isActive, !t.paused else { return }
        let left = t.left
        var wait = left - floor(left)
        if t.fired || left <= 0 { wait = 1 - (abs(left) - floor(abs(left))) }
        if wait < 0.02 { wait += 1 }
        let tm = Timer(timeInterval: wait + 0.01, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.render() } }
        tm.tolerance = 0.05
        RunLoop.main.add(tm, forMode: .common)
        timer = tm
    }

    // MARK: gestures

    @objc private func panned(_ g: NSPanGestureRecognizer) {
        guard timers.count > 1, let i = index else { return }
        if g.state == .began { panStart = i; lastStep = 0 }
        // finger moves right → the timer on the left comes in
        let steps = -Int((g.translation(in: row).x / JCountdownItem.step).rounded())
        guard steps != lastStep else { return }
        lastStep = steps
        go(to: panStart + steps)
    }

    /// Show the timer at `target` (clamped): a tick, the time slides in from that side.
    private func go(to target: Int) {
        guard let i = index else { return }
        let target = min(max(target, 0), timers.count - 1)
        guard target != i else { return }
        JFeel.tick()
        shownID = timers[target].id
        Motion.slide(time, forward: target > i)
        render()
    }

    @objc private func tapped(_ g: NSClickGestureRecognizer) {
        guard let i = index else { return }
        // the whole area beside the time is the arrow's: easy to hit although the arrows are small
        let x = g.location(in: row).x
        if !leftCount.isHidden, x < time.frame.minX { go(to: i - 1); return }
        if !rightCount.isHidden, x > time.frame.maxX { go(to: i + 1); return }
        JFeel.tap()
        let t = timers[i]
        if t.fired { spawnDetached(Bin.ui, ["show-alert", t.id]); return }
        DispatchQueue.global(qos: .userInitiated).async { toggleTimer(t.id) }   // the file watch redraws
    }

    @objc private func held(_ g: NSPressGestureRecognizer) {
        guard g.state == .began else { return }
        JFeel.hold()
        spawnDetached(Bin.ui, ["hold"])
    }
}
