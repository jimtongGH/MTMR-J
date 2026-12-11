// MTMR-J widget "j.countdown": the first timer's countdown (+N for the others, red when overdue).
// Hidden with no timers. Tap / long press: the same as before (TimerBar's tap / hold pages).
// Re-reads timers.json only when it changes; ticks once a second only while a countdown is moving,
// on the second boundary of the remaining time; nothing at all while paused, empty or idle.
import AppKit

@MainActor final class JCountdownItem: JButtonItem {
    private var entries: [Entry] = []
    private var watch: JFileWatch?
    private var timer: Timer?

    init(identifier: NSTouchBarItem.Identifier, config _: JConfig) {
        super.init(identifier: identifier)
        setDefaultGestures(tap: { spawnDetached(Bin.ui, ["tap"]) }, longTap: { spawnDetached(Bin.ui, ["hold"]) })
        watch = JFileWatch(TIMERS) { [weak self] in self?.reload() }
        reload()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { timer?.invalidate() }

    override func activityChanged(_ active: Bool) {
        if active { render() } else { timer?.invalidate(); timer = nil }
    }

    private func reload() {
        entries = loadEntries()
        render()
    }

    private func render() {
        let now = Date().timeIntervalSince1970
        let timers = timerInfos(entries, now: now, isAlive: { alive($0) })
        show(JCountdownItem.title(statusParts(timers)))
        schedule(timers, now: now)
    }

    /// Next update: when the shown seconds change. Running: on the boundary of the remaining time;
    /// overdue: counting up. Paused or none: no timer.
    private func schedule(_ timers: [TimerInfo], now: Double) {
        timer?.invalidate(); timer = nil
        guard JActivity.shared.isActive, let first = timers.first, !first.paused else { return }
        let left = first.left
        var wait = left - floor(left)            // fractional part → next whole second
        if first.fired || left <= 0 { wait = 1 - (abs(left) - floor(abs(left))) }
        if wait < 0.02 { wait += 1 }
        let t = Timer(timeInterval: wait + 0.01, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.render() } }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    static func title(_ parts: [StatusPart]) -> NSAttributedString {
        let s = NSMutableAttributedString()
        for (i, p) in parts.enumerated() {
            if i > 0 { s.append(JText.plain(" ")) }
            s.append(JText.plain(p.text, color: p.overdue ? .systemRed : .white, monospaced: true))
        }
        return s
    }
}
