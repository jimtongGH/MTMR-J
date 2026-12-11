// MTMR-J: is the Touch Bar worth updating right now?
// Inactive while the display sleeps, the screen is locked, or the Mac sleeps. Widgets stop their timers
// and outside queries then, and refresh once when it becomes active again (no wasted wakeups, no stale text).
import AppKit

@MainActor final class JActivity {
    static let shared = JActivity()
    private(set) var isActive = true
    private var observers: [UUID: (Bool) -> Void] = [:]
    private var screenAsleep = false, locked = false, systemAsleep = false

    private init() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenAsleep = true; self?.update() } }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenAsleep = false; self?.update() } }
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemAsleep = true; self?.update() } }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.systemAsleep = false; self?.update() } }
        Signal.observe(Signal.screenLocked) { [weak self] _ in MainActor.assumeIsolated { self?.locked = true; self?.update() } }
        Signal.observe(Signal.screenUnlocked) { [weak self] _ in MainActor.assumeIsolated { self?.locked = false; self?.update() } }
    }

    private func update() {
        let now = !(screenAsleep || locked || systemAsleep)
        guard now != isActive else { return }
        isActive = now
        Log.named("activity")(now ? "active" : "idle")
        observers.values.forEach { $0(now) }
    }

    /// Calls `body` on every change. Keep the token; observation ends when it is released.
    func observe(_ body: @escaping (Bool) -> Void) -> JToken {
        let id = UUID()
        observers[id] = body
        return JToken { [weak self] in MainActor.assumeIsolated { self?.observers[id] = nil } }
    }
}

/// Ends an observation when released (closes the lifecycle loop without manual bookkeeping).
final class JToken {
    private let cancel: () -> Void
    init(_ cancel: @escaping () -> Void) { self.cancel = cancel }
    deinit { cancel() }
}
