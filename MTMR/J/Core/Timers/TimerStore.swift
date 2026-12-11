// 计时器的状态和操作：timers.json 读写（带文件锁）、开始 / 暂停 / 延时 / 取消、后台等待到点。
// 只依赖 Foundation：同时编进 tbcore（命令行，启动几毫秒）和 TimerBar（Touch Bar 页面直接调用）
import Foundation

let TIMERS = DIR + "/timers.json"
let PRESETS = DIR + "/timer-presets.json"
let LOCK = DIR + "/.timers.lock"
let defaultPresets = [5, 10, 15, 25, 45, 60]
let minMinutes = 1, maxMinutes = 600

// MARK: - 状态文件
/// timers.json 里的一项
struct Entry: Codable {
    var id: String
    var mins: Double            // 原设定（分钟）
    var extra: Double?          // 累计延时（分钟）
    var end: Double             // 到点时间（Unix 秒）；超时中时是到点那一刻
    var pid: Int32?             // 后台等待进程
    var paused: Bool?
    var left: Double?           // 暂停时剩余秒数
    var fired: Bool?            // 已到点、超时中
}

extension Entry: Validated {
    /// 契约：id 非空；时长、到点时间是有限数；时长在允许范围内；剩余时间不为负
    func validated() -> Entry? {
        guard !id.isEmpty, mins.isFinite, end.isFinite, mins > 0 else { return nil }
        var e = self
        e.mins = min(mins, Double(maxMinutes))
        if let x = extra, !x.isFinite || x < 0 { e.extra = 0 }
        if let l = left, !l.isFinite || l < 0 { e.left = 1 }
        return e
    }
}

/// 给界面用的只读视图
struct TimerInfo {
    let id: String
    let mins: Double
    let extra: Double
    let paused: Bool
    let fired: Bool
    let left: Double            // 剩余秒数；超时为负
    var label: String { fmtMins(mins) + (extra > 0 ? "+" + fmtMins(extra) : "") }
}

func loadEntries() -> [Entry] { Store.readList(TIMERS, of: Entry.self) ?? [] }

/// 原子写：每秒读取的主界面永远读到完整内容，读的一方不需要加锁
func saveEntries(_ es: [Entry]) { Store.writeJSON(TIMERS, es, pretty: true) }

/// 去掉等待进程已经不在的计时器（比如重启过）。暂停中和超时中的保留。
func pruned(_ es: [Entry]) -> [Entry] { es.filter { $0.paused == true || $0.fired == true || alive($0.pid) } }

/// 带文件锁地读-改-写，几个进程同时操作也不会互相覆盖
func edit(_ body: (inout [Entry]) -> Void) {
    FileLock.exclusive(LOCK) {
        var es = pruned(loadEntries())
        body(&es)
        saveEntries(es)
    }
}

func readTimers() -> [TimerInfo] { timerInfos(loadEntries(), now: Date().timeIntervalSince1970, isAlive: { alive($0) }) }

/// 纯计算：把存的条目换算成界面要的样子（时钟、进程存活判断都由调用方给，方便测试）
func timerInfos(_ entries: [Entry], now: Double, isAlive: (Int32?) -> Bool) -> [TimerInfo] {
    let out: [TimerInfo] = entries.compactMap { e in
        if e.fired == true {
            return TimerInfo(id: e.id, mins: e.mins, extra: e.extra ?? 0, paused: false, fired: true, left: e.end - now)
        }
        if e.paused == true {
            return TimerInfo(id: e.id, mins: e.mins, extra: e.extra ?? 0, paused: true, fired: false, left: e.left ?? 0)
        }
        guard isAlive(e.pid) else { return nil }
        return TimerInfo(id: e.id, mins: e.mins, extra: e.extra ?? 0, paused: false, fired: false, left: max(e.end - now, 0))
    }
    // 按你在管理页排的顺序（新设的在最前面）；排第一的显示在主界面
    return out
}

// MARK: - 常用时长
func readPresets() -> [Int] {
    guard let p = Store.readJSON(PRESETS, as: [Int].self) else { return defaultPresets }
    return p.filter { $0 >= minMinutes && $0 <= maxMinutes }      // 越界的丢掉
}
func writePresets(_ p: [Int]) { Store.writeJSON(PRESETS, p) }

