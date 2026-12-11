// tbdock：入口和命令分发。实现分在 src/Dock/ 里（使用记录、排序、图标、写配置、后台常驻）
// tbdock：Touch Bar 上的智能 Dock（后台常驻，开机自启）
//
// 做什么：
//   · 记录每个 App 在前台用了多久、切过去几次（只在切换 App 时记一笔，平时不占 CPU）
//   · 按"热度"给正在运行的 App 排序，把图标写成 MTMR 的一排图片按钮（点一下切换过去）
//   · Touch Bar 中间区域放不下时，MTMR 会把后面的变成可左右滑动，所以排在前面、能直接看到的永远是最热的
//
// 热度算法（frecency）：
//   · 前台时长和切换次数都按时间衰减，半衰期 3 天：最近的习惯权重大，老习惯慢慢淡出
//   · 分数 = log(1 + 分钟数) + 0.6 × log(1 + 次数)，取对数防止一个 App 一家独大、来回切刷分
//   · 积累够数据后（某 App 累计 2 小时以上），在它常用的时段额外加最多 30%
//   · 防抖：后面的分数要比前面的高 20% 以上才交换位置，图标不会动不动就换地方
//
// 什么时候改 Touch Bar（改 = 重写 MTMR 配置，MTMR 会整体刷新一下）：
//   · 打开 / 退出 App：马上改（和系统 Dock 一样）
//   · 热度排名变了、App 更新换了图标：每 10 分钟检查一次，等你停手 20 秒后再改
//   · 没变化就不动
//
//   tbdock run               后台常驻（由 LaunchAgent 启动）
//   tbdock apply             立刻按当前热度重写一次（调试用）
//   tbdock scores            打印每个 App 的热度（调试用）
//   tbdock pin <bundle>      长按 Dock 图标：没常驻的设为常驻；已常驻的打开常驻管理页
//
// 常驻：长按没常驻的图标设为常驻，长按已常驻的打开管理页（拖动排序、点 × 取消）。常驻的排在最前面（第一个常驻在第 1 位，之后新加的放第 2 位），
//   退出了也留在 Dock 里（图标变暗，点一下打开）；其余的照常按热度排
import Cocoa

let args = CommandLine.arguments
switch args.count > 1 ? args[1] : "" {
case "run":
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let d = Daemon()
    d.start()
    app.run()
case "apply":
    try? FileManager.default.createDirectory(atPath: ICON_DIR, withIntermediateDirectories: true)
    apply(force: true)
case "_calicon":   // 测试：tbdock _calicon 2026-12-08 out.png  按指定日期画日历图标
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
    let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: CALENDAR)!
    if let d = f.date(from: CommandLine.arguments[2]), let rep = renderIcon(DockApp(bundle: CALENDAR, url: url), date: d) {
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
    }
case "pin" where CommandLine.arguments.count > 2:
    let b = CommandLine.arguments[2]
    var p = Pins.read()
    if p.contains(b) {
        // 已常驻：打开常驻管理页（拖动换顺序、点 × 取消）
        spawnDetached(Bin.ui, ["pins"])
        exit(0)
    }
    p.insert(b, at: p.isEmpty ? 0 : 1)                              // 第一个常驻放第 1 位，之后新加的放第 2 位
    Pins.write(p)          // 写入时会通知后台马上重排
case "scores":
    let t = now(), h = hourNow()
    for a in runningApps() {
        let s = usage[a.bundle]
        print(String(format: "%7.2f  %6.0f 分钟  %5.1f 次  ", s?.score(now: t, hour: h) ?? 0,
                     (s?.decayed(to: t).time ?? 0) / 60, s?.decayed(to: t).count ?? 0) + a.bundle)
    }
    print("当前顺序:", order.joined(separator: " → "))
default:
    FileHandle.standardError.write("用法见 src/Main/tbdock.swift 开头\n".data(using: .utf8)!)
    exit(1)
}
