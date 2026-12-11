// MTMR-J widget "j.clock": time, or the date in English abbreviation.
// Tap: switch time ↔ date (remembered, shared with tbcore). Long press: time → timers page, date → Calendar.
// Updates exactly on the minute (one wakeup a minute, none while the Touch Bar is idle).
import AppKit

@MainActor final class JClockItem: JButtonItem {
    private var timer: Timer?

    init(identifier: NSTouchBarItem.Identifier, config _: JConfig) {
        super.init(identifier: identifier)
        setDefaultGestures(tap: { [weak self] in clockShowsDate.toggle(); self?.refresh() },
                           longTap: { JClockItem.hold() })
        NotificationCenter.default.addObserver(self, selector: #selector(clockChanged),
                                               name: .NSSystemClockDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(clockChanged),
                                               name: .NSSystemTimeZoneDidChange, object: nil)
        refresh()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit { timer?.invalidate(); NotificationCenter.default.removeObserver(self) }

    static func hold() {
        if clockShowsDate.isOn { spawnDetached("/usr/bin/open", ["-b", "com.apple.iCal"]) }
        else { spawnDetached(Bin.ui, ["manage"]) }
    }

    @objc private func clockChanged() { refresh() }

    override func activityChanged(_ active: Bool) {
        if active { refresh() } else { timer?.invalidate(); timer = nil }
    }

    private func refresh() {
        let now = Date()
        show(JText.plain(clockTitle(now, showDate: clockShowsDate.isOn), monospaced: true))
        timer?.invalidate()
        guard JActivity.shared.isActive else { return }
        let next = (floor(now.timeIntervalSinceReferenceDate / 60) + 1) * 60 + 0.05   // just past the next minute
        let t = Timer(fire: Date(timeIntervalSinceReferenceDate: next), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() } }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}
