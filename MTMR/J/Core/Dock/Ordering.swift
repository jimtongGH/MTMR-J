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