/// 让计时器从现在起再走 secs 秒：起一个新的后台等待进程
func run(_ e: inout Entry, _ secs: Double) {
    e.end = Date().timeIntervalSince1970 + secs
    e.paused = nil; e.left = nil; e.fired = nil
    e.pid = spawnDetached(Bin.core, ["_wait", e.id, String(e.end)])
}

func stopWaiter(_ e: Entry) {
    if e.paused != true, e.fired != true, let pid = e.pid, pid > 0 { kill(pid, SIGTERM) }
}

// MARK: - 操作
func startTimer(_ mins: Double) {
    guard mins > 0 else { return }
    var e = Entry(id: String(UInt64(Date().timeIntervalSince1970 * 1e9)), mins: mins, extra: 0, end: 0)
    run(&e, mins * 60)
    edit { $0.insert(e, at: 0) }     // 新设的排第一，回到主界面看到的就是它
}

/// 管理页里拖动换顺序后保存：按 ids 的先后重排（不在列表里的保持在后面）
func reorderTimers(_ ids: [String]) {
    edit { es in
        let rank = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0) })
        es = es.enumerated().sorted { a, b in
            (rank[a.element.id] ?? ids.count + a.offset) < (rank[b.element.id] ?? ids.count + b.offset)
        }.map(\.element)
    }
}

/// 暂停 / 继续 全部（超时中的不受影响）：有在走的就全部暂停，否则全部继续
func toggleAll() {
    edit { es in
        let pause = es.contains { $0.fired != true && $0.paused != true }
        for i in es.indices where es[i].fired != true { setPaused(&es[i], pause) }
    }
}

func setPaused(_ e: inout Entry, _ pause: Bool) {
    if e.fired == true { return }
    if pause, e.paused != true {
        stopWaiter(e)
        e.left = max(1, e.end - Date().timeIntervalSince1970)
        e.paused = true
    } else if !pause, e.paused == true {
        run(&e, e.left ?? 1)
    }
}

func toggleTimer(_ id: String) {
    edit { es in if let i = es.firstIndex(where: { $0.id == id }) { setPaused(&es[i], es[i].paused != true) } }
}

func cancelTimer(_ id: String) {
    edit { es in
        if let e = es.first(where: { $0.id == id }) { stopWaiter(e) }
        es.removeAll { $0.id == id }
    }
}

func cancelAll() { edit { es in es.forEach(stopWaiter); es.removeAll() } }

/// 延时：从现在起再计 N 分钟，累计到"+延时"里
func snoozeTimer(_ id: String, _ mins: Double) {
    edit { es in
        guard let i = es.firstIndex(where: { $0.id == id }) else { return }
        stopWaiter(es[i])
        es[i].extra = (es[i].extra ?? 0) + mins
        run(&es[i], mins * 60)
    }
}

/// 重复：按原设定时长重新开始
func restartTimer(_ id: String) {
    edit { es in
        guard let i = es.firstIndex(where: { $0.id == id }) else { return }
        stopWaiter(es[i])
        es[i].extra = 0
        run(&es[i], es[i].mins * 60)
    }
}

/// 后台等待：用系统的"墙上时间"定时器一觉睡到点，中间不占 CPU；合盖睡眠后按真实时间准点触发
func waitAndFire(_ id: String, _ end: Double) -> Never {
    let t = DispatchSource.makeTimerSource(queue: .main)
    t.schedule(wallDeadline: .now() + max(0, end - Date().timeIntervalSince1970), leeway: .milliseconds(50))
    t.setEventHandler {
        var fired = false
        edit { es in
            // 只有自己还是这个计时器的等待进程时才算到点（期间被暂停/延时/取消过就不管）
            if let i = es.firstIndex(where: { $0.id == id }), es[i].pid == getpid(), es[i].paused != true {
                es[i].fired = true
                fired = true
            }
        }
        if fired { spawnDetached(Bin.ui, ["alert", id]) }   // 唤起提醒页，它负责响铃
        exit(0)
    }
    t.resume()
    signal(SIGTERM) { _ in exit(0) }
    dispatchMain()
}

/// 把旧版（Python）留下的等待进程换成新的
func migrateWaiters() {
    edit { es in
        for i in es.indices where es[i].paused != true && es[i].fired != true {
            stopWaiter(es[i])
            run(&es[i], max(1, es[i].end - Date().timeIntervalSince1970))
        }
    }
}
