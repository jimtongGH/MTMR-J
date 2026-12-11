// MTMR-J widget "j.battery": Smart Battery's level, or its time estimate.
// Tap: switch level ↔ time (remembered, shared with tbcore). Long press: Smart Battery's menu panel.
// Refreshes when macOS reports a power change, and once a minute for the time estimate; never on the main
// thread (sbtouchbar may be slow), never while the Touch Bar is idle. Falls back to the last good value.
import AppKit
import IOKit.ps

@MainActor final class JBatteryItem: JButtonItem {
    private var timer: Timer?
    private var powerSource: CFRunLoopSource?
    private var loading = false, again = false
    private static let queue = DispatchQueue(label: "mtmr-j.battery", qos: .utility)

    init(identifier: NSTouchBarItem.Identifier, config _: JConfig) {
        super.init(identifier: identifier)
        setDefaultGestures(tap: { [weak self] in batteryShowTime.toggle(); self?.refresh() },
                           longTap: { toggleBatteryPopover() })
        let me = Unmanaged.passUnretained(self).toOpaque()
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let item = Unmanaged<JBatteryItem>.fromOpaque(ctx).takeUnretainedValue()
            MainActor.assumeIsolated { item.refresh() }
        }, me)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
            powerSource = src
        }
        startTimer()
        refresh()
    }

    required init?(coder _: NSCoder) { fatalError("init(coder:) has not been implemented") }
    deinit {
        timer?.invalidate()
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .defaultMode) }
    }

    override func activityChanged(_ active: Bool) {
        if active { startTimer(); refresh() } else { timer?.invalidate(); timer = nil }
    }

    private func startTimer() {
        timer?.invalidate()
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        t.tolerance = 5
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// One query at a time; requests during a query are merged into one more.
    private func refresh() {
        guard JActivity.shared.isActive else { return }
        if loading { again = true; return }
        loading = true
        let showTime = batteryShowTime.isOn
        JBatteryItem.queue.async { [weak self] in
            let title = batteryTitle(raw: sbOutput(), showTime: showTime)
            DispatchQueue.main.async {
                guard let self else { return }
                self.loading = false
                self.show(JText.ansi(title))
                if self.again { self.again = false; self.refresh() }
            }
        }
    }
}
