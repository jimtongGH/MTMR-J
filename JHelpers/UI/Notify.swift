// 到点通知（系统通知中心）、专注模式判断、提醒页进程记录
import Cocoa
import UserNotifications

func focusOn() -> Bool {
    UserDefaults(suiteName: "com.apple.controlcenter")?.bool(forKey: "NSStatusItem Visible FocusModes") ?? false
}

// MARK: - 到点通知
let ALERT_PID = DIR + "/.timerbar-alert.pid"
func alertPagePID() -> Int32? {
    guard let s = try? String(contentsOfFile: ALERT_PID, encoding: .utf8),
          let pid = Int32(s.trimmingCharacters(in: .whitespacesAndNewlines)), kill(pid, 0) == 0 else { return nil }
    return pid
}

enum Notify {
    static let center = UNUserNotificationCenter.current()
    static func setup(delegate: UNUserNotificationCenterDelegate) {
        center.delegate = delegate
        // 和 Touch Bar 提醒页一样的几个选项。第一个直接显示成按钮，其余收在"选项"里
        var acts = [UNNotificationAction(identifier: "end", title: "结束", options: [.destructive])]
        acts += [5, 10, 15, 20, 30].map { UNNotificationAction(identifier: "snooze.\($0)", title: "延时 \($0) 分钟", options: []) }
        acts += [UNNotificationAction(identifier: "repeat", title: "重复", options: []),
                 UNNotificationAction(identifier: "mute", title: "静音（继续超时计时）", options: [])]
        center.setNotificationCategories([UNNotificationCategory(identifier: "timer.fired", actions: acts,
                                                                 intentIdentifiers: [], options: [.customDismissAction])])
    }
    static func post(_ id: String) {
        guard let t = readTimers().first(where: { $0.id == id }) else { return }
        center.requestAuthorization(options: [.alert]) { ok, _ in
            guard ok else { return }
            let c = UNMutableNotificationContent()
            c.title = "⏱ \(t.label) 到点了"
            c.body = "正在超时计时。可以在这里或 Touch Bar 上处理。"
            c.categoryIdentifier = "timer.fired"
            c.threadIdentifier = "timer"
            center.add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
        }
    }
    static func remove(_ id: String) {
        center.removeDeliveredNotifications(withIdentifiers: [id])
        center.removePendingNotificationRequests(withIdentifiers: [id])
    }
    /// 收走已经不在超时状态的计时器的通知（比如在管理页删掉了）
    static func prune() {
        let fired = Set(readTimers().filter(\.fired).map(\.id))
        center.getDeliveredNotifications { ns in
            let stale = ns.map(\.request.identifier).filter { !fired.contains($0) }
            if !stale.isEmpty { center.removeDeliveredNotifications(withIdentifiers: stale) }
        }
    }
}
