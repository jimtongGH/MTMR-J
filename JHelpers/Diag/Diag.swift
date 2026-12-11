// 诊断快照：tbcore diag。出问题时一条命令看清各部分的现状，不用猜
import Foundation

enum Diag {
    static func snapshot() -> String {
        var o: [String] = []
        func age(_ p: String) -> String { Store.age(p).map { String(format: "%.0f 秒前", $0) } ?? "不存在" }
        let ts = readTimers()
        o.append("计时器    \(ts.count) 个" + (ts.first.map { "，第一个 \($0.label) 剩 \(fmtLeft($0.left))" + ($0.paused ? "（暂停）" : "") + ($0.fired ? "（超时）" : "") } ?? ""))
        o.append("主界面    倒计时「\(statusLine())」 时间「\(clockTitle())」 电量「\(batteryTitle())」")
        o.append("正在播放  mediad \(FileLock.isHeld(Media.lock) ? "在跑" : "没在跑")；缓存 \(age(Media.cache))："
                 + (Media.Now(try? String(contentsOfFile: Media.cache, encoding: .utf8)).map { "\($0.source) \($0.playing ? "在放" : "暂停") \($0.text)" } ?? "空"))
        o.append("电量缓存  \(age(BATTERY_CACHE))；显示\(batteryShowTime.isOn ? "预计时间" : "电量")")
        o.append("常驻      \(Pins.read().joined(separator: ", "))")
        o.append("开关      时间显示\(clockShowsDate.isOn ? "日期" : "时间")")
        let bad = ((try? FileManager.default.contentsOfDirectory(atPath: DIR)) ?? []).filter { $0.contains(".corrupt-") }
        if !bad.isEmpty { o.append("隔离的坏文件  " + bad.joined(separator: ", ")) }
        o.append("最近日志：")
        o += Log.named("diag").tail(15).map { "  " + $0 }
        return o.joined(separator: "\n")
    }
}
