// tbctl — 命令行用的系统开关（和 Touch Bar 控制中心共用 SysControls.swift）
//   tbctl lock | dark | night      锁屏 / 深色模式开关 / 夜览开关
//   tbctl status                   打印当前状态（调试用）
//   tbctl _selftest                把每项设成它现在的值：验证接口能调通，但不改变任何东西
import Foundation

switch CommandLine.arguments.dropFirst().first {
case "lock": Sys.lock()
case "dark": Sys.dark.toggle()
case "night": Sys.night.toggle()
case "status":
    print("dark:", Sys.dark, " night:", Sys.night)
    print("brightness:", Sys.brightness, " keyboard:", Sys.keyboard, " volume:", Sys.volume, " muted:", Sys.muted)
case "_selftest":
    let d = Sys.dark, n = Sys.night, b = Sys.brightness, k = Sys.keyboard, v = Sys.volume
    Sys.dark = d; Sys.night = n; Sys.brightness = b; Sys.keyboard = k; Sys.volume = v
    print("after set-to-same:", Sys.dark == d, Sys.night == n, abs(Sys.brightness - b) < 0.01, abs(Sys.keyboard - k) < 0.01, abs(Sys.volume - v) < 0.01)
default: exit(1)
}
