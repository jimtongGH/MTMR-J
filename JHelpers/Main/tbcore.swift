// tbcore：MTMR 主界面各项调用的命令行入口（只用 Foundation，启动只要几毫秒）。这里只做命令分发
//   计时器   status · start <分钟> · toggle · cancel-id <id> · toggle-id <id> · cancel-all · migrate · _wait <id> <到点>（内部）
//   电量     battery-title · battery-switch（单击）· battery（长按：Smart Battery 菜单面板）
//   正在播放 media-play（⏯）· media-title（时间 / 歌名）· media-cmd toggle|next|prev（点按）· media-poke
//   诊断     diag（各部分现状 + 最近日志）
//   时间     clock · clock-date（单击切换时间 / 日期）· clock-hold（长按：时间状态打开计时器，日期状态打开日历）
import Foundation

let a = CommandLine.arguments
switch a.count > 1 ? a[1] : "" {
case "status":         print(statusLine())
case "start" where a.count > 2:
    if let m = Double(a[2]) { startTimer(m) }
case "toggle":         toggleAll()
case "cancel-id" where a.count > 2: cancelTimer(a[2])
case "toggle-id" where a.count > 2: toggleTimer(a[2])
case "cancel-all":     cancelAll()
case "migrate":        migrateWaiters()
case "_wait" where a.count > 3:
    if let end = Double(a[3]) { waitAndFire(a[2], end) }

case "battery":        toggleBatteryPopover()
case "battery-title":  print(batteryTitle())
case "battery-switch": batteryShowTime.toggle()

case "media-play":     print(Media.playGlyph(Media.now()))
case "media-title":    print(Media.now()?.text ?? "")
case "media-cmd":      Media.command(a.count > 2 ? a[2] : "toggle")
case "media-poke":     Media.poke()
case "open" where a.count > 2: Signal.post(Signal.openPage, object: a[2])   // MTMR 里的页面：tbcore open weather

case "clock":          print(clockTitle())
case "clock-date":     clockShowsDate.toggle()
case "clock-hold":
    if clockShowsDate.isOn { spawnDetached("/usr/bin/open", ["-b", "com.apple.iCal"]) }
    else { spawnDetached(Bin.ui, ["manage"]) }
case "diag":           print(Diag.snapshot())
default:
    FileHandle.standardError.write("用法见 src/Main/tbcore.swift 开头\n".data(using: .utf8)!)
    exit(1)
}
