// 提醒页：计时器到点后的处理（结束 / 静音 / 重复 / 延时），响铃，以及系统通知上的按钮
import Cocoa
import UserNotifications

extension App {
    /// ✕ = 不处理、回主界面（停止响铃，继续红色负计时）。操作按钮放在正中间，手指最顺手的位置
    var alertSpec: PageSpec {
        PageSpec(ids: ["close", "alertLabel", "alertActions"], idleAfter: 60, every: 0.5, refreshNow: true,
                 refresh: { [weak self] in self?.refreshAlert() }, principal: "alertActions",
                 onIdle: { [weak self] in self?.stopRinging(); self?.alertQueue.removeAll() })   // 60 秒没人理：停止响铃
    }

    func alertItem(_ key: Substring, _ id: NSTouchBarItem.Identifier, _ item: NSCustomTouchBarItem) -> NSTouchBarItem? {
        switch (mode, key) {
        case (.alert, "alertLabel"):
            alertLabel.widthAnchor.constraint(equalToConstant: 160).isActive = true
            item.view = alertLabel
        case (.alert, "alertActions"):
            let done = TapButton(title: "结束", width: 76)
            done.bezelColor = NSColor.systemRed.withAlphaComponent(0.85)
            done.onTap = { [weak self] in self?.resolveAlert { cancelTimer($0) } }
            let mute = TapButton(symbol: "speaker.slash.fill", width: 60)
            mute.onTap = { [weak self] in self?.muteAlert() }
            let again = TapButton(symbol: "arrow.clockwise", width: 60)
            again.onTap = { [weak self] in self?.resolveAlert { restartTimer($0) } }
            var views: [NSView] = [done, mute, again]
            for m in [5, 10, 15, 20, 30] {
                let b = TapButton(title: "+\(m)m", width: 64)
                b.onTap = { [weak self] in self?.resolveAlert { snoozeTimer($0, Double(m)) } }
                views.append(b)
            }
            let stack = NSStackView(views: views); stack.spacing = 8
            item.view = stack
        default:
            return nil
        }
        return item
    }
    /// 显示队列里下一个已到点的计时器；队列空了就回去
    func nextAlert(ring: Bool = true) {
        let fired = Set(readTimers().filter(\.fired).map(\.id))
        alertQueue.removeAll { !fired.contains($0) }
        guard let id = alertQueue.first else {
            alertID = nil
            stopRinging()
            if let back = returnTo, !readTimers().isEmpty { returnTo = nil; show(back) } else { finish() }
            return
        }
        alertID = id
        show(.alert)
        if ring { startRinging() }
    }

    func refreshAlert() {
        guard mode == .alert, let id = alertID else { return }
        guard let t = readTimers().first(where: { $0.id == id }), t.fired else { alertQueue.removeFirst(); nextAlert(); return }
        alertLabel.setIfChanged("⏱ \(t.label)  \(fmtOver(t.left))")
    }

    func startRinging() {
        ringing?.invalidate()
        ringUntil = Date().addingTimeInterval(60)
        let ring = { [weak self] in
            guard let self else { return }
            if Date() > self.ringUntil { self.stopRinging(); return }
            if !focusOn() { NSSound(named: "Glass")?.play() }   // 专注 / 勿扰模式：只震不响
            Haptic.shared.tap(4)
        }
        ring()
        ringing = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { _ in ring() }
    }
    func stopRinging() { ringing?.invalidate(); ringing = nil }

    /// 结束 / 重复 / 延时：处理当前这个，然后看下一个
    func resolveAlert(_ op: (String) -> Void) {
        guard let id = alertID else { return }
        stopRinging()
        op(id)
        Notify.remove(id)
        alertQueue.removeAll { $0 == id }
        nextAlert()
    }

    /// 静音：不响了，也不删除，继续红色负计时
    func muteAlert() {
        guard let id = alertID else { return }
        stopRinging()
        Notify.remove(id)
        alertQueue.removeAll { $0 == id }
        nextAlert()
    }

    /// 通知和 Touch Bar 提醒页做的是同一件事：哪边点了，另一边都跟着变
    func handle(action: String, id: String) {
        let op: ((String) -> Void)?
        switch action {
        case "end":    op = { cancelTimer($0) }
        case "repeat": op = { restartTimer($0) }
        default:
            if action.hasPrefix("snooze."), let m = Double(action.dropFirst(7)) { op = { snoozeTimer($0, m) } } else { op = nil }
        }
        if mode == .alert {
            switch action {
            case "open":
                // 点通知本身：在 Touch Bar 上打开这个计时器的提醒页（不再响）
                alertQueue.removeAll { $0 == id }; alertQueue.insert(id, at: 0)
                if alertID != id || mode != .alert { nextAlert(ring: false) }
            case "mute":
                if alertID == id { muteAlert() } else { alertQueue.removeAll { $0 == id }; Notify.remove(id) }
            default:
                guard let op else { return }
                if alertID == id { resolveAlert(op) } else { op(id); Notify.remove(id); alertQueue.removeAll { $0 == id } }
            }
            return
        }
        // 这个进程不是提醒页：有提醒页开着就交给它，没有就自己直接改
        if let pid = alertPagePID(), pid != getpid() {
            Signal.post(Signal.timerAction, object: "\(action)|\(id)")
        } else if action == "open" {
            alertQueue = [id]; returnTo = nil; nextAlert(ring: false)
            return
        } else {
            op?(id); Notify.remove(id)
        }
        if mode == .idle { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) } }
    }

    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let id = r.notification.request.identifier
        let a = r.actionIdentifier
        DispatchQueue.main.async {
            if a == UNNotificationDismissActionIdentifier { if self.mode == .idle { exit(0) }; return }
            self.handle(action: a == UNNotificationDefaultActionIdentifier ? "open" : a, id: id)
        }
        done()
    }
    /// 自己在前台时也照样弹出来
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .list])
    }
}
