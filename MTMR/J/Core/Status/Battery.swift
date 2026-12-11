// 主界面电量那一项
import Foundation

// MARK: - 主界面电量：单击在"电量"和"预计时间"之间切换
//   数据来自 Smart Battery 的 sbtouchbar（输出像 "⚡︎69% \e[90m0:07\e[0m"），这里只挑出要显示的那一半；
//   缓存 10 秒，MTMR 每秒刷新时大部分只读缓存文件
let BATTERY_CACHE = DIR + "/.battery-cache"
let batteryShowTime = Flag(".battery-show-time")
/// 降级策略：Smart Battery 没装、起不来、1.5 秒没出结果，都用上一次的缓存（再旧也比空白好），并记一笔日志
func sbOutput() -> String {
    let cached = Store.readText(BATTERY_CACHE)
    if let a = Store.age(BATTERY_CACHE), a < 10, let cached { return cached }
    let p = Process(); p.executableURL = URL(fileURLWithPath: Bin.smartBattery)
    let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
    let done = DispatchSemaphore(value: 0)
    p.terminationHandler = { _ in done.signal() }
    do { try p.run() } catch { Log.named("battery")("sbtouchbar 起不来：\(error.localizedDescription)"); return cached ?? "" }
    guard done.wait(timeout: .now() + 1.5) == .success else {
        p.terminate(); Log.named("battery")("sbtouchbar 超时，用旧数据"); return cached ?? ""
    }
    let s = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !s.isEmpty else { return cached ?? "" }
    if s != cached { Store.writeText(BATTERY_CACHE, s) } else { utimes(BATTERY_CACHE, nil) }   // 没变只更新时间，不重写
    return s
}
func batteryTitle() -> String { batteryTitle(raw: sbOutput(), showTime: batteryShowTime.isOn) }

/// 纯计算：从 sbtouchbar 的输出里挑出要显示的那一半；格式不认识就原样显示
func batteryTitle(raw s: String, showTime: Bool) -> String {
    // 电量和时间之间是窄空格（U+2009），也兼容普通空格
    guard let sp = s.firstIndex(where: { $0 == "\u{2009}" || $0 == " " }) else { return s }
    let level = String(s[..<sp])
    // 时间部分去掉灰色，切换过来时它是主角
    let time = s[s.index(after: sp)...].replacingOccurrences(of: "\u{1B}[90m", with: "").replacingOccurrences(of: "\u{1B}[0m", with: "")
        .trimmingCharacters(in: .whitespaces)
    guard showTime, !time.isEmpty else { return level }
    return (level.unicodeScalars.first == "⚡" ? "充满 " : "剩余 ") + time   // ⚡︎ 带变体选择符，按码位比较
}

/// 让 Smart Battery 打开 / 关闭它的菜单面板
func toggleBatteryPopover() { Signal.post(Signal.batteryPopover) }
