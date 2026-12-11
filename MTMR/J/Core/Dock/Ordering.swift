// 排序：正在运行的 App 按热度排（带防抖）
import Cocoa

// MARK: - 排序
struct DockApp { let bundle: String; let url: URL; var dim = false }   // dim：常驻但没在运行（图标变暗）

func runningApps() -> [DockApp] {
    var seen = Set<String>()
    return NSWorkspace.shared.runningApplications.compactMap { a in
        guard a.activationPolicy == .regular, let b = a.bundleIdentifier, let u = a.bundleURL,
              !ignoredBundles.contains(b), seen.insert(b).inserted else { return nil }
        return DockApp(bundle: b, url: u)
    }
}

var order: [String] = Store.readJSON(ORDER_FILE, as: [String].self) ?? []

/// 新顺序：在现有顺序上做"防抖冒泡"，只有明显更热才往前挪；新打开的 App 按热度插进去
func desiredOrder(_ apps: [DockApp]) -> [String] {
    let t = now(), h = hourNow()
    return rankOrder(apps.map(\.bundle), previous: order) { usage[$0]?.score(now: t, hour: h) ?? 0 }
}

/// 纯计算：在上次的顺序上做"防抖冒泡"。分数由调用方给（使用记录、时钟都不在这里碰），方便测试
func rankOrder(_ bundles: [String], previous: [String], score sc: (String) -> Double) -> [String] {
    let running = Set(bundles)
    var cur = previous.filter(running.contains)
    // 新出现的：有历史热度的按分数插入，没数据的放最后（保持启动先后）
    for b in bundles where !cur.contains(b) {
        let s = sc(b)
        if s > 0, let i = cur.firstIndex(where: { sc($0) < s }) { cur.insert(b, at: i) } else { cur.append(b) }
    }
    // 防抖冒泡：后一个比前一个高 20% 以上才交换
    var changed = true, guardCount = 0
    while changed && guardCount < cur.count * cur.count {
        changed = false; guardCount += 1
        for i in 0..<max(0, cur.count - 1) where sc(cur[i + 1]) > sc(cur[i]) * 1.2 + 0.05 {
            cur.swapAt(i, i + 1); changed = true
        }
    }
    return cur
}

/// 一排 Dock 该放哪些 App、什么顺序：常驻的在前（在运行的用运行中的那个，没运行的变暗，卸载了的跳过），
/// 其余在运行的按 smart 顺序（smart 里还没有的新 App 排在最后，等 Dock 后台排好）。Dock 后台和原生 Dock 部件共用
func dockRow(pins: [String], running: [DockApp], smart: [String]) -> [DockApp] {
    let pinApps: [DockApp] = pins.compactMap { b in
        if let a = running.first(where: { $0.bundle == b }) { return a }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: b).map { DockApp(bundle: b, url: $0, dim: true) }
    }
    let rest = running.filter { !pins.contains($0.bundle) }
    let pos = Dictionary(smart.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
    let sorted = rest.enumerated().sorted { (pos[$0.element.bundle] ?? Int.max, $0.offset) < (pos[$1.element.bundle] ?? Int.max, $1.offset) }
    return pinApps + sorted.map(\.element)
}
