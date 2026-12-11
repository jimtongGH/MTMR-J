// 使用记录：每个 App 的前台时长、切换次数（按时间衰减），以及由此算出的热度
import Cocoa

// MARK: - 使用记录
let halfLife: Double = 3 * 24 * 3600

struct Stat: Codable {
    var time: Double = 0                                       // 衰减后的前台秒数
    var count: Double = 0                                      // 衰减后的切换次数
    var hours = [Double](repeating: 0, count: 24)              // 衰减后的各时段秒数
    var updated: Double = 0                                    // 上次衰减到的时间

    func decayed(to now: Double) -> Stat {
        guard updated > 0, now > updated else { var s = self; s.updated = now; return s }
        let f = pow(0.5, (now - updated) / halfLife)
        var s = self
        s.time *= f; s.count *= f; s.hours = hours.map { $0 * f }; s.updated = now
        return s
    }

    func score(now: Double, hour: Int) -> Double {
        let s = decayed(to: now)
        var v = log1p(s.time / 60) + 0.6 * log1p(s.count)
        let total = s.hours.reduce(0, +)
        if total > 2 * 3600, let peak = s.hours.max(), peak > 0 {
            v *= 1 + 0.3 * s.hours[hour] / peak                    // 常用时段加分
        }
        return v
    }
}

extension Stat {
    /// 契约：各项是非负有限数，hours 正好 24 个（不然 hours[hour] 会越界崩溃）
    func validated() -> Stat? {
        guard time.isFinite, count.isFinite, updated.isFinite, time >= 0, count >= 0 else { return nil }
        var s = self
        if hours.count != 24 || hours.contains(where: { !$0.isFinite || $0 < 0 }) { s.hours = [Double](repeating: 0, count: 24) }
        return s
    }
}

var usage: [String: Stat] = (Store.readJSON(USAGE_FILE, as: [String: Stat].self) ?? [:]).compactMapValues { $0.validated() }
var usageDirty = false
/// 有界：60 天前衰减到几乎为零的 App 记录删掉（用过一次就再没碰的不会一直堆着）
func pruneUsage(now t: Double = now()) {
    let before = usage.count
    usage = usage.filter { _, s in
        let d = s.decayed(to: t)
        return d.time > 30 || d.count > 0.5 || t - s.updated < 60 * 24 * 3600
    }
    if usage.count != before { usageDirty = true; Log.named("dock")("清理使用记录 \(before - usage.count) 条") }
}

func saveUsage() {
    guard usageDirty else { return }
    Store.writeJSON(USAGE_FILE, usage)
    usageDirty = false
}

func now() -> Double { Date().timeIntervalSince1970 }
func hourNow() -> Int { Calendar.current.component(.hour, from: Date()) }

/// 用户多少秒没碰键盘鼠标触控板了
func idleSeconds() -> Double {
    CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
}

// 当前前台的那一段
var current: (bundle: String, start: Double)?

func closeSession() {
    guard let c = current else { return }
    current = nil
    var dur = now() - c.start
    let idle = idleSeconds()
    if idle > 300 { dur -= idle }                               // 人走开了的那段不算
    guard dur > 1 else { return }
    let t = now()
    var s = (usage[c.bundle] ?? Stat()).decayed(to: t)
    s.time += dur
    s.hours[Calendar.current.component(.hour, from: Date(timeIntervalSince1970: c.start))] += dur
    usage[c.bundle] = s
    usageDirty = true
}

func openSession(_ app: NSRunningApplication?) {
    closeSession()
    guard let app, let b = app.bundleIdentifier, app.activationPolicy == .regular, !ignoredBundles.contains(b) else { return }
    let t = now()
    var s = (usage[b] ?? Stat()).decayed(to: t)
    s.count += 1
    usage[b] = s
    usageDirty = true
    current = (b, t)
}
